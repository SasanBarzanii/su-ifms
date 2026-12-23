-- Incomplete biometric evidence must never create a payroll deduction.
ALTER TABLE public.attendance_calculation_runs DROP CONSTRAINT attendance_calculation_runs_classification_check;
ALTER TABLE public.attendance_calculation_runs ADD CONSTRAINT attendance_calculation_runs_classification_check
 CHECK(classification IN('on_time','late','early_departure','late_and_early_departure','partial_absence','full_day_absence',
  'holiday_exempt','approved_leave_exempt','non_working_day','not_assigned','ambiguous_schedule','mode_not_configured',
  'mode_mismatch','rules_not_configured','needs_review','needs_configuration','ambiguous_calendar','partial_leave_requires_review','unclassified'));

-- A workday is measured in the approved schedule timezone, not the device timezone.
-- Only an actual overnight shift extends the window into the next morning.
CREATE FUNCTION private.attendance_biometric_evidence_window(p_schedule uuid,p_day date)
RETURNS tstzrange LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT tstzrange(
  p_day::timestamp AT TIME ZONE s.time_zone,
  (COALESCE(p_day+1+overnight.end_time,(p_day+1)::timestamp)) AT TIME ZONE s.time_zone,
  CASE WHEN overnight.end_time IS NULL THEN '[)' ELSE '[]' END)
 FROM public.attendance_work_schedules s
 CROSS JOIN LATERAL (
  SELECT max((sh.value->>'end_time')::time) AS end_time
  FROM jsonb_array_elements(s.weekly_pattern) weekday(value)
  CROSS JOIN LATERAL jsonb_array_elements(weekday.value->'shifts') sh(value)
  WHERE (weekday.value->>'weekday')::int=extract(isodow FROM p_day)::int
   AND sh.value->>'end_day_offset'='1'
 ) overnight
 WHERE s.id=p_schedule
$$;
REVOKE ALL ON FUNCTION private.attendance_biometric_evidence_window(uuid,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_evidence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_record public.attendance_effective_daily_records%ROWTYPE;
 v_policy jsonb;
 v_status jsonb;
 v_timezone text; v_window tstzrange;
 v_event_count integer;
 v_distinct_event_count integer;
 v_expected_sessions jsonb;
 v_expected_shift_count integer;
BEGIN
 -- Bind the correction identity and verify evidence while holding the approval lock.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||NEW.employee_id::text,0));
 NEW.created_at:=clock_timestamp();
 SELECT * INTO v_record FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date
  ORDER BY r.version DESC LIMIT 1;
 NEW.source_correction_id:=v_record.latest_correction_id;
 IF NEW.source_mode='biometric' AND NEW.source_correction_id IS NOT NULL THEN
  -- Raw biometric pairs are not approved corrected register evidence. Until that evidence has
  -- a compatible approved calculation, this day must remain in review, never as a deduction.
  NEW.classification:='needs_review';
  NEW.reason:='Approved corrected register evidence requires review before biometric financial processing.';
  NEW.metrics:=COALESCE(NEW.metrics,'{}'::jsonb)||jsonb_build_object('reason_code','corrected_biometric_evidence');
 END IF;
 IF NEW.source_mode='manual' THEN
  IF jsonb_array_length(NEW.source_event_ids)>0 THEN
   RAISE EXCEPTION 'Manual calculations cannot include biometric event references.';
  END IF;
  IF v_record.id IS NULL THEN
   RAISE EXCEPTION 'Manual calculations require an approved Attendance Register record for this employee and date.';
  END IF;
  IF NEW.source_sessions IS DISTINCT FROM v_record.sessions THEN
   RAISE EXCEPTION 'Manual calculation sessions must exactly match the approved effective Attendance Register record.';
  END IF;
  NEW.source_record_id:=v_record.id;
  SELECT s.value_text::jsonb INTO v_policy
  FROM public.attendance_daily_records r
  JOIN public.institutional_policy_settings s ON s.id=r.policy_setting_id
  WHERE r.id=v_record.id AND s.setting_key='attendance.options';
  SELECT value INTO v_status FROM jsonb_array_elements(v_policy->'attendance_statuses')
  WHERE value->>'value'=v_record.attendance_status;
  SELECT count(*) INTO v_expected_shift_count
  FROM public.attendance_work_schedules w
  CROSS JOIN LATERAL jsonb_array_elements(w.weekly_pattern) day(value)
  CROSS JOIN LATERAL jsonb_array_elements(day.value->'shifts') shift(value)
  WHERE w.id=NEW.schedule_id AND (day.value->>'weekday')::integer=extract(isodow FROM NEW.attendance_date)::integer;
  IF NEW.classification='full_day_absence' THEN
   IF v_expected_shift_count=0 THEN
    NEW.classification:='non_working_day';
    NEW.reason:='The approved employee schedule defines no shifts for this date; absence is not applicable.';
   ELSIF v_status->>'classification' IS DISTINCT FROM 'full_day_absence' OR jsonb_array_length(v_record.sessions)>0 THEN
    RAISE EXCEPTION 'Full-day absence requires an approved full-day absence status and no recorded sessions.';
   END IF;
  ELSIF NEW.classification='partial_absence' THEN
   IF v_expected_shift_count=0 THEN
    NEW.classification:='non_working_day';
    NEW.reason:='The approved employee schedule defines no shifts for this date; absence is not applicable.';
   ELSIF v_status->>'classification' IS DISTINCT FROM 'partial_absence'
    OR jsonb_array_length(v_record.sessions)=0
    OR jsonb_array_length(v_record.sessions)>=v_expected_shift_count
    OR NOT NEW.evidence_complete THEN
    RAISE EXCEPTION 'Partial absence requires an approved partial-absence status, fewer sessions than scheduled shifts and confirmed evidence.';
   END IF;
  ELSIF NEW.classification IN('holiday_exempt','approved_leave_exempt','non_working_day','needs_review','needs_configuration','rules_not_configured','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','ambiguous_calendar','partial_leave_requires_review') THEN
   NULL;
  ELSIF v_status->>'classification' IN('full_day_absence','partial_absence') THEN
   RAISE EXCEPTION 'The calculation classification does not match the approved manual Attendance Register status.';
  END IF;
 ELSIF NEW.source_mode='biometric' THEN
  IF NEW.source_record_id IS NOT NULL THEN RAISE EXCEPTION 'Biometric calculations cannot reference a manual Attendance Register record.'; END IF;
  SELECT w.time_zone INTO v_timezone
  FROM public.attendance_work_schedules w
  JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=w.id AND d.decision='approved'
  WHERE w.id=NEW.schedule_id;
  IF v_timezone IS NULL AND NOT (NEW.classification IN('not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','needs_review')
       AND jsonb_array_length(NEW.source_event_ids)=0 AND jsonb_array_length(NEW.source_sessions)=0) THEN
   RAISE EXCEPTION 'Biometric calculations require an approved schedule timezone.';
  END IF;
  v_window:=private.attendance_biometric_evidence_window(NEW.schedule_id,NEW.attendance_date);
  SELECT count(*),count(DISTINCT e.id) INTO v_event_count,v_distinct_event_count
  FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
  JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
  JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
  WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
   AND e.occurred_at <@ v_window;
  IF v_event_count<>jsonb_array_length(NEW.source_event_ids) OR v_distinct_event_count<>v_event_count THEN
   RAISE EXCEPTION 'Every biometric source event must be unique, accepted, mapped to this employee and within the scheduled work-date window.';
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
   JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
    AND e.occurred_at <@ v_window
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_expected_sessions
  FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF v_expected_sessions IS DISTINCT FROM NEW.source_sessions THEN
   RAISE EXCEPTION 'Biometric calculation sessions must exactly match the selected accepted entry/exit event pairs.';
  END IF;
  IF NEW.classification='full_day_absence' AND NOT NEW.evidence_complete THEN
   RAISE EXCEPTION 'Biometric full-day absence requires an explicit evidence-completeness confirmation.';
  END IF;
  IF NEW.classification='partial_absence' AND NOT NEW.evidence_complete THEN
   RAISE EXCEPTION 'Biometric partial absence requires an explicit evidence-completeness confirmation.';
  END IF;
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.attendance_calculation_event_options(p_employee_id uuid,p_attendance_date date)
RETURNS TABLE(id uuid,occurred_at timestamptz,event_kind text,device_code text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mode jsonb; v_schedule_resolution jsonb; v_schedule_timezone text; v_schedule_id uuid; v_window tstzrange;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 v_mode:=public.attendance_effective_operating_mode(p_employee_id,p_attendance_date);
 IF v_mode->>'status'<>'configured' OR v_mode->>'operating_mode'<>'biometric' THEN RETURN; END IF;
 v_schedule_resolution:=public.attendance_resolved_schedule(p_employee_id,p_attendance_date);
 IF v_schedule_resolution->>'status'<>'assigned' THEN RETURN; END IF;
 SELECT s.time_zone,s.id INTO v_schedule_timezone,v_schedule_id FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=(v_schedule_resolution->>'schedule_id')::uuid;
 IF v_schedule_timezone IS NULL THEN RETURN; END IF;
 v_window:=private.attendance_biometric_evidence_window(v_schedule_id,p_attendance_date);
 RETURN QUERY
 SELECT e.id,e.occurred_at,e.event_kind,d.device_code
 FROM public.attendance_biometric_events e
 JOIN public.attendance_biometric_event_decisions ed ON ed.event_id=e.id AND ed.decision='accepted'
 JOIN public.attendance_biometric_devices d ON d.id=e.device_id
 WHERE e.employee_id=p_employee_id AND e.event_status='mapped'
  AND e.occurred_at>=lower(v_window) AND e.occurred_at<=upper(v_window) AND e.occurred_at <@ v_window
 ORDER BY e.occurred_at,e.id;
END $$;

CREATE OR REPLACE FUNCTION private.attendance_record_reason_code()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 NEW.metrics:=COALESCE(NEW.metrics,'{}'::jsonb)||jsonb_build_object('reason_code',CASE NEW.reason
  WHEN 'Attendance calculation requires review.' THEN 'review_required'
  WHEN 'No approved operating mode is configured for this employee and date.' THEN 'mode_not_configured'
  WHEN 'Calculation source does not match the approved employee operating mode.' THEN 'mode_mismatch'
  WHEN 'Employee is not employed on the requested date.' THEN 'employee_not_employed'
  WHEN 'No approved effective schedule assignment resolves for this employee and date.' THEN 'schedule_not_assigned'
  WHEN 'More than one approved schedule assignment matches at the same precedence.' THEN 'ambiguous_schedule'
  WHEN 'The resolved work schedule is no longer approved.' THEN 'schedule_no_longer_approved'
  WHEN 'More than one approved operating mode matches at the same precedence.' THEN 'ambiguous_mode'
  WHEN 'No approved Attendance calculation rules cover this date.' THEN 'rules_not_configured'
  WHEN 'More than one approved holiday calendar applies to this employee and date.' THEN 'holiday_calendar_conflict'
  WHEN 'Holiday exemption behavior is not configured.' THEN 'holiday_exemption_unconfigured'
  WHEN 'An approved assigned holiday calendar entry covers this date.' THEN 'holiday_exempt'
  WHEN 'Multiple approved leave requests overlap this attendance date.' THEN 'leave_overlap'
  WHEN 'Approved leave exists, but its full-day attendance exemption mapping is not configured.' THEN 'leave_mapping_missing'
  WHEN 'An approved full-day leave request matches the configured leave measurement.' THEN 'full_day_leave'
  WHEN 'Approved leave does not match the configured full-day measurement exactly.' THEN 'partial_leave'
  WHEN 'One or more manual sessions are malformed or lack explicit timezone offsets.' THEN 'invalid_manual_sessions'
  WHEN 'Select approved biometric event references before calculation.' THEN 'biometric_events_required'
  WHEN 'Biometric event references are incomplete, unapproved, duplicated or ambiguous.' THEN 'biometric_event_conflict'
  WHEN 'Biometric events do not form complete ordered entry and exit pairs.' THEN 'biometric_pair_missing'
  WHEN 'The approved employee schedule defines no shifts for this date; absence is not applicable.' THEN 'non_working_day'
  WHEN 'Attendance events exist on a day with no scheduled shifts.' THEN 'events_on_non_workday'
  WHEN 'No attendance events are present and evidence completeness has not been confirmed.' THEN 'no_events_incomplete'
  WHEN 'Full-day absence conditions are not configured.' THEN 'full_day_rule_unconfigured'
  WHEN 'No valid sessions were recorded after evidence completeness was confirmed.' THEN 'full_day_absence'
  WHEN 'Some expected shifts have no matching attendance session and evidence is incomplete.' THEN 'unmatched_incomplete'
  WHEN 'Partial-session absence conditions are not configured.' THEN 'partial_rule_unconfigured'
  WHEN 'One or more required shifts have no complete session after evidence completeness was confirmed.' THEN 'partial_absence'
  WHEN 'The number of attendance sessions does not match the approved schedule shifts.' THEN 'session_count_mismatch'
  WHEN 'Lateness and early-departure activation must be explicitly configured.' THEN 'timing_rule_unconfigured'
  WHEN 'Enabled lateness rules require a grace period and complete rounding settings.' THEN 'late_settings_incomplete'
  WHEN 'Enabled early-departure rules require a threshold and complete rounding settings.' THEN 'early_settings_incomplete'
  WHEN 'A session end must be after its start.' THEN 'session_time_order'
  WHEN 'An attendance session does not overlap its resolved scheduled shift.' THEN 'session_outside_shift'
  WHEN 'Attendance sessions were compared with the approved effective schedule and calculation policy.' THEN 'schedule_comparison'
  WHEN 'Approved corrected register evidence requires review before biometric financial processing.' THEN 'corrected_biometric_evidence'
  WHEN 'The approved employee schedule defines no shifts for this weekday.' THEN 'non_working_day'
  WHEN 'Operating mode is not configured.' THEN 'mode_not_configured'
  WHEN 'Schedule assignment is ambiguous.' THEN 'ambiguous_schedule'
  WHEN 'Biometric punches are incomplete; the approved policy leaves this day unclassified.' THEN 'missing_punch_unclassified'
  WHEN 'No approved action is configured for incomplete biometric punches.' THEN 'missing_punch_policy_required'
  ELSE 'review_required' END);
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.attendance_calculate_day(
 p_employee_id uuid,p_attendance_date date,p_source_mode text,
 p_sessions jsonb DEFAULT '[]'::jsonb,p_biometric_event_ids uuid[] DEFAULT ARRAY[]::uuid[],
 p_evidence_complete boolean DEFAULT false
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_mode jsonb; v_schedule_resolution jsonb; v_rules_context jsonb; v_rules jsonb;
 v_schedule public.attendance_work_schedules%ROWTYPE; v_run_id uuid;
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
 v_check_in timestamptz; v_check_out timestamptz; v_window tstzrange; v_break integer; v_metrics jsonb:='{}'::jsonb;
BEGIN
 <<calc_block>>
 BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance calculation and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL OR p_source_mode IS NULL OR p_source_mode NOT IN('manual','biometric') THEN RAISE EXCEPTION 'Employee, date and source mode are required.'; END IF;
 IF p_evidence_complete AND NOT public.has_permission('attendance','confirm_evidence') THEN RAISE EXCEPTION 'Evidence completeness confirmation permission is required.' USING ERRCODE='42501'; END IF;
 IF p_source_mode='manual' AND (p_biometric_event_ids IS NOT NULL AND cardinality(p_biometric_event_ids)>0) THEN RAISE EXCEPTION 'Manual calculations cannot include biometric event references.'; END IF;
 IF p_source_mode='biometric' AND (p_sessions IS NOT NULL AND jsonb_array_length(COALESCE(p_sessions,'[]'::jsonb))>0) THEN RAISE EXCEPTION 'Biometric calculations must use approved biometric event references.'; END IF;
 IF jsonb_typeof(v_sessions)<>'array' OR jsonb_array_length(v_sessions)>64 THEN RAISE EXCEPTION 'Attendance sessions must be a JSON array within the supported bound.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p_employee_id::text,0));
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
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_sessions) x(value)
   WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'object' OR NOT(x.value ?& ARRAY['check_in_at','check_out_at'])
    OR (x.value-ARRAY['check_in_at','check_out_at'])<>'{}'::jsonb
    OR COALESCE(x.value->>'check_in_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})$'
    OR COALESCE(x.value->>'check_out_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})$') THEN
   v_classification:='needs_review';v_reason:='One or more manual sessions are malformed or lack explicit timezone offsets.';EXIT calc_block;
  END IF;
  SELECT COALESCE(jsonb_agg(x.value ORDER BY (x.value->>'check_in_at')::timestamptz),'[]'::jsonb) INTO v_sessions FROM jsonb_array_elements(v_sessions) x(value);
 ELSE
  v_window:=private.attendance_biometric_evidence_window(v_schedule_id,p_attendance_date);
  IF COALESCE(cardinality(p_biometric_event_ids),0)<=128 THEN
   WITH selected AS (
    SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
    FROM public.attendance_biometric_events e
    JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
    WHERE e.id=ANY(p_biometric_event_ids) AND e.employee_id=p_employee_id AND e.event_status='mapped'
      AND e.occurred_at <@ v_window
   )
   SELECT count(*),COALESCE(jsonb_agg(to_jsonb(id) ORDER BY rn),'[]'::jsonb)
   INTO v_event_count,v_event_ids FROM selected;
  END IF;
  IF v_event_count IS DISTINCT FROM COALESCE(cardinality(p_biometric_event_ids),0) THEN
   v_event_ids:='[]'::jsonb;
   v_classification:='needs_review';v_reason:='Biometric event references are incomplete, unapproved, duplicated or ambiguous.';EXIT calc_block;
  END IF;
  WITH selected AS (
   SELECT e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM public.attendance_biometric_events e
   WHERE e.id IN(SELECT jsonb_array_elements_text(v_event_ids)::uuid)
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_sessions FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF (jsonb_array_length(v_sessions)<v_expected_count) OR jsonb_array_length(v_sessions)*2<>v_event_count THEN
   v_classification:=CASE v_absence->>'missing_punch_action'
     WHEN 'do_not_classify' THEN 'unclassified'
     WHEN 'needs_review' THEN 'needs_review' ELSE 'needs_configuration' END;
   v_reason:=CASE v_classification
     WHEN 'unclassified' THEN 'Biometric punches are incomplete; the approved policy leaves this day unclassified.'
     WHEN 'needs_review' THEN 'Biometric events do not form complete ordered entry and exit pairs.'
     ELSE 'No approved action is configured for incomplete biometric punches.' END;
   EXIT calc_block;
  END IF;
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
 RETURNING id,classification,metrics,reason INTO v_run_id,v_classification,v_metrics,v_reason;
 RETURN jsonb_build_object('id',v_run_id,'classification',v_classification,'reason',v_reason,'metrics',v_metrics,'schedule_id',v_schedule_id,'schedule_assignment_id',v_assignment_id,'schedule_assignment_scope',v_assignment_scope,'rules_setting_id',v_rules_id);
END $$;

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
 IF NEW.decision='approved' AND v_run.classification IN('not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','needs_review','needs_configuration','ambiguous_calendar','partial_leave_requires_review','unclassified') THEN
  RAISE EXCEPTION 'A calculation requiring configuration or review cannot be approved.';
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.attendance_aggregate_financial_impact_period(p_employee_id uuid,p_period_start date,p_period_end date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_employee public.hr_employees%ROWTYPE; v_day date; v_schedule jsonb; v_mode jsonb; v_schedule_id uuid; v_shifts integer;
 v_run public.attendance_calculation_runs%ROWTYPE; v_decision text; v_expected_events integer; v_custom_events integer; v_pending_custom_events integer; v_actual_impacts integer;
 v_status text:='calculated'; v_reasons text[]:=ARRAY[]::text[]; v_impact_count integer; v_bad_impacts integer; v_unapproved_impacts integer;
 v_currency_count integer; v_currency varchar(3); v_total numeric; v_impact_ids uuid[]:=ARRAY[]::uuid[]; v_run_ids uuid[]:=ARRAY[]::uuid[];
 v_breakdown jsonb:='{}'::jsonb; v_version integer; v_supersedes uuid; v_period_id uuid; v_period_days integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','aggregate_financial_impact_periods')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial period aggregation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start THEN
  RAISE EXCEPTION 'A valid employee and pay-period date range are required.';
 END IF;
 v_period_days:=p_period_end-p_period_start+1;
 IF v_period_days>366 THEN RAISE EXCEPTION 'A financial impact period cannot exceed 366 days.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'The employee is not available in the HR register.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p_employee_id::text,0));
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.employee_id=p_employee_id AND daterange(p.period_start,p.period_end,'[]')&&daterange(p_period_start,p_period_end,'[]')
   AND (p.period_start<>p_period_start OR p.period_end<>p_period_end)
 ) THEN RAISE EXCEPTION 'This employee already has an overlapping financial impact period.'; END IF;
 FOR v_day IN SELECT generate_series(p_period_start,p_period_end,interval '1 day')::date LOOP
  IF v_day<v_employee.appointment_date OR (v_employee.separation_date IS NOT NULL AND v_day>v_employee.separation_date) THEN CONTINUE; END IF;
  v_schedule:=public.attendance_resolved_schedule(p_employee_id,v_day);
  IF v_schedule->>'status'<>'assigned' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved schedule is assigned on '||v_day::text||'.');CONTINUE;
  END IF;
  v_schedule_id:=(v_schedule->>'schedule_id')::uuid;
  SELECT count(*) INTO v_shifts FROM public.attendance_work_schedules s
  CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
  CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
  WHERE s.id=v_schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_day)::integer;
  IF v_shifts=0 THEN CONTINUE; END IF;
  v_mode:=public.attendance_effective_operating_mode(p_employee_id,v_day);
  IF v_mode->>'status'<>'configured' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved operating mode is configured on '||v_day::text||'.');CONTINUE;
  END IF;
  SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
  WHERE r.employee_id=p_employee_id AND r.attendance_date=v_day
  ORDER BY r.created_at DESC,r.id DESC LIMIT 1;
  IF NOT FOUND THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'No daily Attendance calculation exists for scheduled work date '||v_day::text||'; absence is not inferred.');CONTINUE;
  END IF;
  SELECT d.decision INTO v_decision FROM public.attendance_calculation_decisions d WHERE d.calculation_run_id=v_run.id;
  IF v_decision IS DISTINCT FROM 'approved' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The latest daily Attendance calculation is not approved for '||v_day::text||'.');CONTINUE;
  END IF;
  IF v_run.schedule_id IS DISTINCT FROM v_schedule_id
   OR v_run.schedule_assignment_id IS DISTINCT FROM (v_schedule->>'assignment_id')::uuid
   OR v_run.operating_mode_assignment_id IS DISTINCT FROM (v_mode->>'assignment_id')::uuid
   OR v_run.source_mode IS DISTINCT FROM v_mode->>'operating_mode' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The approved daily calculation no longer matches the effective schedule or operating mode on '||v_day::text||'.');CONTINUE;
  END IF;
  IF NOT private.attendance_run_evidence_is_current(v_run) THEN
   v_status:='needs_review';
   v_reasons:=array_append(v_reasons,'Approved register evidence has changed on '||v_day::text||'. Recalculate and independently approve the day.');CONTINUE;
  END IF;
  v_run_ids:=array_append(v_run_ids,v_run.id);
  IF v_run.classification IN('needs_review','needs_configuration','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','ambiguous_calendar','partial_leave_requires_review','unclassified') THEN
   v_status:=CASE WHEN v_run.classification='needs_configuration' OR v_run.classification='not_assigned' OR v_run.classification='ambiguous_schedule' OR v_run.classification='mode_not_configured' OR v_run.classification='rules_not_configured' OR v_run.classification='ambiguous_calendar' THEN 'needs_configuration' ELSE CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END END;
   v_reasons:=array_append(v_reasons,'The daily Attendance calculation requires review or configuration on '||v_day::text||'.');CONTINUE;
  END IF;
  v_expected_events:=CASE v_run.classification WHEN 'full_day_absence' THEN 1 WHEN 'partial_absence' THEN 1 WHEN 'late' THEN 1 WHEN 'early_departure' THEN 1 WHEN 'late_and_early_departure' THEN 2 ELSE 0 END;
  SELECT count(*) FILTER(WHERE d.decision='approved'),count(*) FILTER(WHERE d.decision IS NULL)
  INTO v_custom_events,v_pending_custom_events
  FROM public.attendance_financial_other_events e
  LEFT JOIN public.attendance_financial_other_event_decisions d ON d.other_event_id=e.id
  WHERE e.calculation_run_id=v_run.id;
  IF v_pending_custom_events>0 THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'One or more additional attendance events are awaiting independent approval on '||v_day::text||'.');
  END IF;
  v_expected_events:=v_expected_events+v_custom_events;
  SELECT count(*) INTO v_actual_impacts FROM public.attendance_financial_impacts i WHERE i.calculation_run_id=v_run.id;
  IF v_actual_impacts<v_expected_events THEN
   v_status:='needs_configuration';
   v_reasons:=array_append(v_reasons,'One or more attendance financial events have no calculated policy impact for '||v_day::text||'.');
  ELSIF v_actual_impacts>v_expected_events THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'Unexpected or superseded financial impacts exist for '||v_day::text||'; the period cannot include them automatically.');
  END IF;
 END LOOP;
 SELECT count(*),count(*) FILTER(WHERE i.impact_status<>'calculated' OR i.proposed_amount IS NULL OR i.currency_code IS NULL),
  count(*) FILTER(WHERE d.decision IS DISTINCT FROM 'approved'),
  count(DISTINCT i.currency_code),min(i.currency_code),sum(i.proposed_amount),
  COALESCE(array_agg(i.id ORDER BY i.attendance_date,i.event_type),'{}'::uuid[]),
  COALESCE(jsonb_agg(jsonb_build_object('impact_id',i.id,'calculation_run_id',i.calculation_run_id,'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,'impact_status',i.impact_status,'policy_version_id',i.policy_version_id,'rule_snapshot',i.rule_snapshot,'decision',d.decision) ORDER BY i.attendance_date,i.event_type),'[]'::jsonb)
 INTO v_impact_count,v_bad_impacts,v_unapproved_impacts,v_currency_count,v_currency,v_total,v_impact_ids,v_breakdown
 FROM public.attendance_financial_impacts i
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id
 WHERE i.calculation_run_id=ANY(v_run_ids);
 IF v_bad_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_configuration' END;
  v_reasons:=array_append(v_reasons,'One or more financial event impacts are incomplete or awaiting policy configuration.');
 END IF;
 IF v_unapproved_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
  v_reasons:=array_append(v_reasons,'Every daily financial impact must be independently approved before period aggregation.');
 END IF;
 IF v_currency_count>1 THEN
  v_status:='needs_review';v_reasons:=array_append(v_reasons,'Financial impacts use more than one currency; conversion must be explicitly configured before aggregation.');
 END IF;
 IF v_impact_count=0 AND v_status='calculated' THEN v_status:='no_impact'; END IF;
 IF v_status<>'calculated' THEN v_total:=NULL; END IF;
 IF v_currency_count<>1 THEN v_currency:=NULL; END IF;
 SELECT COALESCE(max(version),0)+1 INTO v_version FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end;
 SELECT id INTO v_supersedes FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end ORDER BY version DESC LIMIT 1;
 INSERT INTO public.attendance_financial_impact_periods(employee_id,period_start,period_end,version,supersedes_id,period_status,total_amount,currency_code,impact_ids,calculation_run_ids,breakdown,reason,created_by,source_correction_ids)
 VALUES(p_employee_id,p_period_start,p_period_end,v_version,v_supersedes,v_status,v_total,v_currency,v_impact_ids,v_run_ids,jsonb_build_object('items',v_breakdown),
  CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END,auth.uid(),private.attendance_corrections_in_period(p_employee_id,p_period_start,p_period_end))
 RETURNING id INTO v_period_id;
 RETURN jsonb_build_object('id',v_period_id,'period_status',v_status,'total_amount',v_total,'currency_code',v_currency,'version',v_version,'reason',CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END);
END $$;
