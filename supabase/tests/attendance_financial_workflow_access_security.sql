\set ON_ERROR_STOP on
BEGIN;
DO $attendance_financial_workflow_access$
DECLARE t text; def text; policy_check text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'attendance_financial_classification_values','attendance_financial_classification_value_decisions',
  'attendance_employee_financial_classifications','attendance_employee_financial_classification_decisions',
  'attendance_financial_policy_versions','attendance_financial_policy_decisions',
  'attendance_financial_other_events','attendance_financial_other_event_decisions',
  'attendance_financial_impact_decisions'
 ] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=format('public.%I',t)::regclass
   AND tgname='attendance_financial_access_guard' AND tgenabled='O') THEN
   RAISE EXCEPTION 'Financial workflow table % must enforce the shared access guard',t;
  END IF;
 END LOOP;
 SELECT pg_get_functiondef('private.require_attendance_financial_workflow_access()'::regprocedure) INTO def;
 IF position('attendance' in def)=0 OR position('hr' in def)=0
  OR position('TG_TABLE_NAME' in def)=0 OR position('auth.uid()' in def)=0 THEN
  RAISE EXCEPTION 'Financial workflow access guard must enforce authenticated Attendance and conditional HR visibility';
 END IF;
 IF has_function_privilege('authenticated','private.require_attendance_financial_workflow_access()','EXECUTE')
  OR has_function_privilege('anon','private.require_attendance_financial_workflow_access()','EXECUTE') THEN
  RAISE EXCEPTION 'Financial workflow access guard must remain private';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_policy()'::regprocedure) INTO def;
 IF position('^[a-z][a-z0-9_]{1,79}
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_employee_financial_classification_decisions'
  AND policyname='attendance_employee_financial_classification_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Employee classification decisions require Attendance and HR view permissions';
 END IF;
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_financial_other_event_decisions'
  AND policyname='attendance_financial_other_event_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Additional event decisions require Attendance and HR view permissions';
 END IF;
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_financial_impact_decisions'
  AND policyname='attendance_financial_impact_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Financial impact decisions require Attendance and HR view permissions';
 END IF;
END
$attendance_financial_workflow_access$;
ROLLBACK;
 in def)=0
  OR position('same additional event more than once' in def)=0
  OR position('full_day_absence' in def)=0 THEN
  RAISE EXCEPTION 'Custom financial event codes must be unique, bounded and exclude reserved attendance event names';
 END IF;
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_employee_financial_classification_decisions'
  AND policyname='attendance_employee_financial_classification_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Employee classification decisions require Attendance and HR view permissions';
 END IF;
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_financial_other_event_decisions'
  AND policyname='attendance_financial_other_event_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Additional event decisions require Attendance and HR view permissions';
 END IF;
 SELECT with_check INTO policy_check FROM pg_policies
 WHERE schemaname='public' AND tablename='attendance_financial_impact_decisions'
  AND policyname='attendance_financial_impact_decisions_insert';
 IF policy_check IS NULL OR position('attendance' in policy_check)=0 OR position('hr' in policy_check)=0 THEN
  RAISE EXCEPTION 'Financial impact decisions require Attendance and HR view permissions';
 END IF;
END
$attendance_financial_workflow_access$;
ROLLBACK;
