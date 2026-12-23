-- The legacy schedule_assignment_id identifies an individual assignment only.
-- A manual record using an independently approved department/group assignment
-- must be able to record sessions, without forging an individual assignment.
-- Preserve the concrete resolved assignment and schedule for new records.
ALTER TABLE public.attendance_daily_records
 ADD COLUMN resolved_schedule_id uuid REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 ADD COLUMN resolved_assignment_id uuid,
 ADD COLUMN resolved_schedule_scope text CHECK(resolved_schedule_scope IN ('individual','department','group')),
 ADD CONSTRAINT attendance_daily_resolved_schedule_all_or_none CHECK (
  (resolved_schedule_id IS NULL AND resolved_assignment_id IS NULL AND resolved_schedule_scope IS NULL)
  OR (resolved_schedule_id IS NOT NULL AND resolved_assignment_id IS NOT NULL AND resolved_schedule_scope IS NOT NULL)
 );

DO $repair$
DECLARE definition text; target text; replacement text;
BEGIN
 SELECT pg_catalog.pg_get_functiondef('private.validate_attendance_daily_payload(uuid,date,uuid,text,jsonb,uuid)'::regprocedure)
 INTO definition;
 target:='v_timezone text; v_weekday integer; v_session_count integer; v_shift_count integer;';
 IF strpos(definition,target)=0 THEN RAISE EXCEPTION 'Expected manual Attendance variables not found.'; END IF;
 definition:=replace(definition,target,target||' v_resolution jsonb;');
 target:=$old$
 IF p_schedule_assignment_id IS NULL THEN
  IF v_session_count>0 THEN RAISE EXCEPTION 'Recorded check-in/out sessions require an approved schedule assignment.'; END IF;
 ELSE
  SELECT a.* INTO v_assignment FROM public.attendance_schedule_assignments a
  JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.id=p_schedule_assignment_id AND a.employee_id=p_employee_id
   AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date);
  IF NOT FOUND THEN RAISE EXCEPTION 'Select an approved schedule assignment covering this employee and date.'; END IF;
  SELECT w.* INTO v_schedule FROM public.attendance_work_schedules w WHERE w.id=v_assignment.schedule_id;
$old$;
 replacement:=$new$
 -- Resolve by the employee's effective approved individual, group or
 -- department scope. No missing or ambiguous schedule permits sessions.
 IF v_session_count>0 OR p_schedule_assignment_id IS NOT NULL THEN
  v_resolution:=public.attendance_resolved_schedule(p_employee_id,p_attendance_date);
  IF v_resolution->>'status' IS DISTINCT FROM 'assigned' THEN
   RAISE EXCEPTION 'Recorded check-in/out sessions require one unambiguous approved schedule assignment.';
  END IF;
  IF p_schedule_assignment_id IS NOT NULL AND
   (v_resolution->>'scope' IS DISTINCT FROM 'individual'
    OR v_resolution->>'assignment_id' IS DISTINCT FROM p_schedule_assignment_id::text) THEN
   RAISE EXCEPTION 'Select the approved individual schedule resolved for this employee and date.';
  END IF;
  SELECT w.* INTO v_schedule FROM public.attendance_work_schedules w
   JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=w.id AND d.decision='approved'
   WHERE w.id=(v_resolution->>'schedule_id')::uuid;
  IF NOT FOUND THEN RAISE EXCEPTION 'The resolved schedule must be approved.'; END IF;
$new$;
 IF strpos(definition,target)=0 THEN RAISE EXCEPTION 'Expected manual Attendance selector not found.'; END IF;
 definition:=replace(definition,target,replacement);
 target:='IF p_schedule_assignment_id IS NULL THEN RAISE EXCEPTION ''Attendance sessions require a schedule assignment.''; END IF;';
 IF strpos(definition,target)=0 THEN RAISE EXCEPTION 'Expected manual Attendance session guard not found.'; END IF;
 definition:=replace(definition,target,'IF v_schedule.id IS NULL THEN RAISE EXCEPTION ''Attendance sessions require a resolved schedule assignment.''; END IF;');
 EXECUTE definition;
END $repair$;

CREATE FUNCTION private.attendance_pin_daily_schedule()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE resolved jsonb;
BEGIN
 -- Caller values cannot forge the snapshot. Rows without sessions may be
 -- recorded for review without an approved effective schedule.
 NEW.resolved_schedule_id:=NULL;
 NEW.resolved_assignment_id:=NULL;
 NEW.resolved_schedule_scope:=NULL;
 IF NEW.schedule_assignment_id IS NOT NULL OR jsonb_array_length(NEW.sessions)>0 THEN
  resolved:=public.attendance_resolved_schedule(NEW.employee_id,NEW.attendance_date);
  IF resolved->>'status' IS DISTINCT FROM 'assigned' THEN
   RAISE EXCEPTION 'Recorded attendance requires one approved resolved schedule.';
  END IF;
  NEW.resolved_schedule_id:=(resolved->>'schedule_id')::uuid;
  NEW.resolved_assignment_id:=(resolved->>'assignment_id')::uuid;
  NEW.resolved_schedule_scope:=resolved->>'scope';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.attendance_pin_daily_schedule() FROM PUBLIC,anon,authenticated,service_role;
-- The existing validation trigger sorts before this pinning trigger.
CREATE TRIGGER attendance_daily_record_zz_pin_schedule
 BEFORE INSERT ON public.attendance_daily_records
 FOR EACH ROW EXECUTE FUNCTION private.attendance_pin_daily_schedule();

-- An approval after assignment/schedule changes must not silently use new
-- schedule evidence. Historical rows with no new snapshot are unchanged.
DO $repair$
DECLARE definition text; target text; replacement text;
BEGIN
 SELECT pg_catalog.pg_get_functiondef('private.validate_attendance_calculation_evidence()'::regprocedure) INTO definition;
 target:='NEW.source_record_id:=v_record.id;';
 replacement:=$new$
  NEW.source_record_id:=v_record.id;
  IF EXISTS(SELECT 1 FROM public.attendance_daily_records r WHERE r.id=v_record.id
    AND r.resolved_schedule_id IS NOT NULL
    AND (r.resolved_schedule_id IS DISTINCT FROM NEW.schedule_id
      OR r.resolved_schedule_scope IS DISTINCT FROM NEW.schedule_assignment_scope
      OR r.resolved_assignment_id::text IS DISTINCT FROM
       public.attendance_resolved_schedule(NEW.employee_id,NEW.attendance_date)->>'assignment_id')) THEN
   RAISE EXCEPTION 'Recorded Attendance schedule evidence differs from the current approved schedule; review the assignment before calculating.';
  END IF;
$new$;
 IF strpos(definition,target)=0 THEN RAISE EXCEPTION 'Expected manual Attendance evidence anchor not found.'; END IF;
 EXECUTE replace(definition,target,replacement);
END $repair$;
