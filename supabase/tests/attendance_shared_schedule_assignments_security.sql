\set ON_ERROR_STOP on
BEGIN;
DO $attendance_shared_schedules$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_schedule_groups'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_schedule_group_members'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_schedule_group_member_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_shared_schedule_assignments'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_shared_schedule_assignment_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All shared Attendance schedule tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_schedule_group_members','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_schedule_group_members','DELETE')
  OR has_table_privilege('authenticated','public.attendance_schedule_group_member_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_schedule_group_member_decisions','DELETE')
  OR has_table_privilege('authenticated','public.attendance_shared_schedule_assignments','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_shared_schedule_assignments','DELETE')
  OR has_table_privilege('authenticated','public.attendance_shared_schedule_assignment_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_shared_schedule_assignment_decisions','DELETE') THEN
  RAISE EXCEPTION 'Shared schedule membership and assignment history must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_schedule_group_members'::regclass AND tgname='attendance_schedule_group_member_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_schedule_group_member_decisions'::regclass AND tgname='attendance_group_member_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_shared_schedule_assignments'::regclass AND tgname='attendance_shared_schedule_assignment_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_shared_schedule_assignment_decisions'::regclass AND tgname='attendance_shared_schedule_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Shared schedule validation and maker-checker triggers are required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_group_member_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 OR position('approve_assignments' in def)=0 THEN
  RAISE EXCEPTION 'Group membership must require independent approval';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_shared_schedule_decision()'::regprocedure) INTO def;
 IF position('allow_overlapping_schedule_assignments' in def)=0 OR position('created_by=NEW.decided_by' in def)=0
  OR position('pg_advisory_xact_lock' in def)=0 THEN
  RAISE EXCEPTION 'Shared schedule approvals must enforce maker-checker and serialized overlap policy';
 END IF;
 SELECT pg_get_functiondef('public.attendance_resolved_schedule(uuid,date)'::regprocedure) INTO def;
 IF position('individual' in def)=0 OR position('group' in def)=0 OR position('department' in def)=0
  OR position('priority' in def)=0 OR position('attendance_schedule_group_member_decisions' in def)=0
  OR position('ambiguous' in def)=0 OR position('not_assigned' in def)=0 THEN
  RAISE EXCEPTION 'Schedule resolver must implement approved individual > group > department precedence and explicit unresolved states';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_resolved_schedule(uuid,date)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_schedule_assignment_preview(text,uuid,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users need permission-checked schedule resolution and preview RPCs';
 END IF;
 SELECT pg_get_functiondef('public.attendance_schedule_assignment_preview(text,uuid,date)'::regprocedure) INTO def;
 IF position('has_individual_override' in def)=0 OR position('attendance_schedule_group_member_decisions' in def)=0
  OR position('hr_employee_assignments' in def)=0 THEN
  RAISE EXCEPTION 'Schedule preview must enumerate eligible employees and identify individual overrides';
 END IF;
END;
$attendance_shared_schedules$;
ROLLBACK;
