\set ON_ERROR_STOP on
BEGIN;
DO $attendance_calculation_security$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_runs'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calculation_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Attendance calculation history must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_calculation_runs','INSERT')
  OR has_table_privilege('authenticated','public.attendance_calculation_runs','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calculation_runs','DELETE')
  OR has_table_privilege('authenticated','public.attendance_calculation_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calculation_decisions','DELETE') THEN
  RAISE EXCEPTION 'Calculation runs and decisions must be append-only; runs are inserted only by the calculation RPC';
 END IF;
 IF NOT has_table_privilege('authenticated','public.attendance_calculation_decisions','INSERT') THEN
  RAISE EXCEPTION 'Authorized independent approvers need insert access to calculation decisions';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_calculation_rules_context(date)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users need the permission-checked calculation and rules context functions';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_calculation_rules()'::regprocedure) INTO def;
 IF position('lateness' in def)=0 OR position('early_departure' in def)=0 OR position('absence' in def)=0
  OR position('leave' in def)=0 OR position('holiday' in def)=0 THEN
  RAISE EXCEPTION 'Calculation policy validation must cover lateness, early departure, absence, leave and holiday rules';
 END IF;
 SELECT pg_get_functiondef('public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean)'::regprocedure) INTO def;
 IF position('attendance_effective_operating_mode' in def)=0 OR position('attendance_resolved_schedule' in def)=0
  OR position('attendance_calculation_rules_context' in def)=0 OR position('confirm_evidence' in def)=0
  OR position('full_day_absence' in def)=0 OR position('partial_absence' in def)=0
  OR position('needs_review' in def)=0 OR position('timezone' in def)=0 THEN
  RAISE EXCEPTION 'Calculation engine must resolve approved mode, schedule and rules, and protect absence classification with evidence confirmation';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_calculation_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 OR position('needs_review' in def)=0 THEN
  RAISE EXCEPTION 'Calculation approvals must enforce maker-checker and block unresolved calculations';
 END IF;
 IF EXISTS(SELECT 1 FROM public.institutional_policy_settings WHERE setting_key='attendance.calculation_rules')
  OR EXISTS(SELECT 1 FROM public.attendance_calculation_runs)
  OR EXISTS(SELECT 1 FROM public.attendance_calculation_decisions) THEN
  RAISE EXCEPTION 'Calculation migration must not seed policy values or calculated results';
 END IF;
END;
$attendance_calculation_security$;
ROLLBACK;
