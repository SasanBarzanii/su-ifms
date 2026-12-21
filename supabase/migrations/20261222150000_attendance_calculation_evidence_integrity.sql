-- Bind manual calculations to approved Attendance Register records and verify biometric evidence server-side.
ALTER TABLE public.attendance_calculation_runs
 ADD COLUMN source_record_id uuid REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT;

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_evidence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_record public.attendance_effective_daily_records%ROWTYPE;
 v_policy jsonb;
 v_status jsonb;
 v_timezone text;
 v_event_count integer;
 v_distinct_event_count integer;
 v_expected_sessions jsonb;
 v_expected_shift_count integer;
BEGIN
 IF NEW.source_mode='manual' THEN
  IF jsonb_array_length(NEW.source_event_ids)>0 THEN
   RAISE EXCEPTION 'Manual calculations cannot include biometric event references.';
  END IF;
  SELECT * INTO v_record FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date
  ORDER BY r.version DESC LIMIT 1;
  IF NOT FOUND THEN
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
  IF v_timezone IS NULL THEN RAISE EXCEPTION 'Biometric calculations require an approved schedule timezone.'; END IF;
  SELECT count(*),count(DISTINCT e.id) INTO v_event_count,v_distinct_event_count
  FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
  JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
  JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
  WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
   AND (e.occurred_at AT TIME ZONE v_timezone)::date IN(NEW.attendance_date,NEW.attendance_date+1);
  IF v_event_count<>jsonb_array_length(NEW.source_event_ids) OR v_distinct_event_count<>v_event_count THEN
   RAISE EXCEPTION 'Every biometric source event must be unique, accepted, mapped to this employee and within the scheduled work-date window.';
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
   JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_timezone)::date IN(NEW.attendance_date,NEW.attendance_date+1)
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
ALTER FUNCTION private.validate_attendance_calculation_evidence() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calculation_evidence() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calculation_evidence_validate
 BEFORE INSERT ON public.attendance_calculation_runs
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calculation_evidence();

-- Return accepted biometric events in the employee's approved schedule timezone, not the device timezone.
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
