-- Effective-dated attendance calculation rules and auditable calculation results.
-- Policy values are intentionally not seeded; the calculation engine returns explicit configuration states.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','calculate','Calculate attendance outcomes from approved schedules and verified evidence'),
 ('attendance','confirm_evidence','Confirm evidence completeness before absence classification'),
 ('attendance','approve_calculations','Approve or reject calculated attendance outcomes')
ON CONFLICT(module,action) DO NOTHING;

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_rules()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; section jsonb; n numeric;
BEGIN
 IF NEW.setting_key<>'attendance.calculation_rules' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active attendance calculation rules must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Attendance calculation rules must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['lateness','early_departure','absence','leave','holiday'] LOOP
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Attendance calculation rules require a % object.',k; END IF;
 END LOOP;
 section:=v->'lateness';
 FOREACH k IN ARRAY ARRAY['enabled','grace_period_minutes','rounding_method','rounding_interval_minutes'] LOOP
  IF NOT(section ? k) THEN RAISE EXCEPTION 'Lateness rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(section->'enabled') NOT IN('boolean','null') OR jsonb_typeof(section->'grace_period_minutes') NOT IN('number','null')
  OR jsonb_typeof(section->'rounding_method') NOT IN('string','null') OR jsonb_typeof(section->'rounding_interval_minutes') NOT IN('number','null') THEN
  RAISE EXCEPTION 'Lateness rule fields have invalid types.';
 END IF;
 IF jsonb_typeof(section->'grace_period_minutes')='number' AND ((section->>'grace_period_minutes')::numeric<0 OR trunc((section->>'grace_period_minutes')::numeric)<>(section->>'grace_period_minutes')::numeric) THEN
  RAISE EXCEPTION 'Grace period must be a nonnegative whole number.';
 END IF;
 IF jsonb_typeof(section->'rounding_method')='string' AND section->>'rounding_method' NOT IN('none','nearest','up','down') THEN RAISE EXCEPTION 'Unsupported lateness rounding method.'; END IF;
 IF jsonb_typeof(section->'rounding_interval_minutes')='number' AND ((section->>'rounding_interval_minutes')::numeric<=0 OR trunc((section->>'rounding_interval_minutes')::numeric)<>(section->>'rounding_interval_minutes')::numeric) THEN
  RAISE EXCEPTION 'Rounding interval must be a positive whole number.';
 END IF;
 section:=v->'early_departure';
 FOREACH k IN ARRAY ARRAY['enabled','threshold_minutes','rounding_method','rounding_interval_minutes'] LOOP
  IF NOT(section ? k) THEN RAISE EXCEPTION 'Early departure rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(section->'enabled') NOT IN('boolean','null') OR jsonb_typeof(section->'threshold_minutes') NOT IN('number','null')
  OR jsonb_typeof(section->'rounding_method') NOT IN('string','null') OR jsonb_typeof(section->'rounding_interval_minutes') NOT IN('number','null') THEN
  RAISE EXCEPTION 'Early departure rule fields have invalid types.';
 END IF;
 IF jsonb_typeof(section->'threshold_minutes')='number' AND ((section->>'threshold_minutes')::numeric<0 OR trunc((section->>'threshold_minutes')::numeric)<>(section->>'threshold_minutes')::numeric) THEN
  RAISE EXCEPTION 'Early departure threshold must be a nonnegative whole number.';
 END IF;
 IF jsonb_typeof(section->'rounding_method')='string' AND section->>'rounding_method' NOT IN('none','nearest','up','down') THEN RAISE EXCEPTION 'Unsupported early departure rounding method.'; END IF;
 IF jsonb_typeof(section->'rounding_interval_minutes')='number' AND ((section->>'rounding_interval_minutes')::numeric<=0 OR trunc((section->>'rounding_interval_minutes')::numeric)<>(section->>'rounding_interval_minutes')::numeric) THEN
  RAISE EXCEPTION 'Rounding interval must be a positive whole number.';
 END IF;
 section:=v->'absence';
 FOREACH k IN ARRAY ARRAY['full_day_condition','partial_session_condition','missing_punch_action'] LOOP
  IF NOT(section ? k) THEN RAISE EXCEPTION 'Absence rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(section->'full_day_condition') NOT IN('string','null') OR jsonb_typeof(section->'partial_session_condition') NOT IN('string','null')
  OR jsonb_typeof(section->'missing_punch_action') NOT IN('string','null') THEN RAISE EXCEPTION 'Absence rule fields have invalid types.'; END IF;
 IF jsonb_typeof(section->'full_day_condition')='string' AND section->>'full_day_condition'<>'no_valid_sessions' THEN RAISE EXCEPTION 'Unsupported full-day absence condition.'; END IF;
 IF jsonb_typeof(section->'partial_session_condition')='string' AND section->>'partial_session_condition'<>'one_or_more_required_shifts_missing' THEN RAISE EXCEPTION 'Unsupported partial-session absence condition.'; END IF;
 IF jsonb_typeof(section->'missing_punch_action')='string' AND section->>'missing_punch_action' NOT IN('needs_review','do_not_classify') THEN RAISE EXCEPTION 'Unsupported missing-punch action.'; END IF;
 section:=v->'leave';
 FOREACH k IN ARRAY ARRAY['measurement_unit','units_per_day','full_day_match_method'] LOOP
  IF NOT(section ? k) THEN RAISE EXCEPTION 'Leave exemption rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(section->'measurement_unit') NOT IN('string','null') OR jsonb_typeof(section->'units_per_day') NOT IN('number','null')
  OR jsonb_typeof(section->'full_day_match_method') NOT IN('string','null') THEN RAISE EXCEPTION 'Leave exemption rule fields have invalid types.'; END IF;
 IF jsonb_typeof(section->'units_per_day')='number' AND (section->>'units_per_day')::numeric<=0 THEN RAISE EXCEPTION 'Leave units per day must be positive.'; END IF;
 IF jsonb_typeof(section->'full_day_match_method')='string' AND section->>'full_day_match_method'<>'equal_units_per_calendar_day' THEN RAISE EXCEPTION 'Unsupported full-day leave matching method.'; END IF;
 section:=v->'holiday';
 IF NOT(section ? 'exempt_when_calendar_entry') OR jsonb_typeof(section->'exempt_when_calendar_entry') NOT IN('boolean','null') THEN
  RAISE EXCEPTION 'Holiday exemption must be explicitly true, false or null.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calculation_rules() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_rules() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_attendance_calculation_rules
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='attendance.calculation_rules' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_attendance_calculation_rules();

CREATE OR REPLACE FUNCTION public.attendance_calculation_rules_context(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.calculation_rules' AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','not_configured','reason','No approved Attendance calculation rules cover this date.'); END IF;
 RETURN jsonb_build_object('status','configured','setting_id',v_setting.id,'version',v_setting.version,'rules',v_setting.value_text::jsonb);
END $$;
ALTER FUNCTION public.attendance_calculation_rules_context(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculation_rules_context(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculation_rules_context(date) TO authenticated;

CREATE OR REPLACE FUNCTION private.round_attendance_minutes(p_minutes integer,p_method text,p_interval integer)
RETURNS integer LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
BEGIN
 IF p_minutes<=0 OR p_method='none' THEN RETURN greatest(0,p_minutes); END IF;
 IF p_interval IS NULL OR p_interval<=0 THEN RAISE EXCEPTION 'A positive rounding interval is required for the selected rounding method.'; END IF;
 IF p_method='nearest' THEN RETURN greatest(0,round(p_minutes::numeric/p_interval)::integer*p_interval); END IF;
 IF p_method='up' THEN RETURN greatest(0,ceil(p_minutes::numeric/p_interval)::integer*p_interval); END IF;
 IF p_method='down' THEN RETURN greatest(0,floor(p_minutes::numeric/p_interval)::integer*p_interval); END IF;
 RAISE EXCEPTION 'Unsupported attendance rounding method.';
END $$;
ALTER FUNCTION private.round_attendance_minutes(integer,text,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.round_attendance_minutes(integer,text,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE public.attendance_calculation_runs(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 source_mode text NOT NULL CHECK(source_mode IN('manual','biometric')),
 schedule_assignment_id uuid,
 schedule_assignment_scope text CHECK(schedule_assignment_scope IS NULL OR schedule_assignment_scope IN('individual','group','department')),
 source_record_id uuid REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 schedule_id uuid REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 schedule_policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 calculation_rules_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 operating_mode_assignment_id uuid REFERENCES public.attendance_operating_mode_assignments(id) ON DELETE RESTRICT,
 source_event_ids jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(source_event_ids)='array'),
 source_sessions jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(source_sessions)='array'),
 evidence_complete boolean NOT NULL DEFAULT false,
 classification text NOT NULL CHECK(classification IN('on_time','late','early_departure','late_and_early_departure','partial_absence','full_day_absence','holiday_exempt','approved_leave_exempt','non_working_day','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','needs_review','needs_configuration','ambiguous_calendar','partial_leave_requires_review')),
 metrics jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(metrics)='object'),
 reason text CHECK(reason IS NULL OR length(reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_calculation_runs_employee_date_idx ON public.attendance_calculation_runs(employee_id,attendance_date DESC,created_at DESC);
CREATE TABLE public.attendance_calculation_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calculation_run_id uuid NOT NULL UNIQUE REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_calculation_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calculation_runs FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calculation_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calculation_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_calculation_runs,public.attendance_calculation_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.attendance_calculation_runs TO authenticated;
GRANT SELECT,INSERT ON public.attendance_calculation_decisions TO authenticated;
CREATE POLICY attendance_calculation_runs_select ON public.attendance_calculation_runs
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_decisions_select ON public.attendance_calculation_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_calculation_decisions_insert ON public.attendance_calculation_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_calculations') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_run public.attendance_calculation_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calculations') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance calculation approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_run FROM public.attendance_calculation_runs WHERE id=NEW.calculation_run_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance calculation run was not found.'; END IF;
 IF v_run.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The calculation creator cannot approve their own calculation.'; END IF;
 IF v_run.classification IN('not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','needs_review','needs_configuration','ambiguous_calendar','partial_leave_requires_review') THEN
  RAISE EXCEPTION 'A calculation requiring configuration or review cannot be approved.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calculation_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_decision_validate BEFORE INSERT ON public.attendance_calculation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calculation_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_calculation_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance calculation runs and decisions are append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_calculation_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_calculation_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_runs
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_history_mutation();
CREATE TRIGGER attendance_calculation_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_calculation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calculation_history_mutation();
CREATE TRIGGER attendance_calculation_runs_audit AFTER INSERT ON public.attendance_calculation_runs
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_calculation_decisions_audit AFTER INSERT ON public.attendance_calculation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_calculate_day(
 p_employee_id uuid,p_attendance_date date,p_source_mode text,
 p_sessions jsonb DEFAULT '[]'::jsonb,p_biometric_event_ids uuid[] DEFAULT ARRAY[]::uuid[],
 p_evidence_complete boolean DEFAULT false
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_mode jsonb; v_schedule_resolution jsonb; v_rules_context jsonb; v_rules jsonb;
 v_schedule public.attendance_work_schedules%ROWTYPE; v_manual_record public.attendance_effective_daily_records%ROWTYPE; v_run_id uuid;
 v_manual_policy jsonb; v_manual_status jsonb; v_source_record_id uuid;
 v_classification text:='needs_review'; v_reason text:='Attendance calculation requires review.';
 v_sessions jsonb:=COALESCE(p_sessions,'[]'::jsonb); v_events jsonb:='[]'::jsonb;
 v_expected jsonb:='[]'::jsonb; v_expected_count integer:=0; v_session_count integer:=0;
 v_late_total integer:=0; v_early_total integer:=0; v_late integer; v_early integer;
 v_grace integer; v_late_method text; v_late_interval integer;
 v_early_threshold integer; v_early_method text; v_early_interval integer;
 v_lateness jsonb; v_early_rules jsonb; v_absence jsonb; v_leave_rules jsonb; v_holiday_rules jsonb;
 v_assignment_id uuid; v_assignment_scope text; v_schedule_id uuid; v_schedule_policy_id uuid; v_rules_id uuid; v_mode_assignment_id uuid;
 v_calendar_count integer; v_calendar_id uuid; v_holiday_count integer; v_leave_count integer;
 v_leave record; v_event_count integer; v_event_ids jsonb:='[]'::jsonb;
 v_index integer:=0; v_shift jsonb; v_session jsonb; v_expected_start timestamptz; v_expected_end timestamptz;
 v_check_in timestamptz; v_check_out timestamptz; v_break integer; v_metrics jsonb:='{}'::jsonb;
BEGIN
 <<calc_block>>
 BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL OR p_source_mode IS NULL OR p_source_mode NOT IN('manual','biometric') THEN RAISE EXCEPTION 'Employee, date and source mode are required.'; END IF;
 IF p_evidence_complete AND NOT public.has_permission('attendance','confirm_evidence') THEN RAISE EXCEPTION 'Evidence completeness confirmation permission is required.' USING ERRCODE='42501'; END IF;
 IF p_source_mode='manual' AND (p_biometric_event_ids IS NOT NULL AND cardinality(p_biometric_event_ids)>0) THEN RAISE EXCEPTION 'Manual calculations cannot include biometric event references.'; END IF;
 IF p_source_mode='manual' AND jsonb_array_length(COALESCE(p_sessions,'[]'::jsonb))>0 THEN RAISE EXCEPTION 'Manual calculations must use an approved Attendance Register record, not client-supplied sessions.'; END IF;
 IF p_source_mode='biometric' AND (p_sessions IS NOT NULL AND jsonb_array_length(COALESCE(p_sessions,'[]'::jsonb))>0) THEN RAISE EXCEPTION 'Biometric calculations must use approved biometric event references.'; END IF;
 IF jsonb_typeof(v_sessions)<>'array' OR jsonb_array_length(v_sessions)>64 THEN RAISE EXCEPTION 'Attendance sessions must be a JSON array within the supported bound.'; END IF;
 v_mode:=public.attendance_effective_operating_mode(p_employee_id,p_attendance_date);
 v_mode_assignment_id:=NULLIF(v_mode->>'assignment_id','')::uuid;
 IF v_mode->>'status'<>'configured' THEN v_classification:='mode_not_configured';v_reason:=COALESCE(v_mode->>'reason','Operating mode is not configured.');EXIT calc_block; END IF;
 IF v_mode->>'operating_mode'<>p_source_mode THEN v_classification:='mode_mismatch';v_reason:='Calculation source does not match the approved employee operating mode.';EXIT calc_block; END IF;
 v_schedule_resolution:=public.attendance_resolved_schedule(p_employee_id,p_attendance_date);
 IF v_schedule_resolution->>'status'='not_assigned' THEN v_classification:='not_assigned';v_reason:=v_schedule_resolution->>'reason';EXIT calc_block; END IF;
 IF v_schedule_resolution->>'status'<>'assigned' THEN v_classification:='ambiguous_schedule';v_reason:=COALESCE(v_schedule_resolution->>'reason','Schedule assignment is ambiguous.');EXIT calc_block; END IF;
 v_assignment_id:=NULLIF(v_schedule_resolution->>'assignment_id','')::uuid;
 v_assignment_scope:=v_schedule_resolution->>'scope';
 v_schedule_id:=NULLIF(v_schedule_resolution->>'schedule_id','')::uuid;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=v_schedule_id;
 IF NOT FOUND THEN v_classification:='not_assigned';v_reason:='The resolved work schedule is no longer approved.';EXIT calc_block; END IF;
 v_schedule_policy_id:=v_schedule.policy_setting_id;
 v_rules_context:=public.attendance_calculation_rules_context(p_attendance_date);
 IF v_rules_context->>'status'<>'configured' THEN v_classification:='rules_not_configured';v_reason:=v_rules_context->>'reason';EXIT calc_block; END IF;
 v_rules:=v_rules_context->'rules';v_rules_id:=NULLIF(v_rules_context->>'setting_id','')::uuid;
 v_lateness:=v_rules->'lateness';v_early_rules:=v_rules->'early_departure';v_absence:=v_rules->'absence';v_leave_rules:=v_rules->'leave';v_holiday_rules:=v_rules->'holiday';
 -- Approved employee holiday calendar; no calendar or holiday is inferred.
 SELECT count(*),(array_agg(a.calendar_id))[1] INTO v_calendar_count,v_calendar_id
 FROM public.attendance_calendar_assignments a
 JOIN public.attendance_calendar_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=p_employee_id AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date);
 IF v_calendar_count>1 THEN v_classification:='ambiguous_calendar';v_reason:='More than one approved holiday calendar applies to this employee and date.';EXIT calc_block; END IF;
 IF v_calendar_count=1 THEN
  SELECT count(*) INTO v_holiday_count FROM public.attendance_holiday_entries h
  JOIN public.attendance_holiday_entry_decisions hd ON hd.entry_id=h.id AND hd.decision='approved'
  WHERE h.calendar_id=v_calendar_id AND h.date_start<=p_attendance_date AND h.date_end>=p_attendance_date;
  IF v_holiday_count>0 THEN
   IF jsonb_typeof(v_holiday_rules->'exempt_when_calendar_entry') IS DISTINCT FROM 'boolean' THEN v_classification:='needs_configuration';v_reason:='Holiday exemption behavior is not configured.';EXIT calc_block; END IF;
   IF (v_holiday_rules->>'exempt_when_calendar_entry')::boolean THEN v_classification:='holiday_exempt';v_reason:='An approved assigned holiday calendar entry covers this date.';EXIT calc_block; END IF;
  END IF;
 END IF;
 -- Approved leave is only a full-day exemption when its measurement is explicitly mapped.
 SELECT count(*) INTO v_leave_count FROM public.hr_leave_requests lr
 JOIN LATERAL(SELECT ld.decision FROM public.hr_leave_decisions ld WHERE ld.leave_request_id=lr.id ORDER BY ld.decided_at DESC,ld.id DESC LIMIT 1) latest ON latest.decision='approved'
 WHERE lr.employee_id=p_employee_id AND lr.start_date<=p_attendance_date AND lr.end_date>=p_attendance_date;
 IF v_leave_count>1 THEN v_classification:='needs_review';v_reason:='Multiple approved leave requests overlap this attendance date.';EXIT calc_block; END IF;
 IF v_leave_count=1 THEN
  SELECT lr.* INTO v_leave FROM public.hr_leave_requests lr
  JOIN LATERAL(SELECT ld.decision FROM public.hr_leave_decisions ld WHERE ld.leave_request_id=lr.id ORDER BY ld.decided_at DESC,ld.id DESC LIMIT 1) latest ON latest.decision='approved'
  WHERE lr.employee_id=p_employee_id AND lr.start_date<=p_attendance_date AND lr.end_date>=p_attendance_date LIMIT 1;
  IF jsonb_typeof(v_leave_rules->'measurement_unit') IS DISTINCT FROM 'string' OR jsonb_typeof(v_leave_rules->'units_per_day') IS DISTINCT FROM 'number'
   OR jsonb_typeof(v_leave_rules->'full_day_match_method') IS DISTINCT FROM 'string' THEN
   v_classification:='needs_configuration';v_reason:='Approved leave exists, but its full-day attendance exemption mapping is not configured.';EXIT calc_block;
  END IF;
  IF v_leave.measurement_unit=v_leave_rules->>'measurement_unit'
   AND v_leave_rules->>'full_day_match_method'='equal_units_per_calendar_day'
   AND v_leave.requested_units/((v_leave.end_date-v_leave.start_date)+1)=(v_leave_rules->>'units_per_day')::numeric THEN
   v_classification:='approved_leave_exempt';v_reason:='An approved full-day leave request matches the configured leave measurement.';EXIT calc_block;
  ELSE
   v_classification:='partial_leave_requires_review';v_reason:='Approved leave does not match the configured full-day measurement exactly.';EXIT calc_block;
  END IF;
 END IF;
 -- Determine the approved work shifts for the local weekday in the schedule timezone.
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'start_at',((p_attendance_date::text||' '||(sh.value->>'start_time'))::timestamp AT TIME ZONE v_schedule.time_zone),
  'end_at',(((p_attendance_date+((sh.value->>'end_day_offset')::integer))::text||' '||(sh.value->>'end_time'))::timestamp AT TIME ZONE v_schedule.time_zone),
  'break_minutes',sh.value->'break_minutes'
 ) ORDER BY sh.value->>'start_time'),'[]'::jsonb)
 INTO v_expected
 FROM jsonb_array_elements(v_schedule.weekly_pattern) wd(value)
 CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
 WHERE (wd.value->>'weekday')::integer=extract(isodow FROM p_attendance_date)::integer;
 v_expected_count:=jsonb_array_length(v_expected);
 -- Manual sessions are sanitized check-in/check-out pairs. Biometric sessions are built only from approved events.
 IF p_source_mode='manual' THEN
  SELECT * INTO v_manual_record FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=p_employee_id AND r.attendance_date=p_attendance_date
  ORDER BY r.version DESC LIMIT 1;
  IF NOT FOUND THEN
   v_classification:='needs_review';v_reason:='No approved manual Attendance Register record exists for this employee and date.';EXIT calc_block;
  END IF;
  v_source_record_id:=v_manual_record.id;
  v_sessions:=v_manual_record.sessions;
  SELECT s.value_text::jsonb INTO v_manual_policy FROM public.institutional_policy_settings s
  JOIN public.attendance_daily_records r ON r.policy_setting_id=s.id
  WHERE r.id=v_manual_record.id;
  SELECT value INTO v_manual_status FROM jsonb_array_elements(v_manual_policy->'attendance_statuses')
  WHERE value->>'value'=v_manual_record.attendance_status;
  IF v_manual_status->>'classification'='full_day_absence' THEN
   IF v_absence->>'full_day_condition' IS DISTINCT FROM 'no_valid_sessions' OR jsonb_array_length(v_sessions)>0 THEN
    v_classification:='needs_configuration';v_reason:='The approved absence status, empty session evidence and full-day absence rule do not agree.';EXIT calc_block;
   END IF;
   v_classification:='full_day_absence';v_reason:='Full-day absence is based on an approved manual Attendance Register status.';EXIT calc_block;
  ELSIF v_manual_status->>'classification'='partial_absence' THEN
   IF jsonb_array_length(v_sessions)=0 OR jsonb_array_length(v_sessions)>=v_expected_count THEN
    v_classification:='needs_review';v_reason:='The approved partial-absence status does not match the recorded session evidence.';EXIT calc_block;
   END IF;
   IF v_absence->>'partial_session_condition' IS DISTINCT FROM 'one_or_more_required_shifts_missing' THEN
    v_classification:='needs_configuration';v_reason:='Partial-session absence is not configured for approved manual statuses.';EXIT calc_block;
   END IF;
   IF NOT p_evidence_complete THEN
    v_classification:='needs_review';v_reason:='The approved partial-absence status still requires explicit evidence-completeness confirmation.';EXIT calc_block;
   END IF;
   v_classification:='partial_absence';v_reason:='Partial absence is based on an approved manual Attendance Register status and confirmed evidence.';EXIT calc_block;
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_sessions) x(value)
   WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'object' OR NOT(x.value ?& ARRAY['check_in_at','check_out_at'])
    OR (x.value-ARRAY['check_in_at','check_out_at'])<>'{}'::jsonb
    OR COALESCE(x.value->>'check_in_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
  IF p_biometric_event_ids IS NULL OR cardinality(p_biometric_event_ids)=0 OR cardinality(p_biometric_event_ids)>128 THEN
   v_classification:='needs_review';v_reason:='Select approved biometric event references before calculation.';EXIT calc_block;
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT count(*),COALESCE(jsonb_agg(to_jsonb(id) ORDER BY rn),'[]'::jsonb)
  INTO v_event_count,v_event_ids FROM selected;
  IF v_event_count<>cardinality(p_biometric_event_ids) OR v_event_count%2<>0 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(v_event_ids) WITH ORDINALITY a(value,ord)
   WHERE a.value->>'event_kind'='unknown'
  ) THEN v_classification:='needs_review';v_reason:='Biometric event references are incomplete, unapproved, duplicated or ambiguous.';EXIT calc_block; END IF;
  WITH selected AS(
   SELECT e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_sessions FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF jsonb_array_length(v_sessions)*2<>v_event_count THEN v_classification:='needs_review';v_reason:='Biometric events do not form complete ordered entry and exit pairs.';EXIT calc_block; END IF;
 END IF;
 v_session_count:=jsonb_array_length(v_sessions);
 IF v_expected_count=0 THEN
  IF v_session_count=0 THEN v_classification:='non_working_day';v_reason:='The approved employee schedule defines no shifts for this weekday.';
  ELSE v_classification:='needs_review';v_reason:='Attendance events exist on a day with no scheduled shifts.'; END IF;
  EXIT calc_block;
 END IF;
 IF v_session_count=0 THEN
  IF p_source_mode='manual' THEN
   v_classification:='needs_review';v_reason:='An approved manual record without sessions must carry an explicitly configured absence status; missing punches alone are not absence.';EXIT calc_block;
  END IF;
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='No attendance events are present and evidence completeness has not been confirmed.';EXIT calc_block; END IF;
  IF v_absence->>'full_day_condition' IS DISTINCT FROM 'no_valid_sessions' THEN v_classification:='needs_configuration';v_reason:='Full-day absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='full_day_absence';v_reason:='No valid biometric sessions were recorded after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<v_expected_count THEN
  IF p_source_mode='manual' THEN
   v_classification:='needs_review';v_reason:='A manual register status must explicitly classify partial absence; fewer sessions alone are not absence.';EXIT calc_block;
  END IF;
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='Some expected shifts have no matching attendance session and evidence is incomplete.';EXIT calc_block; END IF;
  IF v_absence->>'partial_session_condition' IS NULL THEN v_classification:='needs_configuration';v_reason:='Partial-session absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='partial_absence';v_reason:='One or more required shifts have no complete session after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<>v_expected_count THEN v_classification:='needs_review';v_reason:='The number of attendance sessions does not match the approved schedule shifts.';EXIT calc_block; END IF;
 IF jsonb_typeof(v_lateness->'enabled') IS DISTINCT FROM 'boolean' OR jsonb_typeof(v_early_rules->'enabled') IS DISTINCT FROM 'boolean' THEN
  v_classification:='needs_configuration';v_reason:='Lateness and early-departure activation must be explicitly configured.';EXIT calc_block;
 END IF;
 IF (v_lateness->>'enabled')::boolean AND (jsonb_typeof(v_lateness->'grace_period_minutes')<>'number' OR jsonb_typeof(v_lateness->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_lateness->>'rounding_method')<>'none' AND jsonb_typeof(v_lateness->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled lateness rules require a grace period and complete rounding settings.';EXIT calc_block;
 END IF;
 IF (v_early_rules->>'enabled')::boolean AND (jsonb_typeof(v_early_rules->'threshold_minutes')<>'number' OR jsonb_typeof(v_early_rules->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_early_rules->>'rounding_method')<>'none' AND jsonb_typeof(v_early_rules->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled early-departure rules require a threshold and complete rounding settings.';EXIT calc_block;
 END IF;
 FOR v_shift IN SELECT value FROM jsonb_array_elements(v_expected) LOOP
  v_index:=v_index+1;v_session:=v_sessions->(v_index-1);
  v_expected_start:=(v_shift->>'start_at')::timestamptz;v_expected_end:=(v_shift->>'end_at')::timestamptz;
  v_check_in:=(v_session->>'check_in_at')::timestamptz;v_check_out:=(v_session->>'check_out_at')::timestamptz;
  IF v_check_out<=v_check_in THEN v_classification:='needs_review';v_reason:='A session end must be after its start.';EXIT calc_block; END IF;
  IF v_check_in>=v_expected_end OR v_check_out<=v_expected_start THEN v_classification:='needs_review';v_reason:='An attendance session does not overlap its resolved scheduled shift.';EXIT calc_block; END IF;
  v_late:=greatest(0,ceil(extract(epoch FROM (v_check_in-v_expected_start))/60)::integer);
  v_early:=greatest(0,ceil(extract(epoch FROM (v_expected_end-v_check_out))/60)::integer);
  IF (v_lateness->>'enabled')::boolean THEN
   v_late:=private.round_attendance_minutes(v_late,v_lateness->>'rounding_method',NULLIF(v_lateness->>'rounding_interval_minutes','')::integer);
   IF v_late<=(v_lateness->>'grace_period_minutes')::integer THEN v_late:=0; END IF;
  ELSE v_late:=0; END IF;
  IF (v_early_rules->>'enabled')::boolean THEN
   v_early:=private.round_attendance_minutes(v_early,v_early_rules->>'rounding_method',NULLIF(v_early_rules->>'rounding_interval_minutes','')::integer);
   IF v_early<=(v_early_rules->>'threshold_minutes')::integer THEN v_early:=0; END IF;
  ELSE v_early:=0; END IF;
  v_late_total:=v_late_total+v_late;v_early_total:=v_early_total+v_early;
 END LOOP;
 IF v_late_total>0 AND v_early_total>0 THEN v_classification:='late_and_early_departure';
 ELSIF v_late_total>0 THEN v_classification:='late';
 ELSIF v_early_total>0 THEN v_classification:='early_departure';
 ELSE v_classification:='on_time'; END IF;
 v_reason:='Attendance sessions were compared with the approved effective schedule and calculation policy.';
 v_metrics:=jsonb_build_object('expected_shifts',v_expected_count,'observed_sessions',v_session_count,'lateness_minutes',v_late_total,'early_departure_minutes',v_early_total,'schedule_time_zone',v_schedule.time_zone);
 END calc_block;
 INSERT INTO public.attendance_calculation_runs(employee_id,attendance_date,source_mode,schedule_assignment_id,schedule_assignment_scope,source_record_id,schedule_id,schedule_policy_setting_id,calculation_rules_setting_id,operating_mode_assignment_id,source_event_ids,source_sessions,evidence_complete,classification,metrics,reason,created_by)
 VALUES(p_employee_id,p_attendance_date,p_source_mode,v_assignment_id,v_assignment_scope,v_source_record_id,v_schedule_id,v_schedule_policy_id,v_rules_id,v_mode_assignment_id,
  v_event_ids,v_sessions,p_evidence_complete,v_classification,v_metrics,v_reason,auth.uid())
 RETURNING id INTO v_run_id;
 RETURN jsonb_build_object('id',v_run_id,'classification',v_classification,'reason',v_reason,'metrics',v_metrics,'schedule_id',v_schedule_id,'schedule_assignment_id',v_assignment_id,'schedule_assignment_scope',v_assignment_scope,'rules_setting_id',v_rules_id);
END $$;
ALTER FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_calculation_event_options(p_employee_id uuid,p_attendance_date date)
RETURNS TABLE(id uuid,occurred_at timestamptz,event_kind text,device_code text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mode jsonb; v_schedule_resolution jsonb; v_schedule_timezone text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 v_mode:=public.attendance_effective_operating_mode(p_employee_id,p_attendance_date);
 IF v_mode->>'status'<>'configured' OR v_mode->>'operating_mode'<>'biometric' THEN RETURN; END IF;
 v_schedule_resolution:=public.attendance_resolved_schedule(p_employee_id,p_attendance_date);
 IF v_schedule_resolution->>'status'<>'assigned' THEN RETURN; END IF;
 SELECT s.time_zone INTO v_schedule_timezone FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=(v_schedule_resolution->>'schedule_id')::uuid;
 IF v_schedule_timezone IS NULL THEN RETURN; END IF;
 RETURN QUERY
 SELECT e.id,e.occurred_at,e.event_kind,d.device_code
 FROM public.attendance_biometric_events e
 JOIN public.attendance_biometric_event_decisions ed ON ed.event_id=e.id AND ed.decision='accepted'
 JOIN public.attendance_biometric_devices d ON d.id=e.device_id
 WHERE e.employee_id=p_employee_id AND e.event_status='mapped'
  AND (e.occurred_at AT TIME ZONE v_schedule_timezone)::date IN(p_attendance_date,p_attendance_date+1)
 ORDER BY e.occurred_at,e.id;
END $$;
ALTER FUNCTION public.attendance_calculation_event_options(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculation_event_options(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculation_event_options(uuid,date) TO authenticated;

    OR COALESCE(x.value->>'check_out_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
  IF p_biometric_event_ids IS NULL OR cardinality(p_biometric_event_ids)=0 OR cardinality(p_biometric_event_ids)>128 THEN
   v_classification:='needs_review';v_reason:='Select approved biometric event references before calculation.';EXIT calc_block;
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT count(*),COALESCE(jsonb_agg(to_jsonb(id) ORDER BY rn),'[]'::jsonb)
  INTO v_event_count,v_event_ids FROM selected;
  IF v_event_count<>cardinality(p_biometric_event_ids) OR v_event_count%2<>0 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(v_event_ids) WITH ORDINALITY a(value,ord)
   WHERE a.value->>'event_kind'='unknown'
  ) THEN v_classification:='needs_review';v_reason:='Biometric event references are incomplete, unapproved, duplicated or ambiguous.';EXIT calc_block; END IF;
  WITH selected AS(
   SELECT e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_sessions FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF jsonb_array_length(v_sessions)*2<>v_event_count THEN v_classification:='needs_review';v_reason:='Biometric events do not form complete ordered entry and exit pairs.';EXIT calc_block; END IF;
 END IF;
 v_session_count:=jsonb_array_length(v_sessions);
 IF v_expected_count=0 THEN
  IF v_session_count=0 THEN v_classification:='non_working_day';v_reason:='The approved employee schedule defines no shifts for this weekday.';
  ELSE v_classification:='needs_review';v_reason:='Attendance events exist on a day with no scheduled shifts.'; END IF;
  EXIT calc_block;
 END IF;
 IF v_session_count=0 THEN
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='No attendance events are present and evidence completeness has not been confirmed.';EXIT calc_block; END IF;
  IF v_absence->>'full_day_condition' IS NULL THEN v_classification:='needs_configuration';v_reason:='Full-day absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='full_day_absence';v_reason:='No valid sessions were recorded after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<v_expected_count THEN
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='Some expected shifts have no matching attendance session and evidence is incomplete.';EXIT calc_block; END IF;
  IF v_absence->>'partial_session_condition' IS NULL THEN v_classification:='needs_configuration';v_reason:='Partial-session absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='partial_absence';v_reason:='One or more required shifts have no complete session after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<>v_expected_count THEN v_classification:='needs_review';v_reason:='The number of attendance sessions does not match the approved schedule shifts.';EXIT calc_block; END IF;
 IF jsonb_typeof(v_lateness->'enabled') IS DISTINCT FROM 'boolean' OR jsonb_typeof(v_early_rules->'enabled') IS DISTINCT FROM 'boolean' THEN
  v_classification:='needs_configuration';v_reason:='Lateness and early-departure activation must be explicitly configured.';EXIT calc_block;
 END IF;
 IF (v_lateness->>'enabled')::boolean AND (jsonb_typeof(v_lateness->'grace_period_minutes')<>'number' OR jsonb_typeof(v_lateness->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_lateness->>'rounding_method')<>'none' AND jsonb_typeof(v_lateness->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled lateness rules require a grace period and complete rounding settings.';EXIT calc_block;
 END IF;
 IF (v_early_rules->>'enabled')::boolean AND (jsonb_typeof(v_early_rules->'threshold_minutes')<>'number' OR jsonb_typeof(v_early_rules->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_early_rules->>'rounding_method')<>'none' AND jsonb_typeof(v_early_rules->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled early-departure rules require a threshold and complete rounding settings.';EXIT calc_block;
 END IF;
 FOR v_shift IN SELECT value FROM jsonb_array_elements(v_expected) LOOP
  v_index:=v_index+1;v_session:=v_sessions->(v_index-1);
  v_expected_start:=(v_shift->>'start_at')::timestamptz;v_expected_end:=(v_shift->>'end_at')::timestamptz;
  v_check_in:=(v_session->>'check_in_at')::timestamptz;v_check_out:=(v_session->>'check_out_at')::timestamptz;
  IF v_check_out<=v_check_in THEN v_classification:='needs_review';v_reason:='A session end must be after its start.';EXIT calc_block; END IF;
  IF v_check_in>=v_expected_end OR v_check_out<=v_expected_start THEN v_classification:='needs_review';v_reason:='An attendance session does not overlap its resolved scheduled shift.';EXIT calc_block; END IF;
  v_late:=greatest(0,ceil(extract(epoch FROM (v_check_in-v_expected_start))/60)::integer);
  v_early:=greatest(0,ceil(extract(epoch FROM (v_expected_end-v_check_out))/60)::integer);
  IF (v_lateness->>'enabled')::boolean THEN
   v_late:=private.round_attendance_minutes(v_late,v_lateness->>'rounding_method',NULLIF(v_lateness->>'rounding_interval_minutes','')::integer);
   IF v_late<=(v_lateness->>'grace_period_minutes')::integer THEN v_late:=0; END IF;
  ELSE v_late:=0; END IF;
  IF (v_early_rules->>'enabled')::boolean THEN
   v_early:=private.round_attendance_minutes(v_early,v_early_rules->>'rounding_method',NULLIF(v_early_rules->>'rounding_interval_minutes','')::integer);
   IF v_early<=(v_early_rules->>'threshold_minutes')::integer THEN v_early:=0; END IF;
  ELSE v_early:=0; END IF;
  v_late_total:=v_late_total+v_late;v_early_total:=v_early_total+v_early;
 END LOOP;
 IF v_late_total>0 AND v_early_total>0 THEN v_classification:='late_and_early_departure';
 ELSIF v_late_total>0 THEN v_classification:='late';
 ELSIF v_early_total>0 THEN v_classification:='early_departure';
 ELSE v_classification:='on_time'; END IF;
 v_reason:='Attendance sessions were compared with the approved effective schedule and calculation policy.';
 v_metrics:=jsonb_build_object('expected_shifts',v_expected_count,'observed_sessions',v_session_count,'lateness_minutes',v_late_total,'early_departure_minutes',v_early_total,'schedule_time_zone',v_schedule.time_zone);
 END calc_block;
 INSERT INTO public.attendance_calculation_runs(employee_id,attendance_date,source_mode,schedule_assignment_id,schedule_assignment_scope,schedule_id,schedule_policy_setting_id,calculation_rules_setting_id,operating_mode_assignment_id,source_event_ids,source_sessions,evidence_complete,classification,metrics,reason,created_by)
 VALUES(p_employee_id,p_attendance_date,p_source_mode,v_assignment_id,v_assignment_scope,v_schedule_id,v_schedule_policy_id,v_rules_id,v_mode_assignment_id,
  v_event_ids,v_sessions,p_evidence_complete,v_classification,v_metrics,v_reason,auth.uid())
 RETURNING id INTO v_run_id;
 RETURN jsonb_build_object('id',v_run_id,'classification',v_classification,'reason',v_reason,'metrics',v_metrics,'schedule_id',v_schedule_id,'schedule_assignment_id',v_assignment_id,'schedule_assignment_scope',v_assignment_scope,'rules_setting_id',v_rules_id);
END $$;
ALTER FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_calculation_event_options(p_employee_id uuid,p_attendance_date date)
RETURNS TABLE(id uuid,occurred_at timestamptz,event_kind text,device_code text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 RETURN QUERY
 SELECT e.id,e.occurred_at,e.event_kind,d.device_code
 FROM public.attendance_biometric_events e
 JOIN public.attendance_biometric_event_decisions ed ON ed.event_id=e.id AND ed.decision='accepted'
 JOIN public.attendance_biometric_devices d ON d.id=e.device_id
 WHERE e.employee_id=p_employee_id AND e.event_status='mapped'
  AND (e.occurred_at AT TIME ZONE d.timezone_name)::date=p_attendance_date
 ORDER BY e.occurred_at,e.id;
END $$;
ALTER FUNCTION public.attendance_calculation_event_options(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculation_event_options(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculation_event_options(uuid,date) TO authenticated;
) THEN
   v_classification:='needs_review';v_reason:='The approved manual register sessions are malformed or lack explicit timezone offsets.';EXIT calc_block;
  END IF;
  SELECT COALESCE(jsonb_agg(x.value ORDER BY (x.value->>'check_in_at')::timestamptz),'[]'::jsonb) INTO v_sessions FROM jsonb_array_elements(v_sessions) x(value);
 ELSE
  IF p_biometric_event_ids IS NULL OR cardinality(p_biometric_event_ids)=0 OR cardinality(p_biometric_event_ids)>128 THEN
   v_classification:='needs_review';v_reason:='Select approved biometric event references before calculation.';EXIT calc_block;
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT count(*),COALESCE(jsonb_agg(to_jsonb(id) ORDER BY rn),'[]'::jsonb)
  INTO v_event_count,v_event_ids FROM selected;
  IF v_event_count<>cardinality(p_biometric_event_ids) OR v_event_count%2<>0 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(v_event_ids) WITH ORDINALITY a(value,ord)
   WHERE a.value->>'event_kind'='unknown'
  ) THEN v_classification:='needs_review';v_reason:='Biometric event references are incomplete, unapproved, duplicated or ambiguous.';EXIT calc_block; END IF;
  WITH selected AS(
   SELECT e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_schedule.time_zone)::date IN(p_attendance_date,p_attendance_date+1)
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_sessions FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF jsonb_array_length(v_sessions)*2<>v_event_count THEN v_classification:='needs_review';v_reason:='Biometric events do not form complete ordered entry and exit pairs.';EXIT calc_block; END IF;
 END IF;
 v_session_count:=jsonb_array_length(v_sessions);
 IF v_expected_count=0 THEN
  IF v_session_count=0 THEN v_classification:='non_working_day';v_reason:='The approved employee schedule defines no shifts for this weekday.';
  ELSE v_classification:='needs_review';v_reason:='Attendance events exist on a day with no scheduled shifts.'; END IF;
  EXIT calc_block;
 END IF;
 IF v_session_count=0 THEN
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='No attendance events are present and evidence completeness has not been confirmed.';EXIT calc_block; END IF;
  IF v_absence->>'full_day_condition' IS NULL THEN v_classification:='needs_configuration';v_reason:='Full-day absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='full_day_absence';v_reason:='No valid sessions were recorded after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<v_expected_count THEN
  IF NOT p_evidence_complete THEN v_classification:='needs_review';v_reason:='Some expected shifts have no matching attendance session and evidence is incomplete.';EXIT calc_block; END IF;
  IF v_absence->>'partial_session_condition' IS NULL THEN v_classification:='needs_configuration';v_reason:='Partial-session absence conditions are not configured.';EXIT calc_block; END IF;
  v_classification:='partial_absence';v_reason:='One or more required shifts have no complete session after evidence completeness was confirmed.';EXIT calc_block;
 END IF;
 IF v_session_count<>v_expected_count THEN v_classification:='needs_review';v_reason:='The number of attendance sessions does not match the approved schedule shifts.';EXIT calc_block; END IF;
 IF jsonb_typeof(v_lateness->'enabled') IS DISTINCT FROM 'boolean' OR jsonb_typeof(v_early_rules->'enabled') IS DISTINCT FROM 'boolean' THEN
  v_classification:='needs_configuration';v_reason:='Lateness and early-departure activation must be explicitly configured.';EXIT calc_block;
 END IF;
 IF (v_lateness->>'enabled')::boolean AND (jsonb_typeof(v_lateness->'grace_period_minutes')<>'number' OR jsonb_typeof(v_lateness->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_lateness->>'rounding_method')<>'none' AND jsonb_typeof(v_lateness->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled lateness rules require a grace period and complete rounding settings.';EXIT calc_block;
 END IF;
 IF (v_early_rules->>'enabled')::boolean AND (jsonb_typeof(v_early_rules->'threshold_minutes')<>'number' OR jsonb_typeof(v_early_rules->'rounding_method') IS DISTINCT FROM 'string'
  OR (v_early_rules->>'rounding_method')<>'none' AND jsonb_typeof(v_early_rules->'rounding_interval_minutes') IS DISTINCT FROM 'number') THEN
  v_classification:='needs_configuration';v_reason:='Enabled early-departure rules require a threshold and complete rounding settings.';EXIT calc_block;
 END IF;
 FOR v_shift IN SELECT value FROM jsonb_array_elements(v_expected) LOOP
  v_index:=v_index+1;v_session:=v_sessions->(v_index-1);
  v_expected_start:=(v_shift->>'start_at')::timestamptz;v_expected_end:=(v_shift->>'end_at')::timestamptz;
  v_check_in:=(v_session->>'check_in_at')::timestamptz;v_check_out:=(v_session->>'check_out_at')::timestamptz;
  IF v_check_out<=v_check_in THEN v_classification:='needs_review';v_reason:='A session end must be after its start.';EXIT calc_block; END IF;
  IF v_check_in>=v_expected_end OR v_check_out<=v_expected_start THEN v_classification:='needs_review';v_reason:='An attendance session does not overlap its resolved scheduled shift.';EXIT calc_block; END IF;
  v_late:=greatest(0,ceil(extract(epoch FROM (v_check_in-v_expected_start))/60)::integer);
  v_early:=greatest(0,ceil(extract(epoch FROM (v_expected_end-v_check_out))/60)::integer);
  IF (v_lateness->>'enabled')::boolean THEN
   v_late:=private.round_attendance_minutes(v_late,v_lateness->>'rounding_method',NULLIF(v_lateness->>'rounding_interval_minutes','')::integer);
   IF v_late<=(v_lateness->>'grace_period_minutes')::integer THEN v_late:=0; END IF;
  ELSE v_late:=0; END IF;
  IF (v_early_rules->>'enabled')::boolean THEN
   v_early:=private.round_attendance_minutes(v_early,v_early_rules->>'rounding_method',NULLIF(v_early_rules->>'rounding_interval_minutes','')::integer);
   IF v_early<=(v_early_rules->>'threshold_minutes')::integer THEN v_early:=0; END IF;
  ELSE v_early:=0; END IF;
  v_late_total:=v_late_total+v_late;v_early_total:=v_early_total+v_early;
 END LOOP;
 IF v_late_total>0 AND v_early_total>0 THEN v_classification:='late_and_early_departure';
 ELSIF v_late_total>0 THEN v_classification:='late';
 ELSIF v_early_total>0 THEN v_classification:='early_departure';
 ELSE v_classification:='on_time'; END IF;
 v_reason:='Attendance sessions were compared with the approved effective schedule and calculation policy.';
 v_metrics:=jsonb_build_object('expected_shifts',v_expected_count,'observed_sessions',v_session_count,'lateness_minutes',v_late_total,'early_departure_minutes',v_early_total,'schedule_time_zone',v_schedule.time_zone);
 END calc_block;
 INSERT INTO public.attendance_calculation_runs(employee_id,attendance_date,source_mode,schedule_assignment_id,schedule_assignment_scope,schedule_id,schedule_policy_setting_id,calculation_rules_setting_id,operating_mode_assignment_id,source_event_ids,source_sessions,evidence_complete,classification,metrics,reason,created_by)
 VALUES(p_employee_id,p_attendance_date,p_source_mode,v_assignment_id,v_assignment_scope,v_schedule_id,v_schedule_policy_id,v_rules_id,v_mode_assignment_id,
  v_event_ids,v_sessions,p_evidence_complete,v_classification,v_metrics,v_reason,auth.uid())
 RETURNING id INTO v_run_id;
 RETURN jsonb_build_object('id',v_run_id,'classification',v_classification,'reason',v_reason,'metrics',v_metrics,'schedule_id',v_schedule_id,'schedule_assignment_id',v_assignment_id,'schedule_assignment_scope',v_assignment_scope,'rules_setting_id',v_rules_id);
END $$;
ALTER FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_calculation_event_options(p_employee_id uuid,p_attendance_date date)
RETURNS TABLE(id uuid,occurred_at timestamptz,event_kind text,device_code text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 RETURN QUERY
 SELECT e.id,e.occurred_at,e.event_kind,d.device_code
 FROM public.attendance_biometric_events e
 JOIN public.attendance_biometric_event_decisions ed ON ed.event_id=e.id AND ed.decision='accepted'
 JOIN public.attendance_biometric_devices d ON d.id=e.device_id
 WHERE e.employee_id=p_employee_id AND e.event_status='mapped'
  AND (e.occurred_at AT TIME ZONE d.timezone_name)::date=p_attendance_date
 ORDER BY e.occurred_at,e.id;
END $$;
ALTER FUNCTION public.attendance_calculation_event_options(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculation_event_options(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculation_event_options(uuid,date) TO authenticated;
