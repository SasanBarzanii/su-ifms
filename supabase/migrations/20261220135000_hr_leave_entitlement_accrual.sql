-- Configurable HR leave accrual batches. Nothing is accrued automatically until an authorized user runs and an independent approver approves a configured period.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','manage_leave_accruals','Create leave entitlement accrual batches'),
 ('hr','approve_leave_accruals','Approve or reject leave entitlement accrual batches')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_leave_accrual_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(policy_setting_id,leave_type,measurement_unit,period_start,period_end)
);
CREATE TABLE public.hr_leave_accrual_batch_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.hr_leave_accrual_batches(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 units numeric(12,2) NOT NULL CHECK(units>0),
 employment_type_snapshot text NOT NULL,
 employment_status_snapshot text NOT NULL,
 appointment_date_snapshot date NOT NULL,
 separation_date_snapshot date,
 eligible_days integer NOT NULL CHECK(eligible_days>0),
 period_days integer NOT NULL CHECK(period_days>0 AND eligible_days<=period_days),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,employee_id)
);
CREATE TABLE public.hr_leave_accrual_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.hr_leave_accrual_batches(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_leave_balance_entries ADD COLUMN accrual_item_id uuid UNIQUE REFERENCES public.hr_leave_accrual_batch_items(id) ON DELETE RESTRICT;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_entry_type_check;
ALTER TABLE public.hr_leave_balance_entries DROP CONSTRAINT hr_leave_balance_entries_check;
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_entry_type_check
 CHECK(entry_type IN('manual_credit','manual_debit','leave_usage','entitlement_accrual'));
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_entries_origin_check
 CHECK(
  (entry_type='leave_usage' AND leave_request_id IS NOT NULL AND units_delta<0 AND adjustment_id IS NULL AND accrual_item_id IS NULL)
  OR (entry_type IN('manual_credit','manual_debit') AND leave_request_id IS NULL AND adjustment_id IS NOT NULL AND accrual_item_id IS NULL)
  OR (entry_type='entitlement_accrual' AND leave_request_id IS NULL AND adjustment_id IS NULL AND accrual_item_id IS NOT NULL AND units_delta>0)
 );

ALTER TABLE public.hr_leave_accrual_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_accrual_batches FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_accrual_batch_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_accrual_batch_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_accrual_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_accrual_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_accrual_batches,public.hr_leave_accrual_batch_items,public.hr_leave_accrual_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.hr_leave_accrual_batches,public.hr_leave_accrual_batch_items,public.hr_leave_accrual_decisions TO authenticated;
CREATE POLICY hr_leave_accrual_batches_select ON public.hr_leave_accrual_batches FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')));
CREATE POLICY hr_leave_accrual_items_select ON public.hr_leave_accrual_batch_items FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')));
CREATE POLICY hr_leave_accrual_decisions_select ON public.hr_leave_accrual_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND (public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')));

CREATE OR REPLACE FUNCTION private.hr_leave_accrual_rule(p_on_date date,p_leave_type text,p_unit text)
RETURNS TABLE(policy_id uuid,rule jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT s.id,r
 FROM public.institutional_policy_settings s
 CROSS JOIN LATERAL jsonb_array_elements(
  CASE WHEN s.value_type='json' AND s.value_text IS NOT NULL
       THEN CASE WHEN jsonb_typeof((s.value_text::jsonb)->'leave_entitlement_rules')='array'
                 THEN (s.value_text::jsonb)->'leave_entitlement_rules' ELSE '[]'::jsonb END
       ELSE '[]'::jsonb END
 ) r
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded')
  AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  AND r->>'leave_type'=p_leave_type AND r->>'measurement_unit'=p_unit
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;
ALTER FUNCTION private.hr_leave_accrual_rule(date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.hr_leave_accrual_rule(date,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.create_hr_leave_accrual_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_rule jsonb; v_policy_id uuid; v_amount numeric; v_frequency text; v_method text;
 v_types jsonb; v_statuses jsonb; v_prorate boolean; v_min_service integer; v_max_balance numeric;
 v_period_days integer; v_batch uuid; v_count integer; v_employee record; v_eligible_days integer; v_units numeric; v_balance numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_accruals') THEN
  RAISE EXCEPTION 'You do not have permission to create leave accrual batches.' USING ERRCODE='42501';
 END IF;
 IF p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start
  OR p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN
  RAISE EXCEPTION 'Enter a valid leave type, unit and accrual period.';
 END IF;
 SELECT x.policy_id,x.rule INTO v_policy_id,v_rule
 FROM private.hr_leave_accrual_rule(p_period_start,btrim(p_leave_type),btrim(p_measurement_unit)) x;
 IF v_policy_id IS NULL THEN RAISE EXCEPTION 'No approved entitlement rule covers the start of this period.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_policy_id AND s.effective_from<=p_period_start AND (s.effective_to IS NULL OR s.effective_to>=p_period_end)) THEN
  RAISE EXCEPTION 'The same approved policy version must cover the entire accrual period.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',btrim(p_leave_type),p_period_start)
 OR NOT private.hr_option_allowed('leave_measurement_units',btrim(p_measurement_unit),p_period_start) THEN
  RAISE EXCEPTION 'Leave type and unit must be configured for this period.';
 END IF;
 v_method:=v_rule->>'accrual_method';
 v_frequency:=v_rule->>'accrual_frequency';
 IF v_method IS DISTINCT FROM 'fixed_per_period'
  OR v_frequency IS NULL OR v_frequency NOT IN('monthly','quarterly','annually','custom')
  OR COALESCE(v_rule->>'accrual_amount_per_period','') !~ '^[0-9]+([.][0-9]{1,2})?$'
  OR (v_rule->>'accrual_amount_per_period')::numeric<=0
  OR jsonb_typeof(v_rule->'eligible_employment_types') IS DISTINCT FROM 'array'
  OR CASE WHEN jsonb_typeof(v_rule->'eligible_employment_types')='array' THEN jsonb_array_length(v_rule->'eligible_employment_types')=0 ELSE true END
  OR jsonb_typeof(v_rule->'eligible_employment_statuses') IS DISTINCT FROM 'array'
  OR CASE WHEN jsonb_typeof(v_rule->'eligible_employment_statuses')='array' THEN jsonb_array_length(v_rule->'eligible_employment_statuses')=0 ELSE true END
  OR jsonb_typeof(v_rule->'prorate_partial_periods') IS DISTINCT FROM 'boolean'
  OR v_rule->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
  OR ((v_rule->>'prorate_partial_periods')::boolean AND v_rule->>'proration_basis' IS DISTINCT FROM 'calendar_days')
  OR (NOT (v_rule->>'prorate_partial_periods')::boolean AND v_rule->>'proration_basis' IS DISTINCT FROM 'not_applicable') THEN
  RAISE EXCEPTION 'The approved rule must define fixed_per_period accrual, frequency, positive amount, eligible employment types/statuses and partial-period treatment.';
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_rule->'eligible_employment_types') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_rule->'eligible_employment_statuses') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0) THEN
  RAISE EXCEPTION 'Eligibility lists must contain nonblank employment type and status values.';
 END IF;
 IF v_rule ? 'minimum_service_calendar_days' AND v_rule->'minimum_service_calendar_days'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'Minimum service days must be a nonnegative whole number.'; END IF;
  v_min_service:=(v_rule->>'minimum_service_calendar_days')::integer;
 ELSE v_min_service:=0; END IF;
 IF v_rule ? 'maximum_balance' AND v_rule->'maximum_balance'<>'null'::jsonb THEN
  IF COALESCE(v_rule->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?$' THEN RAISE EXCEPTION 'Maximum balance must be a nonnegative amount.'; END IF;
  v_max_balance:=(v_rule->>'maximum_balance')::numeric;
 ELSE v_max_balance:=NULL; END IF;
 IF v_frequency='monthly' AND (p_period_start<>date_trunc('month',p_period_start)::date OR p_period_end<>(date_trunc('month',p_period_start)+interval '1 month - 1 day')::date)
 OR v_frequency='quarterly' AND (p_period_start<>date_trunc('quarter',p_period_start)::date OR p_period_end<>(date_trunc('quarter',p_period_start)+interval '3 months - 1 day')::date)
 OR v_frequency='annually' AND (p_period_start<>make_date(extract(year from p_period_start)::integer,1,1) OR p_period_end<>make_date(extract(year from p_period_start)::integer,12,31)) THEN
  RAISE EXCEPTION 'The supplied dates do not match the frequency configured in the approved rule.';
 END IF;
 v_period_days:=p_period_end-p_period_start+1;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':'||p_period_start::text||':'||p_period_end::text,0));
 INSERT INTO public.hr_leave_accrual_batches(leave_type,measurement_unit,period_start,period_end,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid())
 RETURNING id INTO v_batch;
 FOR v_employee IN
  SELECT e.* FROM public.hr_employees e
  WHERE e.archived_at IS NULL
   AND e.employment_type IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_types'))
   AND e.employment_status IN(SELECT jsonb_array_elements_text(v_rule->'eligible_employment_statuses'))
   AND e.appointment_date<=p_period_end
   AND (e.separation_date IS NULL OR e.separation_date>=p_period_start)
   AND e.appointment_date+v_min_service<=p_period_start
  ORDER BY e.id
 LOOP
  IF (v_rule->>'prorate_partial_periods')::boolean THEN
   v_eligible_days:=LEAST(p_period_end,COALESCE(v_employee.separation_date,p_period_end))-GREATEST(p_period_start,v_employee.appointment_date)+1;
  ELSE
   IF v_employee.appointment_date>p_period_start OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_period_end) THEN CONTINUE; END IF;
   v_eligible_days:=v_period_days;
  END IF;
  IF v_eligible_days<=0 THEN CONTINUE; END IF;
  v_units:=round((v_rule->>'accrual_amount_per_period')::numeric*v_eligible_days/v_period_days,2);
  IF v_units<=0 THEN CONTINUE; END IF;
  IF v_max_balance IS NOT NULL THEN
   v_balance:=private.hr_leave_balance_total(v_employee.id,btrim(p_leave_type),btrim(p_measurement_unit),p_period_end);
   v_units:=LEAST(v_units,GREATEST(0,v_max_balance-v_balance));
  END IF;
  IF v_units>0 THEN
   INSERT INTO public.hr_leave_accrual_batch_items(batch_id,employee_id,units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,separation_date_snapshot,eligible_days,period_days)
   VALUES(v_batch,v_employee.id,v_units,v_employee.employment_type,v_employee.employment_status,v_employee.appointment_date,v_employee.separation_date,v_eligible_days,v_period_days);
  END IF;
 END LOOP;
 SELECT count(*) INTO v_count FROM public.hr_leave_accrual_batch_items WHERE batch_id=v_batch;
 IF v_count=0 THEN RAISE EXCEPTION 'No eligible employees have an accrual amount for this period.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_accrual_batch','hr','hr_leave_accrual_batches',v_batch,'Created a leave entitlement accrual batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'period_start',p_period_start,'period_end',p_period_end,'employee_count',v_count,'policy_setting_id',v_policy_id));
 RETURN v_batch;
END $$;
ALTER FUNCTION private.create_hr_leave_accrual_batch(text,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.create_hr_leave_accrual_batch(text,text,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_accrual_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.hr_leave_accrual_batches%ROWTYPE; v_item record; v_rule jsonb; v_balance numeric; v_max numeric; v_units numeric;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_accrual_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The accrual batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT x.rule INTO v_rule FROM private.hr_leave_accrual_rule(v_batch.period_start,v_batch.leave_type,v_batch.measurement_unit) x WHERE x.policy_id=v_batch.policy_setting_id;
 IF v_rule IS NULL OR NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=v_batch.policy_setting_id AND s.effective_from<=v_batch.period_start AND (s.effective_to IS NULL OR s.effective_to>=v_batch.period_end)) THEN
  RAISE EXCEPTION 'The policy version used for this accrual batch is no longer valid for the full period.';
 END IF;
 IF v_rule ? 'maximum_balance' AND v_rule->'maximum_balance'<>'null'::jsonb THEN v_max:=(v_rule->>'maximum_balance')::numeric; ELSE v_max:=NULL; END IF;
 FOR v_item IN SELECT * FROM public.hr_leave_accrual_batch_items WHERE batch_id=NEW.batch_id ORDER BY employee_id
 LOOP
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_item.employee_id::text||':'||v_batch.leave_type||':'||v_batch.measurement_unit,0));
  v_units:=v_item.units;
  IF v_max IS NOT NULL THEN
   v_balance:=private.hr_leave_balance_total(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_batch.period_end);
   v_units:=LEAST(v_units,GREATEST(0,v_max-v_balance));
  END IF;
  IF v_units>0 THEN
   INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,accrual_item_id,description,created_by)
   VALUES(v_item.employee_id,v_batch.leave_type,v_batch.measurement_unit,v_units,'entitlement_accrual',v_batch.period_end,v_batch.policy_setting_id,v_item.id,'Approved leave entitlement accrual batch '||v_batch.id,NEW.decided_by);
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_accrual_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_accrual_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_accrual_post AFTER INSERT ON public.hr_leave_accrual_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_accrual_decision();

CREATE TRIGGER hr_leave_accrual_batches_audit AFTER INSERT ON public.hr_leave_accrual_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_accrual_items_audit AFTER INSERT ON public.hr_leave_accrual_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_accrual_decisions_audit AFTER INSERT ON public.hr_leave_accrual_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_accrual_batches_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_accrual_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_accrual_items_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_accrual_batch_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_accrual_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_accrual_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE OR REPLACE FUNCTION public.hr_leave_accrual_batch_create(p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.create_hr_leave_accrual_batch(p_leave_type,p_measurement_unit,p_period_start,p_period_end,p_notes)
$$;
CREATE OR REPLACE FUNCTION public.hr_leave_accrual_decision_create(p_batch_id uuid,p_decision text,p_decision_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','approve_leave_accruals') THEN RAISE EXCEPTION 'You do not have permission to decide accrual batches.' USING ERRCODE='42501'; END IF;
 IF p_batch_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR (p_decision_note IS NOT NULL AND length(p_decision_note)>2000) THEN RAISE EXCEPTION 'Enter a valid accrual decision.'; END IF;
 INSERT INTO public.hr_leave_accrual_decisions(batch_id,decision,decision_note,decided_by)
 VALUES(p_batch_id,p_decision,NULLIF(btrim(p_decision_note),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
ALTER FUNCTION public.hr_leave_accrual_decision_create(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_leave_accrual_batch_create(text,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.hr_leave_accrual_decision_create(uuid,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.create_hr_leave_accrual_batch(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_accrual_batch_create(text,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.hr_leave_accrual_decision_create(uuid,text,text) TO authenticated;


CREATE OR REPLACE FUNCTION private.validate_hr_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','job_titles','contract_types','contract_statuses','organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units','leave_entitlement_rules'] LOOP
  IF k IN ('organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units','leave_entitlement_rules') AND NOT(v ? k) THEN CONTINUE; END IF;
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
   IF k='leave_entitlement_rules' AND (
      NULLIF(btrim(item->>'leave_type'),'') IS NULL
      OR NULLIF(btrim(item->>'measurement_unit'),'') IS NULL
      OR jsonb_typeof(item->'allow_manual_adjustments') IS DISTINCT FROM 'boolean'
      OR jsonb_typeof(item->'allow_leave_deduction') IS DISTINCT FROM 'boolean'
      OR jsonb_typeof(item->'allow_negative_balance') IS DISTINCT FROM 'boolean'
   ) THEN RAISE EXCEPTION 'Each leave entitlement rule must specify leave_type, measurement_unit and explicit balance capability flags.'; END IF;
   IF k='leave_entitlement_rules' AND (
      NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v->'leave_types')='array' THEN v->'leave_types' ELSE '[]'::jsonb END) x WHERE x->>'value'=item->>'leave_type')
      OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v->'leave_measurement_units')='array' THEN v->'leave_measurement_units' ELSE '[]'::jsonb END) x WHERE x->>'value'=item->>'measurement_unit')
   ) THEN RAISE EXCEPTION 'Leave entitlement rules must reference configured leave types and measurement units.'; END IF;
   IF k='leave_entitlement_rules' AND (
     NULLIF(item->>'accrual_method','') IS NOT NULL
     OR NULLIF(item->>'accrual_frequency','') IS NOT NULL
     OR NULLIF(item->>'accrual_amount_per_period','') IS NOT NULL
     OR jsonb_typeof(item->'prorate_partial_periods')='boolean'
     OR item->>'eligibility_basis' IS NOT NULL
     OR CASE WHEN jsonb_typeof(item->'eligible_employment_types')='array' THEN jsonb_array_length(item->'eligible_employment_types')>0 ELSE false END
     OR CASE WHEN jsonb_typeof(item->'eligible_employment_statuses')='array' THEN jsonb_array_length(item->'eligible_employment_statuses')>0 ELSE false END
    ) THEN
    IF item->>'accrual_method' IS DISTINCT FROM 'fixed_per_period'
     OR item->>'accrual_frequency' IS NULL OR item->>'accrual_frequency' NOT IN('monthly','quarterly','annually','custom')
     OR COALESCE(item->>'accrual_amount_per_period','') !~ '^[0-9]+([.][0-9]{1,2})?$'
     OR (item->>'accrual_amount_per_period')::numeric<=0
     OR jsonb_typeof(item->'eligible_employment_types') IS DISTINCT FROM 'array'
     OR jsonb_typeof(item->'eligible_employment_statuses') IS DISTINCT FROM 'array'
     OR jsonb_typeof(item->'prorate_partial_periods') IS DISTINCT FROM 'boolean'
     OR item->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
     OR (COALESCE((item->>'prorate_partial_periods')::boolean,false) AND item->>'proration_basis' IS DISTINCT FROM 'calendar_days')
     OR (NOT COALESCE((item->>'prorate_partial_periods')::boolean,false) AND item->>'proration_basis' IS DISTINCT FROM 'not_applicable') THEN
      RAISE EXCEPTION 'Accrual rules require fixed_per_period, a supported frequency, a positive amount, eligibility arrays, explicit explicit calendar-day/not-applicable proration basis and eligibility_basis=batch_date.';
    END IF;
    IF jsonb_array_length(item->'eligible_employment_types')=0 OR jsonb_array_length(item->'eligible_employment_statuses')=0 THEN
      RAISE EXCEPTION 'Accrual eligibility arrays cannot be empty.';
    END IF;
    IF EXISTS(SELECT 1 FROM jsonb_array_elements(item->'eligible_employment_types') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0)
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(item->'eligible_employment_statuses') x WHERE jsonb_typeof(x)<>'string' OR length(btrim(x#>>'{}'))=0) THEN
      RAISE EXCEPTION 'Accrual eligibility arrays must contain nonblank employment type and status values.';
    END IF;
    IF EXISTS(SELECT 1 FROM jsonb_array_elements_text(item->'eligible_employment_types') x
              WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_types') e WHERE e->>'value'=x))
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(item->'eligible_employment_statuses') x
              WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v->'employment_statuses') e WHERE e->>'value'=x)) THEN
      RAISE EXCEPTION 'Accrual eligibility values must match configured employment types and statuses.';
    END IF;
    IF item ? 'minimum_service_calendar_days' AND item->'minimum_service_calendar_days'<>'null'::jsonb
     AND COALESCE(item->>'minimum_service_calendar_days','') !~ '^[0-9]+$' THEN
      RAISE EXCEPTION 'minimum_service_calendar_days must be a nonnegative whole number or null.';
    END IF;
    IF item ? 'maximum_balance' AND item->'maximum_balance'<>'null'::jsonb THEN
     IF COALESCE(item->>'maximum_balance','') !~ '^[0-9]+([.][0-9]{1,2})?
   END IF;
  END LOOP;
 END LOOP;
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(v->'leave_entitlement_rules')='array' THEN v->'leave_entitlement_rules' ELSE '[]'::jsonb END
  ) r
  GROUP BY r->>'leave_type',r->>'measurement_unit' HAVING count(*)>1
 ) THEN RAISE EXCEPTION 'Only one entitlement rule may be configured for each leave type and measurement unit in a policy version.'; END IF;
 RETURN NEW;
END $;
ALTER FUNCTION private.validate_hr_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_policy_setting() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
 THEN RAISE EXCEPTION 'maximum_balance must be a nonnegative amount or null.'; END IF;
     IF (item->>'maximum_balance')::numeric<0 THEN RAISE EXCEPTION 'maximum_balance must be a nonnegative amount or null.'; END IF;
    END IF;
   END IF;
  END LOOP;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_policy_setting() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
