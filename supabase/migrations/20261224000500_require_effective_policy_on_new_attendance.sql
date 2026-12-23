-- A caller supplying a policy ID on a new attendance record must use the
-- operative version; historical correction references remain pinned.

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_record()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy jsonb; v_next_version integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','record') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to record attendance.' USING ERRCODE='42501';
 END IF;
 IF NEW.policy_setting_id IS DISTINCT FROM (SELECT p.id FROM private.effective_institutional_policy('attendance.options',NEW.attendance_date) p) THEN
  RAISE EXCEPTION 'An approved Attendance policy version covering the attendance date is required.' USING ERRCODE='23514';
 END IF;
 PERFORM private.validate_attendance_daily_payload(NEW.employee_id,NEW.attendance_date,NEW.schedule_assignment_id,NEW.attendance_status,NEW.sessions,NEW.policy_setting_id);
 SELECT COALESCE(max(r.version),0)+1 INTO v_next_version FROM public.attendance_daily_records r
 WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date;
 NEW.version:=v_next_version;
 IF EXISTS(
  SELECT 1 FROM public.attendance_daily_records r
  WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date
   AND (NOT r.approval_required OR NOT EXISTS(
    SELECT 1 FROM public.attendance_daily_record_decisions d WHERE d.record_id=r.id
   ) OR EXISTS(SELECT 1 FROM public.attendance_daily_record_decisions d WHERE d.record_id=r.id AND d.decision='approved'))
 ) THEN
  RAISE EXCEPTION 'An effective or pending attendance record already exists for this employee and date.';
 END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=NEW.policy_setting_id;
 NEW.approval_required:=(v_policy->>'attendance_approval_required')::boolean;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_work_schedule()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy jsonb; v_weekday jsonb; v_shift jsonb; v_seen integer[]:=ARRAY[]::integer[];
 v_day integer; v_start time; v_end time; v_offset integer; v_count integer; v_next_version integer; v_duration integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_schedules') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create work schedules.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.schedule_code,0));
 SELECT COALESCE(max(w.version),0)+1 INTO v_next_version FROM public.attendance_work_schedules w WHERE w.schedule_code=NEW.schedule_code;
 NEW.version:=v_next_version;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedules w WHERE w.schedule_code=NEW.schedule_code
  AND w.effective_from=NEW.effective_from
  AND w.effective_to IS NOT DISTINCT FROM NEW.effective_to
  AND NOT EXISTS(SELECT 1 FROM public.attendance_work_schedule_decisions d WHERE d.schedule_id=w.id AND d.decision='rejected')) THEN
  RAISE EXCEPTION 'A schedule version with the same code and exact effective period already exists.';
 END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=NEW.policy_setting_id AND s.setting_key='attendance.options'
   AND s.id=(SELECT p.id FROM private.institutional_policy_for_period('attendance.options',NEW.effective_from,NEW.effective_to) p)
  AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=NEW.effective_from
  AND ((NEW.effective_to IS NULL AND s.effective_to IS NULL) OR (NEW.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=NEW.effective_to)))
 ORDER BY s.version DESC LIMIT 1;
 IF v_policy IS NULL THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the schedule effective dates.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'schedule_types') x WHERE x->>'value'=NEW.schedule_type)
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'time_zones') x WHERE x->>'value'=NEW.time_zone) THEN
  RAISE EXCEPTION 'Schedule type and time zone must match the approved Attendance policy.';
 END IF;
 IF jsonb_typeof(NEW.weekly_pattern)<>'array' OR jsonb_array_length(NEW.weekly_pattern)<>7 THEN
  RAISE EXCEPTION 'A schedule must explicitly describe all seven weekdays.';
 END IF;
 FOR v_weekday IN SELECT value FROM jsonb_array_elements(NEW.weekly_pattern) LOOP
  IF jsonb_typeof(v_weekday) IS DISTINCT FROM 'object' OR COALESCE(v_weekday->>'weekday','') !~ '^[1-7]$'
   OR jsonb_typeof(v_weekday->'shifts') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Each weekday requires an ISO weekday number and a shifts array.';
  END IF;
  v_day:=(v_weekday->>'weekday')::integer;
  IF v_day=ANY(v_seen) THEN RAISE EXCEPTION 'Each weekday may appear only once.'; END IF;
  v_seen:=array_append(v_seen,v_day);
  v_count:=jsonb_array_length(v_weekday->'shifts');
  IF v_count>1 AND v_policy->'allow_split_shifts' IS DISTINCT FROM 'true'::jsonb THEN
   RAISE EXCEPTION 'Split shifts require an explicit approved Attendance policy setting.';
  END IF;
  FOR v_shift IN SELECT value FROM jsonb_array_elements(v_weekday->'shifts') LOOP
   IF jsonb_typeof(v_shift) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Each shift must be a JSON object.';
   END IF;
   IF COALESCE(v_shift->>'start_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid start_time.';
   END IF;
   IF COALESCE(v_shift->>'end_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid end_time.';
   END IF;
   IF COALESCE(v_shift->>'end_day_offset','') NOT IN('0','1') THEN
    RAISE EXCEPTION 'Each shift requires end_day_offset 0 or 1.';
   END IF;
   IF NULLIF(btrim(v_shift->>'shift_type'),'') IS NULL THEN
    RAISE EXCEPTION 'Each shift requires a configured shift_type.';
   END IF;
   IF NOT(v_shift ? 'break_minutes') THEN
    RAISE EXCEPTION 'Each shift requires an explicit break_minutes value or null.';
   END IF;
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'shift_types') x WHERE x->>'value'=v_shift->>'shift_type') THEN
    RAISE EXCEPTION 'Each shift type must match the approved Attendance policy.';
   END IF;
   v_start:=(v_shift->>'start_time')::time;
   v_end:=(v_shift->>'end_time')::time;
   v_offset:=(v_shift->>'end_day_offset')::integer;
   v_duration:=((extract(epoch FROM v_end)-extract(epoch FROM v_start))/60)::integer+(v_offset*1440);
   IF (v_offset=0 AND v_end<=v_start) OR (v_offset=1 AND v_end>v_start) THEN
    RAISE EXCEPTION 'Shift end time and end_day_offset do not describe a valid same-day or overnight interval.';
   END IF;
   IF v_offset=1 AND v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Overnight shifts require an explicit approved Attendance policy setting.';
   END IF;
   IF jsonb_typeof(v_shift->'break_minutes') NOT IN('number','null')
    OR (jsonb_typeof(v_shift->'break_minutes')='number' AND ((v_shift->>'break_minutes')::numeric<0 OR trunc((v_shift->>'break_minutes')::numeric)<>(v_shift->>'break_minutes')::numeric OR (v_shift->>'break_minutes')::numeric>=v_duration)) THEN
    RAISE EXCEPTION 'break_minutes must be a nonnegative whole number shorter than the shift, or null.';
   END IF;
  END LOOP;
 END LOOP;
 IF cardinality(v_seen)<>7 THEN RAISE EXCEPTION 'All seven weekdays must be explicitly defined.'; END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_holiday_calendar()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_next_version integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_calendars') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create holiday calendars.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.calendar_code,0));
 SELECT COALESCE(max(c.version),0)+1 INTO v_next_version FROM public.attendance_holiday_calendars c WHERE c.calendar_code=NEW.calendar_code;
 NEW.version:=v_next_version;
 IF EXISTS(
  SELECT 1 FROM public.attendance_holiday_calendars c
  WHERE c.calendar_code=NEW.calendar_code AND c.effective_from=NEW.effective_from
   AND c.effective_to IS NOT DISTINCT FROM NEW.effective_to
   AND NOT EXISTS(SELECT 1 FROM public.attendance_holiday_calendar_decisions d WHERE d.calendar_id=c.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'A holiday calendar version with the same code and exact effective period already exists.'; END IF;
 IF NOT EXISTS(
  SELECT 1 FROM public.institutional_policy_settings s
  WHERE s.id=NEW.policy_setting_id AND s.setting_key='attendance.options'
   AND s.id=(SELECT p.id FROM private.institutional_policy_for_period('attendance.options',NEW.effective_from,NEW.effective_to) p)
   AND s.status IN('active','superseded') AND s.value_type='json'
   AND s.effective_from<=NEW.effective_from
   AND ((NEW.effective_to IS NULL AND s.effective_to IS NULL) OR
        (NEW.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=NEW.effective_to)))
 ) THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire holiday calendar period.'; END IF;
 RETURN NEW;
END $$;
