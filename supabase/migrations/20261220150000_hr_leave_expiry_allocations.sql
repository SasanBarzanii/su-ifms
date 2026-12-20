-- Auditable leave-grant allocation and manual expiry batches.
-- Expiry is inactive unless an approved effective-dated rule explicitly configures it.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','manage_leave_expiry','Create leave expiry review batches'),
 ('hr','approve_leave_expiry','Approve or reject leave expiry batches')
ON CONFLICT(module,action) DO NOTHING;

ALTER TABLE public.hr_leave_balance_entries
 ADD COLUMN expiry_item_id uuid UNIQUE;

ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_entry_type_check;
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_entry_type_check
 CHECK(entry_type IN('manual_credit','manual_debit','leave_usage','entitlement_accrual','carry_forward_adjustment','leave_expiry'));

-- One lot per positive ledger credit. Historical balances without grant provenance
-- are represented by non-expiring opening lots during the migration backfill.
CREATE TABLE public.hr_leave_balance_lots(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 source_entry_id uuid UNIQUE REFERENCES public.hr_leave_balance_entries(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 leave_type text NOT NULL,
 measurement_unit text NOT NULL,
 granted_units numeric(12,2) NOT NULL CHECK(granted_units>0),
 grant_date date NOT NULL,
 expires_on date,
 policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 legacy_opening boolean NOT NULL DEFAULT false,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK((legacy_opening AND source_entry_id IS NULL AND expires_on IS NULL)
    OR (NOT legacy_opening AND source_entry_id IS NOT NULL))
);
CREATE INDEX hr_leave_balance_lots_expiry_idx
 ON public.hr_leave_balance_lots(employee_id,leave_type,measurement_unit,expires_on,grant_date,id);
CREATE TABLE public.hr_leave_lot_movements(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 lot_id uuid NOT NULL REFERENCES public.hr_leave_balance_lots(id) ON DELETE RESTRICT,
 balance_entry_id uuid NOT NULL REFERENCES public.hr_leave_balance_entries(id) ON DELETE RESTRICT,
 units numeric(12,2) NOT NULL CHECK(units>0),
 movement_type text NOT NULL CHECK(movement_type IN('debit','expiry')),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(lot_id,balance_entry_id)
);
CREATE INDEX hr_leave_lot_movements_lot_idx ON public.hr_leave_lot_movements(lot_id,created_at,id);

CREATE TABLE public.hr_leave_expiry_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 leave_type text NOT NULL,
 measurement_unit text NOT NULL,
 as_of_date date NOT NULL,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.hr_leave_expiry_batch_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.hr_leave_expiry_batches(id) ON DELETE RESTRICT,
 lot_id uuid NOT NULL REFERENCES public.hr_leave_balance_lots(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 grant_date date NOT NULL,
 expires_on date NOT NULL,
 available_units numeric(12,2) NOT NULL CHECK(available_units>0),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,lot_id)
);
CREATE TABLE public.hr_leave_expiry_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.hr_leave_expiry_batches(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_leave_balance_entries
 ADD CONSTRAINT hr_leave_balance_entries_expiry_item_fk
 FOREIGN KEY(expiry_item_id) REFERENCES public.hr_leave_expiry_batch_items(id) ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_origin_check;
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_origin_check CHECK(
 (entry_type='leave_usage' AND leave_request_id IS NOT NULL AND units_delta<0 AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL)
 OR (entry_type IN('manual_credit','manual_debit') AND leave_request_id IS NULL AND adjustment_id IS NOT NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL)
 OR (entry_type='entitlement_accrual' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NOT NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL AND units_delta>0)
 OR (entry_type='carry_forward_adjustment' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NOT NULL AND expiry_item_id IS NULL AND units_delta<>0)
 OR (entry_type='leave_expiry' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NOT NULL AND units_delta<0)
);

ALTER TABLE public.hr_leave_balance_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_lots FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_lot_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_lot_movements FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batches FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batch_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batch_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_balance_lots,public.hr_leave_lot_movements,public.hr_leave_expiry_batches,public.hr_leave_expiry_batch_items,public.hr_leave_expiry_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.hr_leave_balance_lots,public.hr_leave_lot_movements,public.hr_leave_expiry_batches,public.hr_leave_expiry_batch_items,public.hr_leave_expiry_decisions TO authenticated;
CREATE POLICY hr_leave_balance_lots_select ON public.hr_leave_balance_lots FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_lot_movements_select ON public.hr_leave_lot_movements FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_expiry_batches_select ON public.hr_leave_expiry_batches FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_expiry_items_select ON public.hr_leave_expiry_batch_items FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_expiry_decisions_select ON public.hr_leave_expiry_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));

-- Extend the policy validator without changing existing policy validation behavior.
CREATE OR REPLACE FUNCTION private.validate_hr_leave_expiry_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; r jsonb; expiry_method text; allocation_method text; v_days numeric;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' OR NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RETURN NEW; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v->'leave_entitlement_rules') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(v->'leave_entitlement_rules') LOOP
  expiry_method:=r->>'expiry_method';
  allocation_method:=r->>'allocation_method';
  IF allocation_method IS NOT NULL AND allocation_method NOT IN('earliest_expiry','oldest_credit','newest_credit') THEN
   RAISE EXCEPTION 'allocation_method must be earliest_expiry, oldest_credit or newest_credit.';
  END IF;
  IF expiry_method IS NULL THEN
   IF r ? 'expiry_days' AND r->'expiry_days'<>'null'::jsonb THEN RAISE EXCEPTION 'Expiry days require an explicit expiry method.'; END IF;
   CONTINUE;
  END IF;
  IF expiry_method NOT IN('never','days_after_credit') THEN
   RAISE EXCEPTION 'Leave expiry method must be never or days_after_credit.';
  END IF;
  IF expiry_method='never' THEN
   IF r ? 'expiry_days' AND r->'expiry_days'<>'null'::jsonb THEN RAISE EXCEPTION 'Never-expiring leave rules cannot specify expiry_days.'; END IF;
  ELSE
   IF COALESCE(r->>'expiry_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'days_after_credit requires a nonnegative whole expiry_days value.'; END IF;
   v_days:=(r->>'expiry_days')::numeric;
   IF v_days>2147483647 THEN RAISE EXCEPTION 'expiry_days exceeds the supported calendar-day range.'; END IF;
   IF COALESCE(allocation_method,'') NOT IN('earliest_expiry','oldest_credit','newest_credit') THEN
    RAISE EXCEPTION 'days_after_credit requires an explicit allocation_method.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

-- Convert pre-existing net balances into non-expiring opening lots. Their original
-- grant dates are unknowable, so the system deliberately does not invent expiry.
INSERT INTO public.hr_leave_balance_lots(employee_id,leave_type,measurement_unit,granted_units,grant_date,legacy_opening)
SELECT employee_id,leave_type,measurement_unit,sum(units_delta),current_date,true
FROM public.hr_leave_balance_entries
WHERE effective_date<=current_date
GROUP BY employee_id,leave_type,measurement_unit
HAVING sum(units_delta)>0;

CREATE OR REPLACE FUNCTION private.track_hr_leave_balance_lot()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE rule record; v_lot uuid; v_remaining numeric; v_take numeric; v_available numeric; v_target uuid; v_balance_before numeric; v_method text;
BEGIN
 IF NEW.units_delta>0 THEN
  SELECT COALESCE(sum(e.units_delta),0) INTO v_balance_before
  FROM public.hr_leave_balance_entries e
  WHERE e.employee_id=NEW.employee_id AND e.leave_type=NEW.leave_type AND e.measurement_unit=NEW.measurement_unit
   AND (e.effective_date<NEW.effective_date OR (e.effective_date=NEW.effective_date AND (e.created_at,e.id)<(NEW.created_at,NEW.id)));
  v_remaining:=GREATEST(0,NEW.units_delta+LEAST(v_balance_before,0));
  IF v_remaining<=0 THEN RETURN NEW; END IF;
  SELECT x.policy_id,x.rule INTO rule
  FROM private.hr_leave_accrual_rule(NEW.effective_date,NEW.leave_type,NEW.measurement_unit) x;
  IF rule.policy_id IS NULL THEN RAISE EXCEPTION 'An approved entitlement rule is required to allocate this positive leave credit.'; END IF;
  v_method:=rule.rule->>'allocation_method';
  IF v_method IS NOT NULL AND v_method NOT IN('earliest_expiry','oldest_credit','newest_credit') THEN
   RAISE EXCEPTION 'The approved allocation_method is not supported.';
  END IF;
  IF rule.rule->>'expiry_method'='days_after_credit' THEN
   IF COALESCE(v_method,'') NOT IN('earliest_expiry','oldest_credit','newest_credit')
    OR COALESCE(rule.rule->>'expiry_days','') !~ '^[0-9]+(source_entry_id,employee_id,leave_type,measurement_unit,granted_units,grant_date,expires_on,policy_setting_id)
  VALUES(NEW.id,NEW.employee_id,NEW.leave_type,NEW.measurement_unit,v_remaining,NEW.effective_date,
   CASE WHEN rule.rule->>'expiry_method'='days_after_credit'
        THEN NEW.effective_date+(rule.rule->>'expiry_days')::integer ELSE NULL END,rule.policy_id)
  ON CONFLICT(source_entry_id) DO NOTHING;
  RETURN NEW;
 END IF;
 v_remaining:=abs(NEW.units_delta);
 IF NEW.entry_type='leave_expiry' THEN
  SELECT lot_id INTO v_target FROM public.hr_leave_expiry_batch_items WHERE id=NEW.expiry_item_id;
  IF v_target IS NULL THEN RAISE EXCEPTION 'Expiry posting must reference its approved allocation lot.'; END IF;
  PERFORM 1 FROM public.hr_leave_balance_lots WHERE id=v_target FOR UPDATE;
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=v_target GROUP BY l.id,l.granted_units;
  IF v_available IS NULL OR v_available<v_remaining THEN RAISE EXCEPTION 'The selected expiry lot no longer has sufficient available units.'; END IF;
  INSERT INTO public.hr_leave_lot_movements(lot_id,balance_entry_id,units,movement_type)
  VALUES(v_target,NEW.id,v_remaining,'expiry');
  RETURN NEW;
 END IF;
 SELECT x.policy_id,x.rule INTO rule
 FROM private.hr_leave_accrual_rule(NEW.effective_date,NEW.leave_type,NEW.measurement_unit) x;
 v_method:=rule.rule->>'allocation_method';
 IF COALESCE(v_method,'') NOT IN('earliest_expiry','oldest_credit','newest_credit') THEN
  IF EXISTS(
   SELECT 1 FROM public.hr_leave_balance_lots l
   WHERE l.employee_id=NEW.employee_id AND l.leave_type=NEW.leave_type AND l.measurement_unit=NEW.measurement_unit
    AND NOT l.legacy_opening AND l.expires_on IS NOT NULL
    AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
  ) THEN
   RAISE EXCEPTION 'An approved allocation_method must be configured before posting debits against expiring grant lots.';
  END IF;
 END IF;
 FOR v_lot IN
  SELECT l.id
  FROM public.hr_leave_balance_lots l
  WHERE l.employee_id=NEW.employee_id AND l.leave_type=NEW.leave_type AND l.measurement_unit=NEW.measurement_unit
   AND (l.legacy_opening OR l.grant_date<=NEW.effective_date)
   AND (SELECT l.granted_units-COALESCE(sum(m.units),0) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id)>0
  ORDER BY CASE WHEN l.legacy_opening THEN 1 ELSE 0 END,
   CASE WHEN v_method='earliest_expiry' THEN l.expires_on END ASC NULLS LAST,
   CASE WHEN v_method='oldest_credit' OR v_method IS NULL THEN l.grant_date END ASC,
   CASE WHEN v_method='newest_credit' THEN l.grant_date END DESC,
   l.id
  FOR UPDATE
 LOOP
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=v_lot GROUP BY l.id,l.granted_units;
  v_take:=LEAST(v_remaining,v_available);
  IF v_take>0 THEN
   INSERT INTO public.hr_leave_lot_movements(lot_id,balance_entry_id,units,movement_type)
   VALUES(v_lot,NEW.id,v_take,'debit');
   v_remaining:=v_remaining-v_take;
  END IF;
  EXIT WHEN v_remaining<=0;
 END LOOP;
 IF v_remaining>0 THEN
  IF COALESCE((rule.rule->>'allow_negative_balance')::boolean,false) THEN RETURN NEW; END IF;
  RAISE EXCEPTION 'This posting exceeds the grant lots available for allocation. Reconcile legacy balance history before posting.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.track_hr_leave_balance_lot() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.track_hr_leave_balance_lot() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_balance_lot_track AFTER INSERT ON public.hr_leave_balance_entries
 FOR EACH ROW EXECUTE FUNCTION private.track_hr_leave_balance_lot();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(p_leave_type text,p_measurement_unit text,p_as_of_date date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy uuid; v_batch uuid; v_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_as_of_date IS NULL OR p_as_of_date>current_date OR p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN RAISE EXCEPTION 'Enter a valid leave type, unit and an expiry review date no later than today.'; END IF;
 SELECT s.id INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=p_as_of_date AND (s.effective_to IS NULL OR s.effective_to>=p_as_of_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF v_policy IS NULL THEN RAISE EXCEPTION 'An approved HR policy must cover this expiry review date.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':expiry:'||p_as_of_date::text,0));
 IF EXISTS(SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit) AND b.as_of_date=p_as_of_date
  AND (d.id IS NULL OR d.decision='approved')) THEN
  RAISE EXCEPTION 'A pending or approved expiry batch already exists for this date and leave type.';
 END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,as_of_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_as_of_date,v_policy,NULLIF(btrim(p_notes),''),auth.uid()) RETURNING id INTO v_batch;
 INSERT INTO public.hr_leave_expiry_batch_items(batch_id,lot_id,employee_id,grant_date,expires_on,available_units)
 SELECT v_batch,l.id,l.employee_id,l.grant_date,l.expires_on,
  l.granted_units-COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
 FROM public.hr_leave_balance_lots l
 WHERE l.leave_type=btrim(p_leave_type) AND l.measurement_unit=btrim(p_measurement_unit)
  AND NOT l.legacy_opening AND l.expires_on<=p_as_of_date
  AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count=0 THEN RAISE EXCEPTION 'No unexpired eligible grant lots were found for this date.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave expiry review batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'as_of_date',p_as_of_date,'lot_count',v_count,'policy_setting_id',v_policy));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_as_of_date date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_as_of_date,p_notes) $$;
ALTER FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_creator uuid; item record; v_available numeric;
BEGIN
 SELECT created_by INTO v_creator FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id;
 IF v_creator=NEW.decided_by THEN RAISE EXCEPTION 'The batch creator cannot approve their own expiry batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision<>'approved' THEN RETURN NEW; END IF;
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b
  JOIN public.hr_leave_balance_lots l ON l.leave_type=b.leave_type AND l.measurement_unit=b.measurement_unit
  WHERE b.id=NEW.batch_id AND NOT l.legacy_opening AND l.expires_on<=b.as_of_date
   AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
   AND NOT EXISTS(SELECT 1 FROM public.hr_leave_expiry_batch_items i WHERE i.batch_id=b.id AND i.lot_id=l.id)
 ) THEN RAISE EXCEPTION 'Eligible grant lots changed after batch creation. Reject and recreate the expiry batch.'; END IF;
 FOR item IN SELECT i.* FROM public.hr_leave_expiry_batch_items i WHERE i.batch_id=NEW.batch_id ORDER BY i.lot_id FOR UPDATE LOOP
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=item.lot_id GROUP BY l.id,l.granted_units;
  IF v_available IS DISTINCT FROM item.available_units THEN
   RAISE EXCEPTION 'Grant availability changed after batch creation. Reject and recreate the expiry batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  SELECT l.employee_id,l.leave_type,l.measurement_unit,-item.available_units,'leave_expiry',b.as_of_date,b.policy_setting_id,item.id,'Approved leave expiry',NEW.decided_by
  FROM public.hr_leave_balance_lots l JOIN public.hr_leave_expiry_batches b ON b.id=NEW.batch_id WHERE l.id=item.lot_id;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to approve leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_batch_id IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE TRIGGER hr_leave_balance_lots_audit AFTER INSERT ON public.hr_leave_balance_lots
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_lot_movements_audit AFTER INSERT ON public.hr_leave_lot_movements
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE TRIGGER hr_leave_balance_lots_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_balance_lots
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_lot_movements_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_lot_movements
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

-- Allow expiry managers and approvers to read HR policy options.
CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews') OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 THEN
    RAISE EXCEPTION 'An approved expiry_days value and allocation_method are required when expiry is enabled.';
   END IF;
  ELSIF COALESCE(v_method,'')='' THEN
   RETURN NEW;
  END IF;
  INSERT INTO public.hr_leave_balance_lots(source_entry_id,employee_id,leave_type,measurement_unit,granted_units,grant_date,expires_on,policy_setting_id)
  VALUES(NEW.id,NEW.employee_id,NEW.leave_type,NEW.measurement_unit,v_remaining,NEW.effective_date,
   CASE WHEN rule.rule->>'expiry_method'='days_after_credit'
        THEN NEW.effective_date+(rule.rule->>'expiry_days')::integer ELSE NULL END,rule.policy_id)
  ON CONFLICT(source_entry_id) DO NOTHING;
  RETURN NEW;
 END IF;
 v_remaining:=abs(NEW.units_delta);
 IF NEW.entry_type='leave_expiry' THEN
  SELECT lot_id INTO v_target FROM public.hr_leave_expiry_batch_items WHERE id=NEW.expiry_item_id;
  IF v_target IS NULL THEN RAISE EXCEPTION 'Expiry posting must reference its approved allocation lot.'; END IF;
  PERFORM 1 FROM public.hr_leave_balance_lots WHERE id=v_target FOR UPDATE;
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=v_target GROUP BY l.id,l.granted_units;
  IF v_available IS NULL OR v_available<v_remaining THEN RAISE EXCEPTION 'The selected expiry lot no longer has sufficient available units.'; END IF;
  INSERT INTO public.hr_leave_lot_movements(lot_id,balance_entry_id,units,movement_type)
  VALUES(v_target,NEW.id,v_remaining,'expiry');
  RETURN NEW;
 END IF;
 SELECT x.policy_id,x.rule INTO rule
 FROM private.hr_leave_accrual_rule(NEW.effective_date,NEW.leave_type,NEW.measurement_unit) x;
 v_method:=rule.rule->>'allocation_method';
 IF COALESCE(v_method,'') NOT IN('earliest_expiry','oldest_credit','newest_credit') THEN
  IF EXISTS(
   SELECT 1 FROM public.hr_leave_balance_lots l
   WHERE l.employee_id=NEW.employee_id AND l.leave_type=NEW.leave_type AND l.measurement_unit=NEW.measurement_unit
    AND NOT l.legacy_opening AND l.expires_on IS NOT NULL
    AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
  ) THEN
   RAISE EXCEPTION 'An approved allocation_method must be configured before posting debits against expiring grant lots.';
  END IF;
  RETURN NEW;
 END IF;
 FOR v_lot IN
  SELECT l.id
  FROM public.hr_leave_balance_lots l
  WHERE l.employee_id=NEW.employee_id AND l.leave_type=NEW.leave_type AND l.measurement_unit=NEW.measurement_unit
   AND (l.legacy_opening OR l.grant_date<=NEW.effective_date)
   AND (SELECT l.granted_units-COALESCE(sum(m.units),0) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id)>0
  ORDER BY CASE WHEN l.legacy_opening THEN 1 ELSE 0 END,
   CASE WHEN v_method='earliest_expiry' THEN l.expires_on END ASC NULLS LAST,
   CASE WHEN v_method='oldest_credit' THEN l.grant_date END ASC,
   CASE WHEN v_method='newest_credit' THEN l.grant_date END DESC,
   l.id
  FOR UPDATE
 LOOP
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=v_lot GROUP BY l.id,l.granted_units;
  v_take:=LEAST(v_remaining,v_available);
  IF v_take>0 THEN
   INSERT INTO public.hr_leave_lot_movements(lot_id,balance_entry_id,units,movement_type)
   VALUES(v_lot,NEW.id,v_take,'debit');
   v_remaining:=v_remaining-v_take;
  END IF;
  EXIT WHEN v_remaining<=0;
 END LOOP;
 IF v_remaining>0 THEN
  IF COALESCE((rule.rule->>'allow_negative_balance')::boolean,false) THEN RETURN NEW; END IF;
  RAISE EXCEPTION 'This posting exceeds the grant lots available for allocation. Reconcile legacy balance history before posting.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.track_hr_leave_balance_lot() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.track_hr_leave_balance_lot() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_balance_lot_track AFTER INSERT ON public.hr_leave_balance_entries
 FOR EACH ROW EXECUTE FUNCTION private.track_hr_leave_balance_lot();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(p_leave_type text,p_measurement_unit text,p_as_of_date date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy uuid; v_batch uuid; v_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_as_of_date IS NULL OR p_as_of_date>current_date OR p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN RAISE EXCEPTION 'Enter a valid leave type, unit and an expiry review date no later than today.'; END IF;
 SELECT s.id INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=p_as_of_date AND (s.effective_to IS NULL OR s.effective_to>=p_as_of_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF v_policy IS NULL THEN RAISE EXCEPTION 'An approved HR policy must cover this expiry review date.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':expiry:'||p_as_of_date::text,0));
 IF EXISTS(SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit) AND b.as_of_date=p_as_of_date
  AND (d.id IS NULL OR d.decision='approved')) THEN
  RAISE EXCEPTION 'A pending or approved expiry batch already exists for this date and leave type.';
 END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,as_of_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_as_of_date,v_policy,NULLIF(btrim(p_notes),''),auth.uid()) RETURNING id INTO v_batch;
 INSERT INTO public.hr_leave_expiry_batch_items(batch_id,lot_id,employee_id,grant_date,expires_on,available_units)
 SELECT v_batch,l.id,l.employee_id,l.grant_date,l.expires_on,
  l.granted_units-COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
 FROM public.hr_leave_balance_lots l
 WHERE l.leave_type=btrim(p_leave_type) AND l.measurement_unit=btrim(p_measurement_unit)
  AND NOT l.legacy_opening AND l.expires_on<=p_as_of_date
  AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count=0 THEN RAISE EXCEPTION 'No unexpired eligible grant lots were found for this date.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave expiry review batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'as_of_date',p_as_of_date,'lot_count',v_count,'policy_setting_id',v_policy));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_as_of_date date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_as_of_date,p_notes) $$;
ALTER FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_creator uuid; item record; v_available numeric;
BEGIN
 SELECT created_by INTO v_creator FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id;
 IF v_creator=NEW.decided_by THEN RAISE EXCEPTION 'The batch creator cannot approve their own expiry batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision<>'approved' THEN RETURN NEW; END IF;
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b
  JOIN public.hr_leave_balance_lots l ON l.leave_type=b.leave_type AND l.measurement_unit=b.measurement_unit
  WHERE b.id=NEW.batch_id AND NOT l.legacy_opening AND l.expires_on<=b.as_of_date
   AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
   AND NOT EXISTS(SELECT 1 FROM public.hr_leave_expiry_batch_items i WHERE i.batch_id=b.id AND i.lot_id=l.id)
 ) THEN RAISE EXCEPTION 'Eligible grant lots changed after batch creation. Reject and recreate the expiry batch.'; END IF;
 FOR item IN SELECT i.* FROM public.hr_leave_expiry_batch_items i WHERE i.batch_id=NEW.batch_id ORDER BY i.lot_id FOR UPDATE LOOP
  SELECT l.granted_units-COALESCE(sum(m.units),0) INTO v_available
  FROM public.hr_leave_balance_lots l LEFT JOIN public.hr_leave_lot_movements m ON m.lot_id=l.id
  WHERE l.id=item.lot_id GROUP BY l.id,l.granted_units;
  IF v_available IS DISTINCT FROM item.available_units THEN
   RAISE EXCEPTION 'Grant availability changed after batch creation. Reject and recreate the expiry batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  SELECT l.employee_id,l.leave_type,l.measurement_unit,-item.available_units,'leave_expiry',b.as_of_date,b.policy_setting_id,item.id,'Approved leave expiry',NEW.decided_by
  FROM public.hr_leave_balance_lots l JOIN public.hr_leave_expiry_batches b ON b.id=NEW.batch_id WHERE l.id=item.lot_id;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to approve leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_batch_id IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE TRIGGER hr_leave_balance_lots_audit AFTER INSERT ON public.hr_leave_balance_lots
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_lot_movements_audit AFTER INSERT ON public.hr_leave_lot_movements
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE TRIGGER hr_leave_balance_lots_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_balance_lots
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_lot_movements_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_lot_movements
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

-- Allow expiry managers and approvers to read HR policy options.
CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews') OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
