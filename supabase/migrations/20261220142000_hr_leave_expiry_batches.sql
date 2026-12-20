-- Manual, policy-driven leave expiry batches. Expiry is never automatic.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','manage_leave_expiry','Create leave expiry batches'),
 ('hr','approve_leave_expiry','Approve or reject leave expiry batches')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_leave_expiry_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 expiry_date date NOT NULL CHECK(expiry_date>=period_end),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(policy_setting_id,leave_type,measurement_unit,period_start,period_end,expiry_date)
);
CREATE TABLE public.hr_leave_expiry_batch_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.hr_leave_expiry_batches(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 opening_balance numeric(12,2) NOT NULL CHECK(opening_balance>0),
 expiry_units numeric(12,2) NOT NULL CHECK(expiry_units>0),
 employment_type_snapshot text NOT NULL,
 employment_status_snapshot text NOT NULL,
 appointment_date_snapshot date NOT NULL,
 separation_date_snapshot date,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,employee_id),
 CHECK(expiry_units<=opening_balance)
);
CREATE TABLE public.hr_leave_expiry_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.hr_leave_expiry_batches(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_leave_balance_entries ADD COLUMN expiry_item_id uuid UNIQUE REFERENCES public.hr_leave_expiry_batch_items(id) ON DELETE RESTRICT;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_entry_type_check;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_origin_check;
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_entry_type_check
 CHECK(entry_type IN('manual_credit','manual_debit','leave_usage','entitlement_accrual','carry_forward_adjustment','leave_expiry'));
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_origin_check
 CHECK(
  (entry_type='leave_usage' AND leave_request_id IS NOT NULL AND units_delta<0 AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL)
  OR (entry_type IN('manual_credit','manual_debit') AND leave_request_id IS NULL AND adjustment_id IS NOT NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL)
  OR (entry_type='entitlement_accrual' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NOT NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NULL AND units_delta>0)
  OR (entry_type='carry_forward_adjustment' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NOT NULL AND expiry_item_id IS NULL AND units_delta<>0)
  OR (entry_type='leave_expiry' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NULL AND carry_forward_item_id IS NULL AND expiry_item_id IS NOT NULL AND units_delta<0)
 );

ALTER TABLE public.hr_leave_expiry_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batches FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batch_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_batch_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_expiry_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_expiry_batches,public.hr_leave_expiry_batch_items,public.hr_leave_expiry_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.hr_leave_expiry_batches,public.hr_leave_expiry_batch_items,public.hr_leave_expiry_decisions TO authenticated;
CREATE POLICY hr_leave_expiry_batches_select ON public.hr_leave_expiry_batches FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_expiry_items_select ON public.hr_leave_expiry_batch_items FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));
CREATE POLICY hr_leave_expiry_decisions_select ON public.hr_leave_expiry_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')));

CREATE OR REPLACE FUNCTION private.validate_hr_leave_expiry_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v jsonb; r jsonb; v_mode text; v_days numeric;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RETURN NEW; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v->'leave_entitlement_rules') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(v->'leave_entitlement_rules') LOOP
  v_mode:=r->>'expiry_mode';
  IF v_mode IS NULL THEN CONTINUE; END IF;
  IF v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
   OR r->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
   RAISE EXCEPTION 'Expiry requires a supported expiry_mode and explicit total_balance scope.';
  END IF;
  IF jsonb_typeof(r->'allow_negative_balance') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'Expiry rules require an explicit allow_negative_balance policy flag.';
  END IF;
  IF jsonb_typeof(r->'eligible_employment_types') IS DISTINCT FROM 'array'
   OR jsonb_typeof(r->'eligible_employment_statuses') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v->'employment_types') IS DISTINCT FROM 'array'
   OR jsonb_typeof(v->'employment_statuses') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Expiry rules require employment eligibility arrays and configured HR employment options.';
  END IF;
  IF jsonb_array_length(r->'eligible_employment_types')=0 OR jsonb_array_length(r->'eligible_employment_statuses')=0 THEN
   RAISE EXCEPTION 'Expiry eligibility arrays cannot be empty.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(r->'eligible_employment_types') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0)
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'eligible_employment_statuses') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0) THEN
   RAISE EXCEPTION 'Expiry eligibility values must be nonblank strings.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(r->'eligible_employment_types') AS x(value) WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_types') e WHERE e->>'value'=x.value))
   OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(r->'eligible_employment_statuses') AS x(value) WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_statuses') e WHERE e->>'value'=x.value)) THEN
   RAISE EXCEPTION 'Expiry eligibility values must match configured employment types and statuses.';
  END IF;
  IF r->>'carry_forward_mode'='none' AND v_mode<>'none' THEN
   RAISE EXCEPTION 'A no-carry-forward rule already expires the total balance at period close; configure expiry_mode=none to avoid conflicting expiry rules.';
  END IF;
  IF v_mode='calendar_days_after_period_end' THEN
   IF COALESCE(r->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*$' THEN
    RAISE EXCEPTION 'calendar_days_after_period_end requires positive expiry_after_calendar_days.';
   END IF;
   v_days:=(r->>'expiry_after_calendar_days')::numeric;
   IF v_days>2147483647 THEN RAISE EXCEPTION 'expiry_after_calendar_days exceeds the supported calendar-day range.'; END IF;
   IF r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb THEN
    RAISE EXCEPTION 'Fixed-day expiry must not also define expiry_date.';
   END IF;
  ELSIF v_mode='manual_date' THEN
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'manual_date expiry must receive its date in the authorized batch, not in the policy rule.';
   END IF;
  ELSE
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'none expiry mode does not use a duration or date.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_days integer; v_expiry date;
 v_types jsonb; v_statuses jsonb; v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and balance period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
  OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must match an approved HR policy.';
 END IF;
 v_mode:=v_rule->>'expiry_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
  OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
  RAISE EXCEPTION 'The approved entitlement rule must explicitly configure expiry mode and total_balance scope.';
 END IF;
 IF v_mode='none' THEN RAISE EXCEPTION 'The approved entitlement rule does not enable leave expiry.'; END IF;
 IF v_mode='calendar_days_after_period_end' THEN
  IF COALESCE(v_rule->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (r->>'expiry_after_calendar_days')::numeric>2147483647 THEN
    RAISE EXCEPTION 'calendar_days_after_period_end requires positive expiry_after_calendar_days.';
   END IF;
   IF r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb THEN RAISE EXCEPTION 'Fixed-day expiry must not also define expiry_date.'; END IF;
  ELSIF v_mode='manual_date' THEN
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN RAISE EXCEPTION 'manual_date expiry must receive its date in the authorized batch, not in the policy rule.'; END IF;
  ELSE
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'none expiry mode does not use a duration or date.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_days integer; v_expiry date;
 v_types jsonb; v_statuses jsonb; v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and balance period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
  OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must match an approved HR policy.';
 END IF;
 v_mode:=v_rule->>'expiry_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
  OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
  RAISE EXCEPTION 'The approved entitlement rule must explicitly configure expiry mode and total_balance scope.';
 END IF;
 IF v_mode='none' THEN RAISE EXCEPTION 'The approved entitlement rule does not enable leave expiry.'; END IF;
 IF v_mode='calendar_days_after_period_end' THEN
  IF COALESCE(v_rule->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*$' THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (v_rule->>'expiry_after_calendar_days')::numeric>2147483647 THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (r->>'expiry_after_calendar_days')::numeric>2147483647 THEN
    RAISE EXCEPTION 'calendar_days_after_period_end requires positive expiry_after_calendar_days.';
   END IF;
   IF r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb THEN RAISE EXCEPTION 'Fixed-day expiry must not also define expiry_date.'; END IF;
  ELSIF v_mode='manual_date' THEN
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN RAISE EXCEPTION 'manual_date expiry must receive its date in the authorized batch, not in the policy rule.'; END IF;
  ELSE
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'none expiry mode does not use a duration or date.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_days integer; v_expiry date;
 v_types jsonb; v_statuses jsonb; v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and balance period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
  OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must match an approved HR policy.';
 END IF;
 v_mode:=v_rule->>'expiry_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
  OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
  RAISE EXCEPTION 'The approved entitlement rule must explicitly configure expiry mode and total_balance scope.';
 END IF;
 IF v_mode='none' THEN RAISE EXCEPTION 'The approved entitlement rule does not enable leave expiry.'; END IF;
 IF v_mode='calendar_days_after_period_end' THEN
  IF COALESCE(v_rule->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*$' THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  IF (v_rule->>'expiry_after_calendar_days')::numeric>2147483647 THEN RAISE EXCEPTION 'expiry_after_calendar_days exceeds the supported calendar-day range.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (r->>'expiry_after_calendar_days')::numeric>2147483647 THEN
    RAISE EXCEPTION 'calendar_days_after_period_end requires positive expiry_after_calendar_days.';
   END IF;
   IF r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb THEN RAISE EXCEPTION 'Fixed-day expiry must not also define expiry_date.'; END IF;
  ELSIF v_mode='manual_date' THEN
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN RAISE EXCEPTION 'manual_date expiry must receive its date in the authorized batch, not in the policy rule.'; END IF;
  ELSE
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'none expiry mode does not use a duration or date.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_days integer; v_expiry date;
 v_types jsonb; v_statuses jsonb; v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and balance period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
  OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must match an approved HR policy.';
 END IF;
 v_mode:=v_rule->>'expiry_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
  OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
  RAISE EXCEPTION 'The approved entitlement rule must explicitly configure expiry mode and total_balance scope.';
 END IF;
 IF v_mode='none' THEN RAISE EXCEPTION 'The approved entitlement rule does not enable leave expiry.'; END IF;
 IF v_mode='calendar_days_after_period_end' THEN
  IF COALESCE(v_rule->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*$' THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (v_rule->>'expiry_after_calendar_days')::numeric>2147483647 THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 OR (r->>'expiry_after_calendar_days')::numeric>2147483647 THEN
    RAISE EXCEPTION 'calendar_days_after_period_end requires positive expiry_after_calendar_days.';
   END IF;
   IF r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb THEN RAISE EXCEPTION 'Fixed-day expiry must not also define expiry_date.'; END IF;
  ELSIF v_mode='manual_date' THEN
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN RAISE EXCEPTION 'manual_date expiry must receive its date in the authorized batch, not in the policy rule.'; END IF;
  ELSE
   IF (r ? 'expiry_after_calendar_days' AND r->'expiry_after_calendar_days'<>'null'::jsonb)
    OR (r ? 'expiry_date' AND r->'expiry_date'<>'null'::jsonb) THEN
    RAISE EXCEPTION 'none expiry mode does not use a duration or date.';
   END IF;
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_leave_expiry_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_expiry_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_leave_expiry
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_leave_expiry_policy();

CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_rule jsonb; v_policy_id uuid; v_mode text; v_days integer; v_expiry date;
 v_types jsonb; v_statuses jsonb; v_min_service integer; v_batch uuid; v_count integer; v_employee record; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and balance period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL OR NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
  OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must match an approved HR policy.';
 END IF;
 v_mode:=v_rule->>'expiry_mode';
 IF v_mode IS NULL OR v_mode NOT IN('none','calendar_days_after_period_end','manual_date')
  OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' THEN
  RAISE EXCEPTION 'The approved entitlement rule must explicitly configure expiry mode and total_balance scope.';
 END IF;
 IF v_mode='none' THEN RAISE EXCEPTION 'The approved entitlement rule does not enable leave expiry.'; END IF;
 IF v_mode='calendar_days_after_period_end' THEN
  IF COALESCE(v_rule->>'expiry_after_calendar_days','') !~ '^[1-9][0-9]*$' THEN RAISE EXCEPTION 'The approved rule requires positive expiry_after_calendar_days.'; END IF;
  v_days:=(v_rule->>'expiry_after_calendar_days')::integer;
  v_expiry:=p_period_end+v_days;
  IF p_expiry_date IS NOT NULL AND p_expiry_date<>v_expiry THEN RAISE EXCEPTION 'The supplied expiry date does not match the approved fixed-day rule.'; END IF;
 ELSE
  IF p_expiry_date IS NULL OR p_expiry_date<p_period_end THEN RAISE EXCEPTION 'The manual-date expiry rule requires an explicit expiry date on or after period end.'; END IF;
  v_expiry:=p_expiry_date;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=v_expiry)) THEN
  RAISE EXCEPTION 'The approved policy version must cover the balance period and expiry date.';
 END IF;
 v_types:=v_rule->'eligible_employment_types'; v_statuses:=v_rule->'eligible_employment_statuses';
 IF jsonb_typeof(v_types) IS DISTINCT FROM 'array' OR jsonb_array_length(v_types)=0
  OR jsonb_typeof(v_statuses) IS DISTINCT FROM 'array' OR jsonb_array_length(v_statuses)=0 THEN
  RAISE EXCEPTION 'The approved entitlement rule must define nonempty employment eligibility lists.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(btrim(p_leave_type)||':'||btrim(p_measurement_unit)||':'||v_expiry::text,0));
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.policy_setting_id=v_policy_id AND b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end AND b.expiry_date=v_expiry AND (d.id IS NULL OR d.decision='approved')
 ) THEN RAISE EXCEPTION 'A pending or approved expiry batch already exists for this balance period.'; END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,period_start,period_end,expiry_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_expiry,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_types))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_statuses))
   AND e.appointment_date<=p_period_start
   AND (e.separation_date IS NULL OR e.separation_date>=v_expiry)
   AND e.appointment_date+COALESCE(v_min_service,0)<=p_period_end
  ORDER BY e.id FOR UPDATE
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_employee.id::text||':'||btrim(p_leave_type)||':'||btrim(p_measurement_unit),0));
  v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),v_expiry);
  IF v_balance<0 AND NOT COALESCE((v_rule->>'allow_negative_balance')::boolean,false) THEN
   RAISE EXCEPTION 'A negative balance cannot be processed under a rule that disallows negative balances.';
  END IF;
  IF v_balance>0 THEN
   INSERT INTO public.hr_leave_expiry_batch_items(batch_id,employee_id,opening_balance,expiry_units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot)
   VALUES(v_batch,v_employee.id,v_balance,v_balance,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_expiry_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have a positive balance to expire.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave balance expiry batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'expiry_date',v_expiry,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $hr$;
ALTER FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_expiry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_batch public.hr_leave_expiry_batches%ROWTYPE; v_item record; v_balance numeric; v_policy jsonb; v_rule jsonb; v_employee public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_expiry_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The expiry batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=v_batch.policy_setting_id AND s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.expiry_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'The policy version used by this expiry batch no longer covers the expiry date.'; END IF;
 SELECT r INTO v_rule FROM jsonb_array_elements(v_policy->'leave_entitlement_rules') r
 WHERE r->>'leave_type'=v_batch.leave_type AND r->>'measurement_unit'=v_batch.measurement_unit LIMIT 1;
 IF v_rule IS NULL OR v_rule->>'expiry_scope' IS DISTINCT FROM 'total_balance' OR COALESCE(v_rule->>'expiry_mode','') NOT IN('calendar_days_after_period_end','manual_date') THEN
  RAISE EXCEPTION 'The approved expiry rule is no longer valid for this batch.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_batch.leave_type||':'||v_batch.measurement_unit||':'||v_batch.expiry_date::text,0));
 FOR v_item IN SELECT * FROM public.hr_leave_expiry_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=v_item.employee_id FOR UPDATE;
  IF NOT FOUND OR v_employee.archived_at IS NOT NULL
   OR v_employee.employment_type IS DISTINCT FROM v_item.employment_type_snapshot
   OR v_employee.employment_status IS DISTINCT FROM v_item.employment_status_snapshot
   OR v_employee.appointment_date IS DISTINCT FROM v_item.appointment_date_snapshot
   OR v_employee.separation_date IS DISTINCT FROM v_item.separation_date_snapshot
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_types') AS x(value) WHERE x.value=v_employee.employment_type)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(v_rule->'eligible_employment_statuses') AS x(value) WHERE x.value=v_employee.employment_status) THEN
   RAISE EXCEPTION 'An employee employment record changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.expiry_date);
  IF v_balance<>v_item.opening_balance THEN
   RAISE EXCEPTION 'An employee leave balance changed after expiry batch creation. Reject this stale batch and create a fresh batch.';
  END IF;
  INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,expiry_item_id,description,created_by)
  VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,-v_item.expiry_units,'leave_expiry',v_batch.expiry_date,v_batch.policy_setting_id,v_item.id,'Approved leave expiry batch '||v_batch.id,NEW.decided_by);
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.post_hr_leave_expiry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_expiry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_expiry_post AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_expiry_decision();

CREATE TRIGGER hr_leave_expiry_batches_audit AFTER INSERT ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_items_audit AFTER INSERT ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_decisions_audit AFTER INSERT ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_expiry_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_expiry_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_expiry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_expiry_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_expiry_date date DEFAULT NULL,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $hr$
 SELECT private.create_hr_leave_expiry_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_expiry_date,p_notes)
$hr$;
CREATE OR REPLACE FUNCTION public.hr_leave_expiry_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_expiry') THEN RAISE EXCEPTION 'You do not have permission to decide leave expiry batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid leave expiry decision.'; END IF;
 INSERT INTO public.hr_leave_expiry_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $hr$;
ALTER FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_expiry_batch(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_batch_create(text,text,date,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_expiry_decision_create(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
  OR public.has_permission('hr','manage_leave_expiry') OR public.has_permission('hr','approve_leave_expiry')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
