\set ON_ERROR_STOP on
BEGIN;
DO $hr_separation$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_employee_separations'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_employee_separation_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Separation request and decision tables must have forced RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_employee_separations','UPDATE')
  OR has_table_privilege('authenticated','public.hr_employee_separations','DELETE')
  OR has_table_privilege('authenticated','public.hr_employee_separation_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.hr_employee_separation_decisions','DELETE') THEN
  RAISE EXCEPTION 'Separation history must be append-only for clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_separations'::regclass AND tgname='hr_employee_separation_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_separation_decisions'::regclass AND tgname='hr_employee_separation_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_separation_decisions'::regclass AND tgname='hr_employee_separation_apply' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Separation validation and application triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_separations'::regclass AND tgname='hr_employee_separation_append_only' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_separation_decisions'::regclass AND tgname='hr_employee_separation_decision_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Separation append-only triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='view_separations')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_separations')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_separations') THEN
  RAISE EXCEPTION 'Separation permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_separation_policy_options()'::regprocedure) INTO def;
 IF position('separation_types' in def)=0 OR position('separation_reasons' in def)=0 THEN
  RAISE EXCEPTION 'Separation policy option validation is missing';
 END IF;
 SELECT pg_get_functiondef('private.apply_hr_employee_separation()'::regprocedure) INTO def;
 IF position('separation_date' in def)=0 OR position('employment_status' in def)=0 THEN
  RAISE EXCEPTION 'Approved separation must update the employee effective separation fields';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_employee_policy()'::regprocedure) INTO def;
 IF position('COALESCE(NEW.separation_date, NEW.appointment_date)' in def)=0 OR position('app.hr_separation_approval' in def)=0 THEN
  RAISE EXCEPTION 'Employment status must be validated at its effective date and separation dates must be approval-controlled';
 END IF;
END;
$hr_separation$;
ROLLBACK;
