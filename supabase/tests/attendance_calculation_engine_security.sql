\set ON_ERROR_STOP on
BEGIN;
DO $attendance_calculation$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_policies'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_policy_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_runs'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_run_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All Attendance calculation tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_calculation_runs','INSERT')
  OR has_table_privilege('authenticated','public.attendance_calculation_runs','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calculation_runs','DELETE')
  OR has_table_privilege('authenticated','public.attendance_calculation_policies','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calculation_policies','DELETE')
  OR has_table_privilege('authenticated','public.attendance_calculation_run_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calculation_run_decisions','DELETE') THEN
  RAISE EXCEPTION 'Calculation results, policies and decisions must be append-only; results are written only by the RPC';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calculation_policies'::regclass AND tgname='attendance_calculation_policy_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calculation_policy_decisions'::regclass AND tgname='attendance_calculation_policy_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calculation_run_decisions'::regclass AND tgname='attendance_calculation_run_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Calculation policy and review validation triggers are required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_calculation_policy()'::regprocedure) INTO def;
 IF position('manage_calculation_policies' in def)=0 OR position('employee_rank' in def)=0
  OR position('employee_category' in def)=0 OR position('grace_minutes' in def)=0
  OR position('minimum_missed_minutes' in def)=0 THEN
  RAISE EXCEPTION 'Calculation policies must be permissioned, category/rank aware and require explicit rule values';
 END IF;
 SELECT pg_get_functiondef('public.attendance_resolved_calculation_policy(uuid,date)'::regprocedure) INTO def;
 IF position('employee_rank' in def)=0 OR position('employee_category' in def)=0
  OR position('ambiguous' in def)=0 OR position('attendance_schedule_group_members' in def)=0 THEN
  RAISE EXCEPTION 'Calculation policy resolution must support employee rank/category/group precedence and ambiguity detection';
 END IF;
 SELECT pg_get_functiondef('public.attendance_calculate_day(uuid,date)'::regprocedure) INTO def;
 IF position('attendance_effective_operating_mode' in def)=0 OR position('attendance_resolved_schedule' in def)=0
  OR position('attendance_effective_daily_records' in def)=0 OR position('attendance_effective_holidays' in def)=0
  OR position('hr_leave_decisions' in def)=0 OR position('device silence is not classified as absence' in def)=0
  OR position('full_day_absence' in def)=0 OR position('late_arrival' in def)=0
  OR position('early_departure' in def)=0 OR position('partial_absence' in def)=0 THEN
  RAISE EXCEPTION 'Daily calculation must use approved schedules, modes, attendance, leave, holidays and distinct evidence-based events';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_calculate_day(uuid,date)','EXECUTE')
  OR has_function_privilege('anon','public.attendance_calculate_day(uuid,date)','EXECUTE')
  OR has_function_privilege('authenticated','public.attendance_resolved_calculation_policy(uuid,date)','EXECUTE')=false THEN
  RAISE EXCEPTION 'Calculation RPC permissions are not configured correctly';
 END IF;
END
$attendance_calculation$;
ROLLBACK;
