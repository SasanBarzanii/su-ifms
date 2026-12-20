\set ON_ERROR_STOP on
BEGIN;
DO $hr_leave$
DECLARE policy_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_requests'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Leave request and decision tables must have forced RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_requests','UPDATE') OR has_table_privilege('authenticated','public.hr_leave_requests','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_decisions','UPDATE') OR has_table_privilege('authenticated','public.hr_leave_decisions','DELETE') THEN
  RAISE EXCEPTION 'Leave request and decision history must be append-only for clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_requests'::regclass AND tgname='hr_leave_request_validate' AND tgenabled='O')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_decisions'::regclass AND tgname='hr_leave_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Leave validation triggers are missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='hr_leave_requests' AND policyname='hr_leave_requests_select' AND cmd='SELECT')
 OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='hr_leave_requests' AND policyname='hr_leave_requests_insert' AND cmd='INSERT')
 OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='hr_leave_decisions' AND policyname='hr_leave_decisions_insert' AND cmd='INSERT') THEN
  RAISE EXCEPTION 'Leave request or decision RLS policies are missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='view_leave_requests')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_requests')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_requests')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='cancel_leave_requests') THEN
  RAISE EXCEPTION 'Leave administration permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_policy_setting()'::regprocedure) INTO policy_def;
 IF position('leave_types' in policy_def)=0 OR position('leave_measurement_units' in policy_def)=0 OR position('leave_entitlement_rules' in policy_def)=0 THEN
  RAISE EXCEPTION 'Leave configuration options are not validated';
 END IF;
 IF position('view_leave_requests' in pg_get_functiondef('public.hr_policy_options(date)'::regprocedure))=0 THEN
  RAISE EXCEPTION 'Leave roles cannot retrieve effective-dated HR policy options';
 END IF;
END;
$hr_leave$;
ROLLBACK;
