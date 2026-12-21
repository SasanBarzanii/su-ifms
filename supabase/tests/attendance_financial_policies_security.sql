\set ON_ERROR_STOP on
BEGIN;
DO $attendance_financial_policies$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_financial_policies'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_financial_policy_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Attendance financial policy tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_financial_policies','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_financial_policies','DELETE')
  OR has_table_privilege('authenticated','public.attendance_financial_policy_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_financial_policy_decisions','DELETE') THEN
  RAISE EXCEPTION 'Attendance financial policy and decision history must be append-only';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_resolved_financial_policy(uuid,text,date)','EXECUTE')
  OR has_function_privilege('anon','public.attendance_resolved_financial_policy(uuid,text,date)','EXECUTE')
  OR has_function_privilege('authenticated','private.attendance_formula_evaluate(jsonb,jsonb,integer)','EXECUTE') THEN
  RAISE EXCEPTION 'Financial policy resolution must be permissioned and formula evaluation private';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_policy()'::regprocedure) INTO def;
 IF position('manage_financial_policies' in def)=0 OR position('attendance_formula_is_valid' in def)=0
  OR position('overlapping financial policy' in def)=0 THEN
  RAISE EXCEPTION 'Financial policy drafts require permission, safe formulas and overlap protection';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_policy_decision()'::regprocedure) INTO def;
 IF position('approve_financial_policies' in def)=0 OR position('created_by=NEW.decided_by' in def)=0
  OR position('approval_reference' in def)=0 OR position('currency_code' in def)=0
  OR position('rounding_scale' in def)=0 OR position('calculation_method' in def)=0 THEN
  RAISE EXCEPTION 'Financial policy approval must be independent and require complete explicit monetary configuration';
 END IF;
 SELECT pg_get_functiondef('public.attendance_resolved_financial_policy(uuid,text,date)'::regprocedure) INTO def;
 IF position('employee_rank' in def)=0 OR position('employee_category' in def)=0
  OR position('attendance_schedule_group_members' in def)=0 OR position('ambiguous' in def)=0
  OR position('effective_from' in def)=0 THEN
  RAISE EXCEPTION 'Financial policy resolution must honor rank/category/group scope, effective dates and ambiguity';
 END IF;
 SELECT pg_get_functiondef('private.attendance_formula_is_valid(jsonb,integer)'::regprocedure) INTO def;
 IF position('event_minutes' in def)=0 OR position('event_count' in def)=0
  OR position('divide' in def)=0 OR position('p_depth>8' in def)=0 THEN
  RAISE EXCEPTION 'Formula AST must use bounded allowlisted variables and operations';
 END IF;
END
$attendance_financial_policies$;
ROLLBACK;
