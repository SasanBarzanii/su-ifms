-- Rejected requests remain immutable but must not block corrected ordinary workflows.
ALTER TABLE public.hr_leave_accrual_batches
 ADD COLUMN replaces_batch_id uuid REFERENCES public.hr_leave_accrual_batches(id) ON DELETE RESTRICT;
DO $migration$
DECLARE v_name text;
BEGIN
 SELECT conname INTO STRICT v_name FROM pg_catalog.pg_constraint
 WHERE conrelid='public.hr_leave_accrual_batches'::regclass AND contype='u'
 AND pg_get_constraintdef(oid)='UNIQUE (policy_setting_id, leave_type, measurement_unit, period_start, period_end)';
 EXECUTE format('ALTER TABLE public.hr_leave_accrual_batches DROP CONSTRAINT %I',v_name);
END $migration$;
CREATE INDEX hr_leave_accrual_retry_period_idx ON public.hr_leave_accrual_batches(leave_type,measurement_unit,period_start,period_end);


-- A private write fence serializes attempts for the canonical business period,
-- including transactions with an older REPEATABLE READ snapshot. The immutable
-- batch and decision rows remain separate and retain their complete history.
CREATE TABLE private.hr_leave_accrual_period_fences(
 leave_type text NOT NULL,
 measurement_unit text NOT NULL,
 period_start date NOT NULL,
 period_end date NOT NULL,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(leave_type,measurement_unit,period_start,period_end),
 CHECK(period_end>=period_start)
);
ALTER TABLE private.hr_leave_accrual_period_fences OWNER TO postgres;
ALTER TABLE private.hr_leave_accrual_period_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.hr_leave_accrual_period_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.hr_leave_accrual_period_fences FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.bump_hr_leave_accrual_period_fence(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date
) RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 INSERT INTO private.hr_leave_accrual_period_fences(leave_type,measurement_unit,period_start,period_end)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end)
 ON CONFLICT(leave_type,measurement_unit,period_start,period_end)
 DO UPDATE SET touched_at=clock_timestamp()
$$;
ALTER FUNCTION private.bump_hr_leave_accrual_period_fence(text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.bump_hr_leave_accrual_period_fence(text,text,date,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.create_hr_leave_accrual_batch(
 p_leave_type text,p_measurement_unit text,p_period_start date,p_period_end date,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_rule jsonb; v_policy_id uuid; v_amount numeric; v_frequency text; v_method text;
 v_types jsonb; v_statuses jsonb; v_prorate boolean; v_min_service integer; v_max_balance numeric;
 v_period_days integer; v_predecessor uuid; v_batch uuid; v_count integer; v_employee record; v_eligible_days integer; v_units numeric; v_balance numeric;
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
  OR v_frequency IS NULL OR v_frequency NOT IN('monthly','quarterly','custom')
  OR COALESCE(v_rule->>'accrual_amount_per_period','') !~ '^[0-9]+([.][0-9]{1,2})?$'
  OR (v_rule->>'accrual_amount_per_period')::numeric<=0
  OR jsonb_typeof(v_rule->'eligible_employment_types') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_rule->'eligible_employment_statuses') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_rule->'prorate_partial_periods') IS DISTINCT FROM 'boolean'
  OR v_rule->>'eligibility_basis' IS DISTINCT FROM 'batch_date'
  OR ((v_rule->>'prorate_partial_periods')::boolean AND v_rule->>'proration_basis' IS DISTINCT FROM 'calendar_days')
  OR (NOT (v_rule->>'prorate_partial_periods')::boolean AND v_rule->>'proration_basis' IS DISTINCT FROM 'not_applicable') THEN
  RAISE EXCEPTION 'The approved rule must define fixed_per_period accrual, frequency, positive amount, eligible employment types/statuses and partial-period treatment.';
 END IF;
 IF jsonb_array_length(v_rule->'eligible_employment_types')=0 OR jsonb_array_length(v_rule->'eligible_employment_statuses')=0 THEN
  RAISE EXCEPTION 'Accrual eligibility lists cannot be empty.';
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
 OR v_frequency='quarterly' AND (p_period_start<>date_trunc('quarter',p_period_start)::date OR p_period_end<>(date_trunc('quarter',p_period_start)+interval '3 months - 1 day')::date) THEN
  RAISE EXCEPTION 'The supplied dates do not match the frequency configured in the approved rule.';
 END IF;
 v_period_days:=p_period_end-p_period_start+1;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('hr-accrual:'||jsonb_build_array(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end)::text,0));
 PERFORM private.bump_hr_leave_accrual_period_fence(p_leave_type,p_measurement_unit,p_period_start,p_period_end);
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_accrual_batches b
  LEFT JOIN public.hr_leave_accrual_decisions d ON d.batch_id=b.id
  WHERE b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
   AND b.period_start=p_period_start AND b.period_end=p_period_end
   AND d.decision IS DISTINCT FROM 'rejected'
 ) THEN RAISE EXCEPTION 'A pending or approved accrual batch already exists for this leave period.'; END IF;
 SELECT b.id INTO v_predecessor
 FROM public.hr_leave_accrual_batches b
 JOIN public.hr_leave_accrual_decisions d ON d.batch_id=b.id AND d.decision='rejected'
 WHERE b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit)
  AND b.period_start=p_period_start AND b.period_end=p_period_end
 ORDER BY b.created_at DESC,b.id DESC LIMIT 1;
 INSERT INTO public.hr_leave_accrual_batches(leave_type,measurement_unit,period_start,period_end,policy_setting_id,notes,created_by,replaces_batch_id)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_period_start,p_period_end,v_policy_id,NULLIF(btrim(p_notes),''),auth.uid(),v_predecessor)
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

CREATE OR REPLACE FUNCTION private.post_hr_leave_accrual_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.hr_leave_accrual_batches%ROWTYPE; v_item record; v_rule jsonb; v_balance numeric; v_max numeric; v_units numeric;
BEGIN
 SELECT * INTO v_batch FROM public.hr_leave_accrual_batches WHERE id=NEW.batch_id FOR UPDATE;
 IF v_batch.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The accrual batch creator cannot approve the same batch.' USING ERRCODE='42501'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('hr-accrual:'||jsonb_build_array(v_batch.leave_type,v_batch.measurement_unit,v_batch.period_start,v_batch.period_end)::text,0));
 PERFORM private.bump_hr_leave_accrual_period_fence(v_batch.leave_type,v_batch.measurement_unit,v_batch.period_start,v_batch.period_end);
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 IF EXISTS(
  SELECT 1 FROM public.hr_leave_accrual_batches b
  JOIN public.hr_leave_accrual_decisions d ON d.batch_id=b.id AND d.decision='approved'
  WHERE b.id<>v_batch.id AND b.leave_type=v_batch.leave_type AND b.measurement_unit=v_batch.measurement_unit
   AND b.period_start=v_batch.period_start AND b.period_end=v_batch.period_end
 ) THEN RAISE EXCEPTION 'Another accrual batch has already been approved for this period.'; END IF;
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

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_group_member()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_group public.attendance_schedule_groups%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance group membership and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.group_id::text||':'||NEW.employee_id::text,0));
 SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
 IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_members m
  WHERE m.group_id=NEW.group_id AND m.employee_id=NEW.employee_id
   AND m.effective_from<=COALESCE(NEW.effective_to,'infinity'::date)
   AND COALESCE(m.effective_to,'infinity'::date)>=NEW.effective_from
   AND NOT EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions d WHERE d.membership_id=m.id AND d.decision='rejected')) THEN
  RAISE EXCEPTION 'This employee already has an overlapping membership period in the selected group.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Group membership dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_group_member_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_member public.attendance_schedule_group_members%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide group membership.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_member FROM public.attendance_schedule_group_members WHERE id=NEW.membership_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Group membership not found.'; END IF;
 IF v_member.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The membership creator cannot approve or reject their own request.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_member.group_id::text||':'||v_member.employee_id::text,0));
 IF NEW.decision='approved' AND EXISTS(
  SELECT 1 FROM public.attendance_schedule_group_members m
  JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=m.id AND d.decision='approved'
  WHERE m.id<>v_member.id AND m.group_id=v_member.group_id AND m.employee_id=v_member.employee_id
   AND m.effective_from<=COALESCE(v_member.effective_to,'infinity'::date)
   AND COALESCE(m.effective_to,'infinity'::date)>=v_member.effective_from
 ) THEN RAISE EXCEPTION 'This employee already has an overlapping approved group membership.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions WHERE membership_id=NEW.membership_id) THEN
  RAISE EXCEPTION 'This group membership has already been decided.';
 END IF;
 RETURN NEW;
END $$;
