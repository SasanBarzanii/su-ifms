\set ON_ERROR_STOP on
BEGIN;
DO $attendance_operating_modes$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_operating_mode_assignments'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_operating_mode_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Operating mode tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_operating_mode_assignments','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_operating_mode_assignments','DELETE')
  OR has_table_privilege('authenticated','public.attendance_operating_mode_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_operating_mode_decisions','DELETE') THEN
  RAISE EXCEPTION 'Operating mode assignments and decisions must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_operating_mode_assignments'::regclass AND tgname='attendance_operating_mode_assignment_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_operating_mode_decisions'::regclass AND tgname='attendance_operating_mode_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Operating mode validation and maker-checker triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_modes')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_modes') THEN
  RAISE EXCEPTION 'Operating mode permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_operating_mode_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 OR position('pg_advisory_xact_lock' in def)=0
  OR position('already has an overlapping approved operating mode period' in def)=0 THEN
  RAISE EXCEPTION 'Operating mode changes must enforce maker-checker and prevent overlapping target periods';
 END IF;
 SELECT pg_get_functiondef('public.attendance_effective_operating_mode(uuid,date)'::regprocedure) INTO def;
 IF position('employee' in def)=0 OR position('group' in def)=0 OR position('department' in def)=0
  OR position('university' in def)=0 OR position('not_configured' in def)=0 OR position('ambiguous' in def)=0 THEN
  RAISE EXCEPTION 'Operating mode resolution must use employee > group > department > university and explicit unconfigured/ambiguous states';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_effective_operating_mode(uuid,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users need the permission-checked operating mode resolver';
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_operating_mode_assignments) THEN
  RAISE EXCEPTION 'Operating mode migration must not seed a default mode';
 END IF;
END;
$attendance_operating_modes$;
ROLLBACK;
