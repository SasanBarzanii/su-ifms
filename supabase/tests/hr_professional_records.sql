\set ON_ERROR_STOP on
BEGIN;
DO $hr_professional$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_professional_records'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Professional records must have forced RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_professional_records','UPDATE') OR has_table_privilege('authenticated','public.hr_professional_records','DELETE') THEN
  RAISE EXCEPTION 'Professional record history must be append-only for clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_professional_records'::regclass AND tgname='hr_professional_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Professional record append-only trigger is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_professional_records'::regclass AND tgname='hr_professional_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Professional record policy validator is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='hr_professional_records' AND policyname='hr_professional_select' AND cmd='SELECT') THEN
  RAISE EXCEPTION 'Professional record read policy is missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='hr_professional_records' AND policyname='hr_professional_insert' AND cmd='INSERT') THEN
  RAISE EXCEPTION 'Professional record insert policy is missing';
 END IF;
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='hr_professional_records' AND column_name='document_reference') THEN
  RAISE EXCEPTION 'Sensitive document references must not be exposed in the professional record register';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='view_professional_records')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_professional_records') THEN
  RAISE EXCEPTION 'Professional record permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_policy_setting()'::regprocedure) INTO def;
 IF position('qualification_types' in def)=0 OR position('training_types' in def)=0 THEN
  RAISE EXCEPTION 'Professional record policy options are not validated';
 END IF;
END;
$hr_professional$;
ROLLBACK;
