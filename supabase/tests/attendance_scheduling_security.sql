\set ON_ERROR_STOP on
BEGIN;
DO $attendance_scheduling$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_work_schedules'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_work_schedule_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_schedule_assignments'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_schedule_assignment_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All Attendance scheduling tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_work_schedules','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_work_schedules','DELETE')
  OR has_table_privilege('authenticated','public.attendance_work_schedule_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_work_schedule_decisions','DELETE')
  OR has_table_privilege('authenticated','public.attendance_schedule_assignments','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_schedule_assignments','DELETE')
  OR has_table_privilege('authenticated','public.attendance_schedule_assignment_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_schedule_assignment_decisions','DELETE') THEN
  RAISE EXCEPTION 'Attendance schedule and assignment history must be append-only for clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_work_schedules'::regclass AND tgname='attendance_work_schedule_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_work_schedule_decisions'::regclass AND tgname='attendance_work_schedule_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_schedule_assignments'::regclass AND tgname='attendance_schedule_assignment_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_schedule_assignment_decisions'::regclass AND tgname='attendance_schedule_assignment_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Attendance schedule and assignment validation triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_work_schedules'::regclass AND tgname='attendance_schedules_append_only' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_schedule_assignments'::regclass AND tgname='attendance_assignments_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Attendance schedule and assignment append-only triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='view')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_schedules')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_schedules')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_assignments')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_assignments') THEN
  RAISE EXCEPTION 'Attendance permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_policy_setting()'::regprocedure) INTO def;
 IF position('schedule_types' in def)=0 OR position('time_zones' in def)=0
  OR position('allow_overnight_shifts' in def)=0 OR position('allow_overlapping_schedule_assignments' in def)=0 THEN
  RAISE EXCEPTION 'Attendance policy options are not validated';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_work_schedule()'::regprocedure) INTO def;
 IF position('weekly_pattern' in def)=0 OR position('policy_setting_id' in def)=0
  OR position('allow_split_shifts' in def)=0 OR position('allow_overnight_shifts' in def)=0 OR position('shift_type' in def)=0 OR position('version' in def)=0 THEN
  RAISE EXCEPTION 'Schedule policy, period and weekly pattern validation are required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_schedule_decision()'::regprocedure) INTO def;
 IF position('v_schedule.created_by=NEW.decided_by' in def)=0
  OR position('approve_schedules' in def)=0 THEN
  RAISE EXCEPTION 'Schedule maker-checker approval is required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_schedule_assignment_decision()'::regprocedure) INTO def;
 IF position('allow_overlapping_schedule_assignments' in def)=0
  OR position('v_assignment.created_by=NEW.decided_by' in def)=0 OR position('FOR UPDATE' in def)=0 THEN
  RAISE EXCEPTION 'Assignment overlap policy and maker-checker approval are required';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_policy_options(date)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_policy_context(date,date)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_employee_options()','EXECUTE') THEN
  RAISE EXCEPTION 'Attendance policy and employee-option RPCs must be granted to authenticated users';
 END IF;
END;
$attendance_scheduling$;
ROLLBACK;
