\set ON_ERROR_STOP on
BEGIN;
DO $attendance_financial_policy_security$
DECLARE t text; def text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'attendance_financial_classification_values','attendance_financial_classification_value_decisions',
  'attendance_employee_financial_classifications','attendance_employee_financial_classification_decisions',
  'attendance_financial_policy_versions','attendance_financial_policy_decisions',
  'attendance_financial_other_events','attendance_financial_other_event_decisions',
  'attendance_financial_impacts','attendance_financial_impact_decisions'
 ] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=format('public.%I',t)::regclass AND relrowsecurity AND relforcerowsecurity) THEN
   RAISE EXCEPTION 'Financial policy table % must enforce RLS',t;
  END IF;
  IF has_table_privilege('authenticated',format('public.%I',t),'UPDATE')
   OR has_table_privilege('authenticated',format('public.%I',t),'DELETE') THEN
   RAISE EXCEPTION 'Financial policy and impact history table % must be append-only',t;
  END IF;
 END LOOP;
 IF has_table_privilege('authenticated','public.attendance_financial_impacts','INSERT') THEN
  RAISE EXCEPTION 'Financial impacts must be created only by the permission-checked calculation function';
 END IF;
 IF NOT has_table_privilege('authenticated','public.attendance_financial_impact_decisions','INSERT')
  OR NOT has_table_privilege('authenticated','public.attendance_financial_other_events','INSERT')
  OR NOT has_table_privilege('authenticated','public.attendance_financial_other_event_decisions','INSERT') THEN
  RAISE EXCEPTION 'Authorized event managers and independent approvers need insert access';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_calculate_financial_impacts(uuid,numeric,text,character varying)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users need the permission-checked financial impact calculation function';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_policy()'::regprocedure) INTO def;
 IF position('full_day_absence' in def)=0 OR position('partial_absence' in def)=0
  OR position('lateness' in def)=0 OR position('early_departure' in def)=0
  OR position('other_events' in def)=0 OR position('event_code' in def)=0
  OR position('v_duplicates>1' in def)=0
  OR position('validate_attendance_financial_rule' in def)=0 THEN
  RAISE EXCEPTION 'Financial policy validation must cover attendance event rules, custom events and safe formulas';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_rule(jsonb)'::regprocedure) INTO def;
 IF position('validate_attendance_formula_node' in def)=0 THEN
  RAISE EXCEPTION 'Financial rules must validate configured formulas';
 END IF;
 SELECT pg_get_functiondef('public.attendance_calculate_financial_impacts(uuid,numeric,text,character varying)'::regprocedure) INTO def;
 IF position('attendance_calculation_decisions' in def)=0 OR position('attendance_employee_financial_classifications' in def)=0
  OR position('awaiting_payroll_base' in def)=0 OR position('ambiguous_policy' in def)=0
  OR position('policy_priority' in def)=0 OR position('proposed_amount' in def)=0
  OR position('attendance_financial_other_events' in def)=0 THEN
  RAISE EXCEPTION 'Financial impact calculation must require approved attendance, classifications, custom events and explicit policy precedence';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_other_event_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 THEN
  RAISE EXCEPTION 'Additional financial event approval must enforce maker-checker';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_impact_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 OR position('impact_status' in def)=0 THEN
  RAISE EXCEPTION 'Financial impact approval must enforce maker-checker and calculated status';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_financial_policies')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_financial_policies')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='use_payroll_base')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_financial_events') THEN
  RAISE EXCEPTION 'Financial policy and Payroll base permissions are missing';
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_financial_classification_values)
  OR EXISTS(SELECT 1 FROM public.attendance_employee_financial_classifications)
  OR EXISTS(SELECT 1 FROM public.attendance_financial_policy_versions)
  OR EXISTS(SELECT 1 FROM public.attendance_financial_other_events)
  OR EXISTS(SELECT 1 FROM public.attendance_financial_impacts) THEN
  RAISE EXCEPTION 'Financial policy migration must not seed classifications, policy values, events or impacts';
 END IF;
END;
$attendance_financial_policy_security$;
ROLLBACK;
