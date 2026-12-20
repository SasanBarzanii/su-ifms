\set ON_ERROR_STOP on
BEGIN;
DO $hr_foundation$
DECLARE v_rls boolean; v_force boolean;
BEGIN
 SELECT relrowsecurity,relforcerowsecurity INTO v_rls,v_force FROM pg_class WHERE oid='public.hr_employees'::regclass;
 IF NOT v_rls OR NOT v_force THEN RAISE EXCEPTION 'HR employee RLS must be enabled and forced'; END IF;
 SELECT relrowsecurity,relforcerowsecurity INTO v_rls,v_force FROM pg_class WHERE oid='public.hr_employment_contracts'::regclass;
 IF NOT v_rls OR NOT v_force THEN RAISE EXCEPTION 'HR contract RLS must be enabled and forced'; END IF;
 IF has_table_privilege('authenticated','public.hr_employees','DELETE') OR has_table_privilege('authenticated','public.hr_employment_contracts','UPDATE') OR has_table_privilege('authenticated','public.hr_employment_contracts','DELETE') THEN
  RAISE EXCEPTION 'HR records unexpectedly allow destructive client operations';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employees'::regclass AND tgname='hr_employee_policy_validate' AND tgenabled='O' AND pg_get_triggerdef(oid) ILIKE '%job_title%') THEN RAISE EXCEPTION 'HR employee policy trigger must validate job-title changes'; END IF;
 IF NOT has_table_privilege('authenticated','public.hr_employees','UPDATE') THEN RAISE EXCEPTION 'HR employee edits must be available to the protected API'; END IF;
 IF has_column_privilege('authenticated','public.hr_employees','source_reference','SELECT') OR has_column_privilege('authenticated','public.hr_employees','notes','SELECT') OR has_column_privilege('authenticated','public.hr_employment_contracts','supporting_document_reference','SELECT') THEN RAISE EXCEPTION 'Restricted HR reference columns must not be directly readable through the Data API'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_employment_contracts'::regclass AND tgname='hr_contracts_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Append-only contract trigger is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.institutional_policy_settings'::regclass AND tgname='institutional_policy_validate_hr_options' AND tgenabled='O') THEN
  RAISE EXCEPTION 'HR policy validator is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.archive_hr_employee(uuid)'::regprocedure AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres') THEN
  RAISE EXCEPTION 'Protected HR archive RPC is missing or not security-definer owned';
 END IF;
 IF EXISTS(SELECT 1 FROM public.institutional_policy_settings WHERE setting_key='hr.options' AND status='active') THEN
  RAISE EXCEPTION 'HR policy values must not be seeded';
 END IF;
END;
$hr_foundation$;
ROLLBACK;
