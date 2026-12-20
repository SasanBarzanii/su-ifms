-- Manual, policy-driven leave-year carry-forward. No carry-forward policy is seeded or assumed.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','manage_leave_carry_forward','Create leave carry-forward batches'),
 ('hr','approve_leave_carry_forward','Approve or reject leave carry-forward batches')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_leave_carry_forward_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_leave_carry_forward_period_idx ON public.hr_leave_carry_forward_batches(policy_setting_id,leave_type,measurement_unit,period_start,period_end);
CREATE TABLE public.hr_leave_carry_forward_batch_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.hr_leave_carry_forward_batches(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 opening_balance numeric(12,2) NOT NULL,
 carry_forward_units numeric(12,2) NOT NULL,
 adjustment_delta numeric(12,2) NOT NULL,
 employment_type_snapshot text NOT NULL,
 employment_status_snapshot text NOT NULL,
 appointment_date_snapshot date NOT NULL,
 separation_date_snapshot date,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,employee_id),
 CHECK(carry_forward_units-opening_balance=adjustment_delta)
);
CREATE TABLE public.hr_leave_carry_forward_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.hr_leave_carry_forward_batches(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_leave_balance_entries ADD COLUMN carry_forward_item_id uuid UNIQUE REFERENCES public.hr_leave_carry_forward_batch_items(id) ON DELETE RESTRICT;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_entry_type_check;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_origin_check;
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_entry_type_check
 CHECK(entry_type IN('manual_credit','manual_debit','leave_usage','entitlement_accrual','carry_forward_adjustment'));
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_origin_check
 CHECK(
  (entry_type='leave_usage' AND leave_request_id IS NOT NULL AND units_delta<0 AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL)
  OR (entry_type IN('manual_credit','manual_debit') AND leave_request_id IS NULL AND adjustment_id IS NOT NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL)
  OR (entry_type='entitlement_accrual' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NOT NULL AND carry_forward_item_id IS NULL AND units_delta>0)
  OR (entry_type='carry_forward_adjustment' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NOT NULL AND units_delta<>0)
);

ALTER TABLE public.hr_leave_carry_forward_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_carry_forward_batches FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_carry_forward_batch_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_carry_forward_batch_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_carry_forward_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_carry_forward_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_carry_forward_batches,public.hr_leave_carry_forward_batch_items,public.hr_leave_carry_forward_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.hr_leave_carry_forward_batches,public.hr_leave_carry_forward_batch_items,public.hr_leave_carry_forward_decisions TO authenticated;
CREATE POLICY hr_leave_carry_forward_batches_select ON public.hr_leave_carry_forward_batches FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')));
CREATE POLICY hr_leave_carry_forward_items_select ON public.hr_leave_carry_forward_batch_items FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')));
CREATE POLICY hr_leave_carry_forward_decisions_select ON public.hr_leave_carry_forward_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')));

CREATE OR REPLACE FUNCTION private.validate_hr_leave_carry_forward_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; r jsonb; mode text;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RETURN NEW; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v->'leave_entitlement_rules') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(v->'leave_entitlement_rules') LOOP
  mode:=r->>'carry_forward_mode';
  IF mode IS NULL THEN CONTINUE; END IF;
  IF mode NOT IN('none','all','capped','percentage')
   OR r->>'carry_forward_scope' IS DISTINCT FROM 'total_balance'
   OR r->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
   OR jsonb_typeof(r->'eligible_employment_types') IS DISTINCT FROM 'array'
   OR jsonb_typeof(r->'eligible_employment_statuses') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Carry-forward requires a supported mode, total_balance scope, batch_date eligibility and configured employment eligibility arrays.';
  END IF;
  IF jsonb_array_length(r->'eligible_employment_types')=0 OR jsonb_array_length(r->'eligible_employment_statuses')=0 THEN
   RAISE EXCEPTION 'Carry-forward eligibility arrays cannot be empty.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'eligible_employment_types') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0)
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'eligible_employment_statuses') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0) THEN
   RAISE EXCEPTION 'Carry-forward eligibility values must be nonblank strings.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(r->'eligible_employment_types') x WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_types') e WHERE e->>'value'=x))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(r->'eligible_employment_statuses') x WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_statuses') e WHERE e->>'value'=x)) THEN
   RAISE EXCEPTION 'Carry-forward eligibility must match configured employment types and statuses.';
  END IF;
  IF mode='capped' THEN
   IF COALESCE(r->>'carry_forward_limit','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'capped carry-forward requires a nonnegative carry_forward_limit.'; END IF;
   IF (r->>'carry_forward_limit')::numeric<0 OR r ? 'carry_forward_percentage' AND r->'carry_forward_percentage'<>'null'::jsonb THEN RAISE EXCEPTION 'capped carry-forward requires a nonnegative limit and no percentage.'; END IF;
  ELSIF mode='percentage' THEN
   IF COALESCE(r->>'carry_forward_percentage','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'percentage carry-forward requires carry_forward_percentage from 0 to 100.'; END IF;
   IF (r->>'carry_forward_percentage')::numeric<0 OR (r->>'carry_forward_percentage')::numeric>100 OR r ? 'carry_forward_limit' AND r->'carry_forward_limit'<>'null'::jsonb THEN RAISE EXCEPTION 'percentage carry-forward requires a percentage from 0 to 100 and no fixed limit.'; END IF;
  ELSE
   IF r ? 'carry_forward_limit' AND r->'carry_forward_limit'<>'null'::jsonb OR r ? 'carry_forward_percentage' AND r->'carry_forward_percentage'<>'null'::jsonb THEN RAISE EXCEPTION 'none/all carry-forward modes do not use a limit or percentage.'; END IF;
  END IF;
  IF r ? 'minimum_service_calendar_days' AND r->'minimum_service_calendar_days'<>'null'::jsonb
   AND COALESCE(r->>'minimum_service_calendar_days','') !~ '^[0-9]+
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_carry_forward_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_carry_forward_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_carry_forward
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_carry_forward_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_carry_forward_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_limit numeric; v_pct numeric; v_max numeric;
 v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric; v_carry numeric; v_delta numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_carry_forward') THEN
  RAISE EXCEPTION 'You do not have permission to create carry-forward batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and leave-year period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=p_period_end)) THEN
  RAISE EXCEPTION 'One approved HR policy version must cover the entire carry-forward period.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
 OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must be configured for this period.';
 END IF;
 v_mode:=v_rule->>'carry_forward_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','all','capped','percentage')
  OR v_rule->>'carry_forward_scope' IS DISTINCT FROM 'total_balance'
  OR v_rule->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
  OR jsonb_typeof(v_rule->'eligible_employment_types') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_rule->'eligible_employment_statuses') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'The approved rule must explicitly configure carry-forward mode, total-balance scope and batch-date employee eligibility.';
 END IF;
 IF jsonb_array_length(v_rule->'eligible_employment_types')=0 OR jsonb_array_length(v_rule->'eligible_employment_statuses')=0 THEN
  RAISE EXCEPTION 'Carry-forward eligibility lists cannot be empty.';
 END IF;
 IF v_mode='capped' THEN
  IF COALESCE(v_rule->>'carry_forward_limit','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved capped rule requires a nonnegative carry-forward limit.'; END IF;
  v_limit:=(v_rule->>'carry_forward_limit')::numeric;
 ELSIF v_mode='percentage' THEN
  IF COALESCE(v_rule->>'carry_forward_percentage','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved percentage rule requires a percentage from 0 to 100.'; END IF;
  v_pct:=(v_rule->>'carry_forward_percentage')::numeric;
  IF v_pct<0 OR v_pct>100 THEN RAISE EXCEPTION 'The carry-forward percentage must be from 0 to 100.'; END IF;
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'Minimum service calendar days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 IF v_rule ? 'maximum_balance' AND v_rule->'maximum_balance'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'Maximum balance must be a nonnegative amount.'; END IF;
  v_max:=(v_rule->>'maximum_balance')::numeric;
 ELSE v_max:=NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':'||p_period_start::text||':'||p_period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  LEFT JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved carry-forward batch already exists for this leave period.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_batches(leave_type,measurement_unit,period_start,period_end,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_types'))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_statuses'))
   AND e.appointment_date<=p_period_end
   AND (e.separation_date IS NULL OR e.separation_date>=p_period_start)
   AND e.appointment_date+v_min_service<=p_period_end
  ORDER BY e.id
 LOOP
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),p_period_end);
  IF v_balance<=0 THEN v_carry:=v_balance;
  ELSIF v_mode='none' THEN v_carry:=0;
  ELSIF v_mode='all' THEN v_carry:=v_balance;
  ELSIF v_mode='capped' THEN v_carry:=LEAST(v_balance,v_limit);
  ELSE v_carry:=round(v_balance*v_pct/100,2);
  END IF;
  IF v_max IS NOT NULL AND v_carry>v_max THEN v_carry:=v_max; END IF;
  v_delta:=v_carry-v_balance;
  INSERT INTO public.hr_leave_carry_forward_batch_items(batch_id,employee_id,opening_balance,carry_forward_units,adjustment_delta,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
  VALUES(v_batch,v_employee.id,v_balance,v_carry,v_delta,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No employees match the approved carry-forward eligibility rule.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_carry_forward_batch','hr','hr_leave_carry_forward_batches',v_batch,'Created a leave carry-forward batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_carry_forward_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.hr_leave_carry_forward_batches%ROWTYPE; v_item record; v_balance numeric;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_carry_forward_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The batch creator cannot approve the same carry-forward batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.period_start::text||':'||v_batch.period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id AND d.decision='approved'
  WHERE b.id<>v_batch.id AND b.policy_setting_id=v_batch.policy_setting_id AND b.leave_type=v_batch.leave_type
   AND b.measurement_unit=v_batch.measurement_unit AND b.period_start=v_batch.period_start AND b.period_end=v_batch.period_end
 ) THEN RAISE EXCEPTION 'Another carry-forward batch has already been approved for this period.'; END IF;
 FOR v_item IN SELECT * FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.period_end);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after batch creation. Reject this batch and create a fresh batch before approval.';
  END IF;
  IF v_item.adjustment_delta<>0 THEN
   INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,carry_forward_item_id,description,created_by)
   VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_item.adjustment_delta,'carry_forward_adjustment',v_batch.period_end,v_batch.policy_setting_id,v_item.id,'Approved carry-forward batch '||v_batch.id,NEW.decided_by);
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_carry_forward_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_carry_forward_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_carry_forward_post AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_carry_forward_decision();

CREATE TRIGGER hr_leave_carry_forward_batches_audit AFTER INSERT ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_items_audit AFTER INSERT ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_decisions_audit AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.create_hr_leave_carry_forward_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_notes)
$$;
CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_carry_forward') THEN RAISE EXCEPTION 'You do not have permission to decide carry-forward batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid carry-forward decision.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 THEN
   RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number or null.';
  END IF;
  IF r ? 'maximum_balance' AND r->'maximum_balance'<>'null'::jsonb THEN
   IF COALESCE(r->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_carry_forward_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_carry_forward_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_carry_forward
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_carry_forward_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_carry_forward_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_limit numeric; v_pct numeric; v_max numeric;
 v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric; v_carry numeric; v_delta numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_carry_forward') THEN
  RAISE EXCEPTION 'You do not have permission to create carry-forward batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and leave-year period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=p_period_end)) THEN
  RAISE EXCEPTION 'One approved HR policy version must cover the entire carry-forward period.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
 OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must be configured for this period.';
 END IF;
 v_mode:=v_rule->>'carry_forward_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','all','capped','percentage')
  OR v_rule->>'carry_forward_scope' IS DISTINCT FROM 'total_balance'
  OR v_rule->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
  OR jsonb_typeof(v_rule->'eligible_employment_types') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_rule->'eligible_employment_statuses') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'The approved rule must explicitly configure carry-forward mode, total-balance scope and batch-date employee eligibility.';
 END IF;
 IF jsonb_array_length(v_rule->'eligible_employment_types')=0 OR jsonb_array_length(v_rule->'eligible_employment_statuses')=0 THEN
  RAISE EXCEPTION 'Carry-forward eligibility lists cannot be empty.';
 END IF;
 IF v_mode='capped' THEN
  IF COALESCE(v_rule->>'carry_forward_limit','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved capped rule requires a nonnegative carry-forward limit.'; END IF;
  v_limit:=(v_rule->>'carry_forward_limit')::numeric;
 ELSIF v_mode='percentage' THEN
  IF COALESCE(v_rule->>'carry_forward_percentage','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved percentage rule requires a percentage from 0 to 100.'; END IF;
  v_pct:=(v_rule->>'carry_forward_percentage')::numeric;
  IF v_pct<0 OR v_pct>100 THEN RAISE EXCEPTION 'The carry-forward percentage must be from 0 to 100.'; END IF;
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'Minimum service calendar days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 IF v_rule ? 'maximum_balance' AND v_rule->'maximum_balance'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'Maximum balance must be a nonnegative amount.'; END IF;
  v_max:=(v_rule->>'maximum_balance')::numeric;
 ELSE v_max:=NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':'||p_period_start::text||':'||p_period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  LEFT JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved carry-forward batch already exists for this leave period.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_batches(leave_type,measurement_unit,period_start,period_end,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_types'))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_statuses'))
   AND e.appointment_date<=p_period_end
   AND (e.separation_date IS NULL OR e.separation_date>=p_period_start)
   AND e.appointment_date+v_min_service<=p_period_end
  ORDER BY e.id
 LOOP
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),p_period_end);
  IF v_balance<=0 THEN v_carry:=v_balance;
  ELSIF v_mode='none' THEN v_carry:=0;
  ELSIF v_mode='all' THEN v_carry:=v_balance;
  ELSIF v_mode='capped' THEN v_carry:=LEAST(v_balance,v_limit);
  ELSE v_carry:=round(v_balance*v_pct/100,2);
  END IF;
  IF v_max IS NOT NULL AND v_carry>v_max THEN v_carry:=v_max; END IF;
  v_delta:=v_carry-v_balance;
  INSERT INTO public.hr_leave_carry_forward_batch_items(batch_id,employee_id,opening_balance,carry_forward_units,adjustment_delta,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
  VALUES(v_batch,v_employee.id,v_balance,v_carry,v_delta,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No employees match the approved carry-forward eligibility rule.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_carry_forward_batch','hr','hr_leave_carry_forward_batches',v_batch,'Created a leave carry-forward batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_carry_forward_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.hr_leave_carry_forward_batches%ROWTYPE; v_item record; v_balance numeric;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_carry_forward_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The batch creator cannot approve the same carry-forward batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.period_start::text||':'||v_batch.period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id AND d.decision='approved'
  WHERE b.id<>v_batch.id AND b.policy_setting_id=v_batch.policy_setting_id AND b.leave_type=v_batch.leave_type
   AND b.measurement_unit=v_batch.measurement_unit AND b.period_start=v_batch.period_start AND b.period_end=v_batch.period_end
 ) THEN RAISE EXCEPTION 'Another carry-forward batch has already been approved for this period.'; END IF;
 FOR v_item IN SELECT * FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.period_end);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after batch creation. Reject this batch and create a fresh batch before approval.';
  END IF;
  IF v_item.adjustment_delta<>0 THEN
   INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,carry_forward_item_id,description,created_by)
   VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_item.adjustment_delta,'carry_forward_adjustment',v_batch.period_end,v_batch.policy_setting_id,v_item.id,'Approved carry-forward batch '||v_batch.id,NEW.decided_by);
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_carry_forward_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_carry_forward_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_carry_forward_post AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_carry_forward_decision();

CREATE TRIGGER hr_leave_carry_forward_batches_audit AFTER INSERT ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_items_audit AFTER INSERT ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_decisions_audit AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.create_hr_leave_carry_forward_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_notes)
$$;
CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_carry_forward') THEN RAISE EXCEPTION 'You do not have permission to decide carry-forward batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid carry-forward decision.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 THEN RAISE EXCEPTION 'maximum_balance must be a nonnegative amount or null.'; END IF;
   IF (r->>'maximum_balance')::numeric<0 THEN RAISE EXCEPTION 'maximum_balance must be a nonnegative amount or null.'; END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_carry_forward_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_carry_forward_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_carry_forward
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_carry_forward_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_carry_forward_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_limit numeric; v_pct numeric; v_max numeric;
 v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric; v_carry numeric; v_delta numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_carry_forward') THEN
  RAISE EXCEPTION 'You do not have permission to create carry-forward batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and leave-year period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=p_period_end)) THEN
  RAISE EXCEPTION 'One approved HR policy version must cover the entire carry-forward period.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
 OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must be configured for this period.';
 END IF;
 v_mode:=v_rule->>'carry_forward_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','all','capped','percentage')
  OR v_rule->>'carry_forward_scope' IS DISTINCT FROM 'total_balance'
  OR v_rule->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
  OR jsonb_typeof(v_rule->'eligible_employment_types') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_rule->'eligible_employment_statuses') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'The approved rule must explicitly configure carry-forward mode, total-balance scope and batch-date employee eligibility.';
 END IF;
 IF jsonb_array_length(v_rule->'eligible_employment_types')=0 OR jsonb_array_length(v_rule->'eligible_employment_statuses')=0 THEN
  RAISE EXCEPTION 'Carry-forward eligibility lists cannot be empty.';
 END IF;
 IF v_mode='capped' THEN
  IF COALESCE(v_rule->>'carry_forward_limit','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved capped rule requires a nonnegative carry-forward limit.'; END IF;
  v_limit:=(v_rule->>'carry_forward_limit')::numeric;
 ELSIF v_mode='percentage' THEN
  IF COALESCE(v_rule->>'carry_forward_percentage','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'The approved percentage rule requires a percentage from 0 to 100.'; END IF;
  v_pct:=(v_rule->>'carry_forward_percentage')::numeric;
  IF v_pct<0 OR v_pct>100 THEN RAISE EXCEPTION 'The carry-forward percentage must be from 0 to 100.'; END IF;
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'Minimum service calendar days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 IF v_rule ? 'maximum_balance' AND v_rule->'maximum_balance'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'Maximum balance must be a nonnegative amount.'; END IF;
  v_max:=(v_rule->>'maximum_balance')::numeric;
 ELSE v_max:=NULL; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':'||p_period_start::text||':'||p_period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  LEFT JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved carry-forward batch already exists for this leave period.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_batches(leave_type,measurement_unit,period_start,period_end,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_types'))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_statuses'))
   AND e.appointment_date<=p_period_end
   AND (e.separation_date IS NULL OR e.separation_date>=p_period_start)
   AND e.appointment_date+v_min_service<=p_period_end
  ORDER BY e.id
 LOOP
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),p_period_end);
  IF v_balance<=0 THEN v_carry:=v_balance;
  ELSIF v_mode='none' THEN v_carry:=0;
  ELSIF v_mode='all' THEN v_carry:=v_balance;
  ELSIF v_mode='capped' THEN v_carry:=LEAST(v_balance,v_limit);
  ELSE v_carry:=round(v_balance*v_pct/100,2);
  END IF;
  IF v_max IS NOT NULL AND v_carry>v_max THEN v_carry:=v_max; END IF;
  v_delta:=v_carry-v_balance;
  INSERT INTO public.hr_leave_carry_forward_batch_items(batch_id,employee_id,opening_balance,carry_forward_units,adjustment_delta,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
  VALUES(v_batch,v_employee.id,v_balance,v_carry,v_delta,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No employees match the approved carry-forward eligibility rule.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_carry_forward_batch','hr','hr_leave_carry_forward_batches',v_batch,'Created a leave carry-forward batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_carry_forward_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.hr_leave_carry_forward_batches%ROWTYPE; v_item record; v_balance numeric;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_carry_forward_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The batch creator cannot approve the same carry-forward batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.period_start::text||':'||v_batch.period_end::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_carry_forward_batches b
  JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id AND d.decision='approved'
  WHERE b.id<>v_batch.id AND b.policy_setting_id=v_batch.policy_setting_id AND b.leave_type=v_batch.leave_type
   AND b.measurement_unit=v_batch.measurement_unit AND b.period_start=v_batch.period_start AND b.period_end=v_batch.period_end
 ) THEN RAISE EXCEPTION 'Another carry-forward batch has already been approved for this period.'; END IF;
 FOR v_item IN SELECT * FROM public.hr_leave_carry_forward_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.period_end);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after batch creation. Reject this batch and create a fresh batch before approval.';
  END IF;
  IF v_item.adjustment_delta<>0 THEN
   INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,carry_forward_item_id,description,created_by)
   VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_item.adjustment_delta,'carry_forward_adjustment',v_batch.period_end,v_batch.policy_setting_id,v_item.id,'Approved carry-forward batch '||v_batch.id,NEW.decided_by);
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_carry_forward_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_carry_forward_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_carry_forward_post AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_carry_forward_decision();

CREATE TRIGGER hr_leave_carry_forward_batches_audit AFTER INSERT ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_items_audit AFTER INSERT ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_decisions_audit AFTER INSERT ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_carry_forward_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_carry_forward_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_carry_forward_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.create_hr_leave_carry_forward_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_notes)
$$;
CREATE OR REPLACE FUNCTION public.hr_leave_carry_forward_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_carry_forward') THEN RAISE EXCEPTION 'You do not have permission to decide carry-forward batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid carry-forward decision.'; END IF;
 INSERT INTO public.hr_leave_carry_forward_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_carry_forward_batch(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_batch_create(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_carry_forward_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
