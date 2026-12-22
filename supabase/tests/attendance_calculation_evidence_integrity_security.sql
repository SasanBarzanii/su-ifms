\set ON_ERROR_STOP on
BEGIN;
DO $attendance_calculation_evidence$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_calculation_runs'::regclass AND attname='source_record_id' AND NOT attisdropped) THEN
  RAISE EXCEPTION 'Calculation runs must retain the approved manual Attendance Register source record';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calculation_runs'::regclass AND tgname='attendance_calculation_evidence_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Calculation evidence integrity trigger is required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_calculation_evidence()'::regprocedure) INTO def;
 IF position('attendance_effective_daily_records' in def)=0
  OR position('source_sessions IS DISTINCT FROM' in def)=0
  OR position('approved Attendance Register record for this employee and date' in def)=0
  OR position('full_day_absence' in def)=0
  OR position('partial_absence' in def)=0
  OR position('attendance_biometric_event_decisions' in def)=0
  OR position('accepted' in def)=0
  OR position('scheduled work-date window' in def)=0 THEN
  RAISE EXCEPTION 'Calculation evidence must be tied to approved register records or accepted employee biometric events within the schedule date window';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_calculation_runs','INSERT') THEN
  RAISE EXCEPTION 'Calculation runs must not permit direct authenticated inserts';
 END IF;
 SELECT pg_get_functiondef('public.attendance_calculation_event_options(uuid,date)'::regprocedure) INTO def;
 IF position('attendance_effective_operating_mode' in def)=0
  OR position('attendance_resolved_schedule' in def)=0
  OR position('v_schedule_timezone' in def)=0 THEN
  RAISE EXCEPTION 'Biometric event options must resolve the employee schedule timezone';
 END IF;
END
$attendance_calculation_evidence$;
ROLLBACK;
