-- Configurable Attendance calculation policies and an auditable, evidence-gated daily calculation engine.
-- No grace periods, thresholds, rounding, absence rules or financial values are seeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_calculation_policies','Create Attendance calculation policy drafts'),
 ('attendance','approve_calculation_policies','Approve or reject Attendance calculation policies'),
 ('attendance','calculate','Run evidence-based daily Attendance calculations'),
 ('attendance','review_calculations','Review and approve Attendance calculation results')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_calculation_policies(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 scope_type text NOT NULL CHECK(scope_type IN('employee','group','department','employee_rank','employee_category','university')),
 employee_id uuid REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 group_id uuid REFERENCES public.attendance_schedule_groups(id) ON DELETE RESTRICT,
 organisational_unit_id uuid REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 selector_value text CHECK(selector_value IS NULL OR length(btrim(selector_value)) BETWEEN 1 AND 200),
 rules jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(rules)='object'),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 policy_note text CHECK(policy_note IS NULL OR length(policy_note)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(
  (scope_type='employee' AND employee_id IS NOT NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
  OR (scope_type='group' AND employee_id IS NULL AND group_id IS NOT NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
  OR (scope_type='department' AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NOT NULL AND selector_value IS NULL)
  OR (scope_type IN('employee_rank','employee_category') AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NOT NULL)
  OR (scope_type='university' AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
 )
);
CREATE INDEX attendance_calculation_policies_scope_idx ON public.attendance_calculation_policies(scope_type,employee_id,group_id,organisational_unit_id,selector_value,effective_from,effective_to);

CREATE TABLE public.attendance_calculation_policy_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 policy_id uuid NOT NULL UNIQUE REFERENCES public.attendance_calculation_policies(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_calculation_runs(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 version integer NOT NULL CHECK(version>0),
 calculation_status text NOT NULL CHECK(calculation_status IN('calculated','exempt','needs_configuration','needs_review')),
 operating_mode text CHECK(operating_mode IN('manual','biometric')),
 schedule_assignment_id uuid REFERENCES public.attendance_schedule_assignments(id) ON DELETE RESTRICT,
 schedule_id uuid REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 calculation_policy_id uuid REFERENCES public.attendance_calculation_policies(id) ON DELETE RESTRICT,
 source_record_id uuid REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 source_event_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
 policy_snapshot jsonb,
 result jsonb NOT NULL CHECK(jsonb_typeof(result)='object'),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(employee_id,attendance_date,version)
);
CREATE INDEX attendance_calculation_runs_date_idx ON public.attendance_calculation_runs(attendance_date,employee_id,version DESC);

CREATE TABLE public.attendance_calculation_run_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 run_id uuid NOT NULL UNIQUE REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_calculation_policies','attendance_calculation_policy_decisions','attendance_calculation_runs','attendance_calculation_run_decisions'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON public.attendance_calculation_policies,public.attendance_calculation_policy_decisions,
 public.attendance_calculation_runs,public.attendance_calculation_run_decisions TO authenticated;

CREATE POLICY attendance_calculation_policies_select ON public.attendance_calculation_policies
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_policies_insert ON public.attendance_calculation_policies
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_calculation_policies') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_calculation_policy_decisions_select ON public.attendance_calculation_policy_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_policy_decisions_insert ON public.attendance_calculation_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_calculation_policies') AND decided_by=auth.uid());
CREATE POLICY attendance_calculation_runs_select ON public.attendance_calculation_runs
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_runs_insert ON public.attendance_calculation_runs
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','calculate') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_calculation_run_decisions_select ON public.attendance_calculation_run_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_run_decisions_insert ON public.attendance_calculation_run_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','review_calculations') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_unit public.hr_organisational_units%ROWTYPE; v_group public.attendance_schedule_groups%ROWTYPE;
 k text; v jsonb; allowed text[]:=ARRAY['late_arrival','early_departure','partial_absence','full_day_absence'];
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_calculation_policies')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance calculation policy management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF jsonb_typeof(NEW.rules) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Calculation rules must be a JSON object.'; END IF;
 FOR k IN SELECT jsonb_object_keys(NEW.rules) LOOP
  IF NOT k=ANY(allowed) THEN RAISE EXCEPTION 'Unsupported Attendance calculation rule: %.',k; END IF;
  v:=NEW.rules->k;
  IF jsonb_typeof(v) IS DISTINCT FROM 'object' OR jsonb_typeof(v->'enabled') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'Each configured rule requires an explicit enabled boolean.';
  END IF;
  IF (v-ARRAY['enabled','grace_minutes','minimum_minutes','minimum_missed_minutes','source'])<>'{}'::jsonb THEN
   RAISE EXCEPTION 'Calculation rule contains an unsupported field.';
  END IF;
  IF k IN('late_arrival','early_departure') AND (v->>'enabled')::boolean THEN
   IF jsonb_typeof(v->'grace_minutes') IS DISTINCT FROM 'number'
    OR jsonb_typeof(v->'minimum_minutes') IS DISTINCT FROM 'number' THEN
    RAISE EXCEPTION 'Enabled arrival and departure rules require explicitly configured grace and minimum minutes.';
   END IF;
  END IF;
  IF k='partial_absence' AND (v->>'enabled')::boolean
   AND jsonb_typeof(v->'minimum_missed_minutes') IS DISTINCT FROM 'number' THEN
   RAISE EXCEPTION 'Enabled partial absence requires an explicit missed-minutes threshold.';
  END IF;
  IF k='full_day_absence' AND (v->>'enabled')::boolean
   AND v->>'source' IS DISTINCT FROM 'approved_status' THEN
   RAISE EXCEPTION 'Full-day absence can only be classified from an explicitly approved absence status.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_each(v) x WHERE x.key IN('grace_minutes','minimum_minutes','minimum_missed_minutes')
   AND (jsonb_typeof(x.value)<>'number' OR (x.value::text)::numeric<0 OR trunc((x.value::text)::numeric)<>(x.value::text)::numeric)) THEN
   RAISE EXCEPTION 'Calculation minute values must be nonnegative whole numbers.';
  END IF;
 END LOOP;
 IF NEW.scope_type='employee' THEN
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL;
  IF NOT FOUND OR NEW.effective_from<v_employee.appointment_date OR
   (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
   RAISE EXCEPTION 'Employee policy dates must fall within the employment period.';
  END IF;
 ELSIF NEW.scope_type='department' THEN
  SELECT * INTO v_unit FROM public.hr_organisational_units WHERE id=NEW.organisational_unit_id AND is_active;
  IF NOT FOUND OR NEW.effective_from<v_unit.effective_from OR
   (v_unit.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_unit.effective_to)) THEN
   RAISE EXCEPTION 'Department must be active throughout the policy period.';
  END IF;
 ELSIF NEW.scope_type='group' THEN
  SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  NEW.scope_type||':'||COALESCE(NEW.employee_id::text,NEW.group_id::text,NEW.organisational_unit_id::text,NEW.selector_value,'university'),0));
 IF EXISTS(
  SELECT 1 FROM public.attendance_calculation_policies p
  WHERE p.scope_type=NEW.scope_type AND p.employee_id IS NOT DISTINCT FROM NEW.employee_id
   AND p.group_id IS NOT DISTINCT FROM NEW.group_id AND p.organisational_unit_id IS NOT DISTINCT FROM NEW.organisational_unit_id
   AND p.selector_value IS NOT DISTINCT FROM NEW.selector_value
   AND daterange(p.effective_from,COALESCE(p.effective_to,'infinity'::date),'[]')
    && daterange(NEW.effective_from,COALESCE(NEW.effective_to,'infinity'::date),'[]')
   AND NOT EXISTS(SELECT 1 FROM public.attendance_calculation_policy_decisions d WHERE d.policy_id=p.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'An overlapping calculation policy already exists for this scope and selector.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calculation_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_policy_validate BEFORE INSERT ON public.attendance_calculation_policies
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calculation_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy public.attendance_calculation_policies%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calculation_policies') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance calculation policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_policy FROM public.attendance_calculation_policies WHERE id=NEW.policy_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance calculation policy not found.'; END IF;
 IF v_policy.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A calculation policy creator cannot approve or reject their own policy.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_calculation_policy_decisions WHERE policy_id=NEW.policy_id) THEN
  RAISE EXCEPTION 'This calculation policy has already been decided.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calculation_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_policy_decision_validate BEFORE INSERT ON public.attendance_calculation_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calculation_policy_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_calculation_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance calculation history is append-only; create a new version or correction.'; END $$;
ALTER FUNCTION private.prevent_attendance_calculation_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_calculation_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_policies_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_policies
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_mutation();
CREATE TRIGGER attendance_calculation_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_mutation();
CREATE TRIGGER attendance_calculation_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_runs
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_mutation();
CREATE TRIGGER attendance_calculation_run_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_run_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_mutation();
CREATE TRIGGER attendance_calculation_policies_audit AFTER INSERT ON public.attendance_calculation_policies
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_calculation_policy_decisions_audit AFTER INSERT ON public.attendance_calculation_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_calculation_runs_audit AFTER INSERT ON public.attendance_calculation_runs
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_calculation_run_decisions_audit AFTER INSERT ON public.attendance_calculation_run_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION public.attendance_resolved_calculation_policy(p_employee_id uuid,p_effective_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb; v_count integer; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id AND archived_at IS NULL;
 IF NOT FOUND OR p_effective_date IS NULL OR v_employee.appointment_date>p_effective_date
  OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_effective_date) THEN
  RETURN jsonb_build_object('status','not_applicable','reason','Employee is not employed on the requested date.');
 END IF;
 WITH latest_employee_assignment AS (
  SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id,a.assignment_type,a.position_title
  FROM public.hr_employee_assignments a WHERE a.employee_id=p_employee_id AND a.effective_from<=p_effective_date
  ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
 ), employee_group AS (
  SELECT DISTINCT gm.group_id FROM public.attendance_schedule_group_members gm
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  JOIN public.attendance_schedule_groups g ON g.id=gm.group_id AND g.is_active
  WHERE gm.employee_id=p_employee_id AND gm.effective_from<=p_effective_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_effective_date)
 ), candidates AS (
  SELECT 1 priority,'employee'::text scope,p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  WHERE p.scope_type='employee' AND p.employee_id=p_employee_id AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 2,'group',p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN employee_group eg ON eg.group_id=p.group_id
  WHERE p.scope_type='group' AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 3,'department',p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.organisational_unit_id=p.organisational_unit_id
  WHERE p.scope_type='department' AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 4,'employee_rank',p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.position_title=p.selector_value
  WHERE p.scope_type='employee_rank' AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 5,'employee_category',p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.assignment_type=p.selector_value
  WHERE p.scope_type='employee_category' AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 6,'university',p.id,p.rules FROM public.attendance_calculation_policies p
  JOIN public.attendance_calculation_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  WHERE p.scope_type='university' AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
 ), best AS (SELECT * FROM candidates WHERE priority=(SELECT min(priority) FROM candidates))
 SELECT count(*),CASE WHEN count(*)=1 THEN jsonb_build_object('status','configured','scope',min(scope),'policy_id',min(id::text),'rules',min(rules::text)::jsonb) END
 INTO v_count,v_result FROM best;
 IF v_count=0 THEN RETURN jsonb_build_object('status','not_configured','reason','No approved calculation policy matches this employee and date.'); END IF;
 IF v_count>1 THEN RETURN jsonb_build_object('status','ambiguous','reason','Multiple approved calculation policies match at the same precedence.'); END IF;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_resolved_calculation_policy(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_resolved_calculation_policy(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_resolved_calculation_policy(uuid,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_calculate_day(p_employee_id uuid,p_attendance_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_mode jsonb; v_schedule_resolution jsonb; v_policy_resolution jsonb; v_schedule public.attendance_work_schedules%ROWTYPE;
 v_record public.attendance_effective_daily_records%ROWTYPE; v_policy jsonb; v_status_option jsonb;
 v_sessions jsonb; v_session jsonb; v_shift jsonb; v_events jsonb:='[]'::jsonb; v_result jsonb;
 v_shift_index integer:=0; v_session_index integer:=0; v_day jsonb; v_timezone text;
 v_expected_start timestamptz; v_expected_end timestamptz; v_actual_start timestamptz; v_actual_end timestamptz;
 v_late integer; v_early integer; v_missed integer; v_grace integer; v_threshold integer;
 v_rules jsonb; v_rule jsonb; v_status text; v_run_id uuid; v_version integer; v_source_record uuid;
 v_event_ids uuid[]:=ARRAY[]::uuid[]; v_event_count integer; v_open_count integer; v_employee public.hr_employees%ROWTYPE;
 v_is_holiday boolean:=false; v_is_leave boolean:=false; v_operating_mode text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('attendance','view')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_employee_id::text||':'||p_attendance_date::text,0));
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id AND archived_at IS NULL
  AND appointment_date<=p_attendance_date AND (separation_date IS NULL OR separation_date>=p_attendance_date);
 IF NOT FOUND THEN RAISE EXCEPTION 'The employee is not employed on the requested date.'; END IF;
 v_mode:=public.attendance_effective_operating_mode(p_employee_id,p_attendance_date);
 IF v_mode->>'status'<>'configured' THEN
  v_status:=CASE WHEN v_mode->>'status'='ambiguous' THEN 'needs_review' ELSE 'needs_configuration' END;
  v_result:=jsonb_build_object('status',v_status,'reason',COALESCE(v_mode->>'reason','Operating mode is not configured.'));
  v_operating_mode:=NULL;
 ELSE v_operating_mode:=v_mode->>'operating_mode'; END IF;
 IF v_result IS NULL THEN
  v_schedule_resolution:=public.attendance_resolved_schedule(p_employee_id,p_attendance_date);
  IF v_schedule_resolution->>'status'<>'assigned' THEN
   v_status:=CASE WHEN v_schedule_resolution->>'status'='ambiguous' THEN 'needs_review' ELSE 'needs_configuration' END;
   v_result:=jsonb_build_object('status',v_status,'reason',COALESCE(v_schedule_resolution->>'reason','An approved schedule is required.'));
  END IF;
 END IF;
 IF v_result IS NULL THEN
  SELECT * INTO v_schedule FROM public.attendance_work_schedules WHERE id=(v_schedule_resolution->>'schedule_id')::uuid;
  v_timezone:=v_schedule.time_zone;
  SELECT EXISTS(
   SELECT 1 FROM public.attendance_calendar_assignments a
   JOIN public.attendance_calendar_assignment_decisions ad ON ad.assignment_id=a.id AND ad.decision='approved'
   JOIN public.attendance_effective_holidays h ON h.calendar_id=a.calendar_id
   WHERE a.employee_id=p_employee_id AND a.effective_from<=p_attendance_date
    AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
    AND h.date_start<=p_attendance_date AND h.date_end>=p_attendance_date
  ) INTO v_is_holiday;
  SELECT EXISTS(
   SELECT 1 FROM public.hr_leave_requests l
   JOIN public.hr_leave_decisions d ON d.leave_request_id=l.id AND d.decision='approved'
   WHERE l.employee_id=p_employee_id AND l.start_date<=p_attendance_date AND l.end_date>=p_attendance_date
  ) INTO v_is_leave;
  IF v_is_holiday OR v_is_leave THEN
   v_result:=jsonb_build_object('status','exempt','reason',CASE WHEN v_is_holiday AND v_is_leave THEN 'Approved holiday and approved leave cover this date.' WHEN v_is_holiday THEN 'An approved assigned holiday calendar covers this date.' ELSE 'An approved HR leave request covers this date.' END);
  END IF;
 END IF;
 IF v_result IS NULL AND v_operating_mode='manual' THEN
  SELECT * INTO v_record FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=p_employee_id AND r.attendance_date=p_attendance_date
  ORDER BY r.version DESC LIMIT 1;
  IF NOT FOUND THEN
   v_result:=jsonb_build_object('status','needs_review','reason','No approved manual attendance record exists. Missing evidence is not automatically classified as absence.');
  ELSE
   v_sessions:=v_record.sessions; v_source_record:=v_record.id;
   SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=v_record.policy_setting_id;
   SELECT value INTO v_status_option FROM jsonb_array_elements(v_policy->'attendance_statuses') WHERE value->>'value'=v_record.attendance_status;
   IF v_status_option->>'classification'='full_day_absence' THEN
    v_policy_resolution:=public.attendance_resolved_calculation_policy(p_employee_id,p_attendance_date);
    IF v_policy_resolution->>'status'<>'configured' THEN
     v_result:=jsonb_build_object('status','needs_configuration','reason',COALESCE(v_policy_resolution->>'reason','A full-day absence policy is required.'));
    ELSIF v_policy_resolution->'rules'->'full_day_absence'->>'enabled' IS DISTINCT FROM 'true' THEN
     v_result:=jsonb_build_object('status','needs_configuration','reason','The selected calculation policy has not explicitly enabled full-day absence classification.');
    ELSE
     v_events:=jsonb_build_array(jsonb_build_object('event_type','full_day_absence','source','approved_manual_status','attendance_status',v_record.attendance_status,'minutes',NULL));
    END IF;
   END IF;
  END IF;
 ELSIF v_result IS NULL AND v_operating_mode='biometric' THEN
  WITH ordered AS(
   SELECT e.id,e.event_kind,e.occurred_at,lead(e.event_kind) OVER(ORDER BY e.occurred_at) next_kind,
    lead(e.occurred_at) OVER(ORDER BY e.occurred_at) next_at,
    lead(e.id) OVER(ORDER BY e.occurred_at) next_id
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_timezone)::date IN(p_attendance_date,p_attendance_date+1)
  ), pairs AS(
   SELECT id,next_id,occurred_at,next_at FROM ordered
   WHERE event_kind='entry' AND next_kind='exit' AND (occurred_at AT TIME ZONE v_timezone)::date=p_attendance_date
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',occurred_at,'check_out_at',next_at) ORDER BY occurred_at),'[]'::jsonb),
   COALESCE(array_agg(id)||array_agg(next_id),ARRAY[]::uuid[])
  INTO v_sessions,v_event_ids FROM pairs;
  SELECT count(*) INTO v_event_count FROM public.attendance_biometric_events e
  JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
  WHERE e.employee_id=p_employee_id AND e.event_status='mapped' AND (e.occurred_at AT TIME ZONE v_timezone)::date=p_attendance_date;
  SELECT count(*) INTO v_open_count FROM public.attendance_biometric_events e
  LEFT JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id
  WHERE e.employee_id=p_employee_id AND e.event_status='mapped' AND d.id IS NULL
   AND (e.occurred_at AT TIME ZONE v_timezone)::date=p_attendance_date;
  IF v_open_count>0 THEN
   v_result:=jsonb_build_object('status','needs_review','reason','Biometric events are awaiting independent review.');
  ELSIF v_event_count=0 THEN
   v_result:=jsonb_build_object('status','needs_review','reason','No accepted biometric evidence exists. Device silence is not classified as absence.');
  ELSIF jsonb_array_length(v_sessions)=0 THEN
   v_result:=jsonb_build_object('status','needs_review','reason','Accepted biometric events do not form a complete entry/exit pair.');
  END IF;
 END IF;
 IF v_result IS NULL THEN
  v_policy_resolution:=public.attendance_resolved_calculation_policy(p_employee_id,p_attendance_date);
  IF v_policy_resolution->>'status'<>'configured' THEN
   v_result:=jsonb_build_object('status','needs_configuration','reason',COALESCE(v_policy_resolution->>'reason','No calculation policy matches this employee.'));
  ELSE
   v_rules:=v_policy_resolution->'rules';
   v_day:=NULL;
   SELECT value INTO v_day FROM jsonb_array_elements(v_schedule.weekly_pattern) WHERE (value->>'weekday')::integer=extract(isodow FROM p_attendance_date)::integer;
   FOR v_shift IN SELECT value FROM jsonb_array_elements(v_day->'shifts') LOOP
    v_shift_index:=v_shift_index+1;
    v_session:=v_sessions->(v_shift_index-1);
    IF v_session IS NULL THEN
     v_result:=jsonb_build_object('status','needs_review','reason','The evidence does not contain a complete session for every scheduled shift; no absence is inferred.');
     EXIT;
    END IF;
    v_actual_start:=(v_session->>'check_in_at')::timestamptz;
    v_actual_end:=(v_session->>'check_out_at')::timestamptz;
    v_expected_start:=((p_attendance_date::text||' '||(v_shift->>'start_time'))::timestamp) AT TIME ZONE v_timezone;
    v_expected_end:=(((p_attendance_date+COALESCE((v_shift->>'end_day_offset')::integer,0))::text||' '||(v_shift->>'end_time'))::timestamp) AT TIME ZONE v_timezone;
    v_rule:=v_rules->'late_arrival';
    IF v_rule IS NULL OR jsonb_typeof(v_rule->'enabled') IS DISTINCT FROM 'boolean' THEN
     v_result:=jsonb_build_object('status','needs_configuration','reason','Late-arrival rule configuration is incomplete.'); EXIT;
    ELSIF (v_rule->>'enabled')::boolean THEN
     v_grace:=(v_rule->>'grace_minutes')::integer; v_threshold:=(v_rule->>'minimum_minutes')::integer;
     v_late:=greatest(0,ceil(extract(epoch FROM (v_actual_start-v_expected_start))/60)::integer-v_grace);
     IF v_late>v_threshold THEN v_events:=v_events||jsonb_build_array(jsonb_build_object('event_type','late_arrival','minutes',v_late,'scheduled_at',v_expected_start,'actual_at',v_actual_start)); END IF;
    END IF;
    v_rule:=v_rules->'early_departure';
    IF v_rule IS NULL OR jsonb_typeof(v_rule->'enabled') IS DISTINCT FROM 'boolean' THEN
     v_result:=jsonb_build_object('status','needs_configuration','reason','Early-departure rule configuration is incomplete.'); EXIT;
    ELSIF (v_rule->>'enabled')::boolean THEN
     v_grace:=(v_rule->>'grace_minutes')::integer; v_threshold:=(v_rule->>'minimum_minutes')::integer;
     v_early:=greatest(0,ceil(extract(epoch FROM (v_expected_end-v_actual_end))/60)::integer-v_grace);
     IF v_early>v_threshold THEN v_events:=v_events||jsonb_build_array(jsonb_build_object('event_type','early_departure','minutes',v_early,'scheduled_at',v_expected_end,'actual_at',v_actual_end)); END IF;
    END IF;
    v_rule:=v_rules->'partial_absence';
    IF v_rule IS NULL OR jsonb_typeof(v_rule->'enabled') IS DISTINCT FROM 'boolean' THEN
     v_result:=jsonb_build_object('status','needs_configuration','reason','Partial-absence rule configuration is incomplete.'); EXIT;
    ELSIF (v_rule->>'enabled')::boolean THEN
     v_missed:=greatest(0,ceil(extract(epoch FROM (v_expected_end-v_expected_start))/60)::integer-ceil(extract(epoch FROM (v_actual_end-v_actual_start))/60)::integer);
     IF v_missed>(v_rule->>'minimum_missed_minutes')::integer THEN
      v_events:=v_events||jsonb_build_array(jsonb_build_object('event_type','partial_absence','minutes',v_missed,'scheduled_minutes',ceil(extract(epoch FROM (v_expected_end-v_expected_start))/60)::integer,'attended_minutes',ceil(extract(epoch FROM (v_actual_end-v_actual_start))/60)::integer));
     END IF;
    END IF;
   END LOOP;
   IF v_result IS NULL THEN
    v_result:=jsonb_build_object('status','calculated','events',v_events,'event_count',jsonb_array_length(v_events),'calculation_policy_scope',v_policy_resolution->>'scope');
   END IF;
  END IF;
 END IF;
 SELECT COALESCE(max(r.version),0)+1 INTO v_version FROM public.attendance_calculation_runs r
 WHERE r.employee_id=p_employee_id AND r.attendance_date=p_attendance_date;
 INSERT INTO public.attendance_calculation_runs(employee_id,attendance_date,version,calculation_status,operating_mode,
  schedule_assignment_id,schedule_id,calculation_policy_id,source_record_id,source_event_ids,policy_snapshot,result,created_by)
 VALUES(p_employee_id,p_attendance_date,v_version,v_result->>'status',v_operating_mode,
  NULLIF(v_schedule_resolution->>'assignment_id','')::uuid,NULLIF(v_schedule_resolution->>'schedule_id','')::uuid,
  NULLIF(v_policy_resolution->>'policy_id','')::uuid,v_source_record,v_event_ids,
  CASE WHEN v_policy_resolution->>'status'='configured' THEN v_policy_resolution ELSE NULL END,v_result,auth.uid())
 RETURNING id INTO v_run_id;
 RETURN jsonb_build_object('id',v_run_id,'version',v_version)||v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_day(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_day(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_day(uuid,date) TO authenticated;

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_run_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_run public.attendance_calculation_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_calculations') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance calculation review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_run FROM public.attendance_calculation_runs WHERE id=NEW.run_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance calculation run not found.'; END IF;
 IF v_run.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The calculation creator cannot approve or reject their own result.'; END IF;
 IF v_run.calculation_status<>'calculated' AND NEW.decision='approved' THEN
  RAISE EXCEPTION 'A calculation requiring configuration or review cannot be approved.';
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_calculation_run_decisions WHERE run_id=NEW.run_id) THEN
  RAISE EXCEPTION 'This calculation run has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calculation_run_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_run_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_run_decision_validate BEFORE INSERT ON public.attendance_calculation_run_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calculation_run_decision();

