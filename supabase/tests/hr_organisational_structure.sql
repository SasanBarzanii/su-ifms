\set ON_ERROR_STOP on
BEGIN;
DO $hr_org$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_organisational_units'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Organisational units must have forced RLS';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_employee_assignments'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Employee assignments must have forced RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_employee_assignments','UPDATE') OR has_table_privilege('authenticated','public.hr_employee_assignments','DELETE') THEN
  RAISE EXCEPTION 'Employee assignment history must not be mutable by clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_assignments'::regclass AND tgname='hr_assignment_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Assignment append-only trigger is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employee_assignments'::regclass AND tgname='hr_assignment_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Assignment policy validator is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_organisational_units'::regclass AND tgname='hr_org_unit_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Organisational unit policy validator is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_org_structure')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_assignments') THEN
  RAISE EXCEPTION 'Organisational structure permissions are missing';
 END IF;
END;
$hr_org$;
ROLLBACK;
