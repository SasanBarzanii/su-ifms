\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('cccccccc-7000-4000-8000-000000000001','authenticated','authenticated','policy-maker@example.invalid','','{}','{}',now(),now()),
('cccccccc-7000-4000-8000-000000000002','authenticated','authenticated','policy-approver@example.invalid','','{}','{}',now(),now()),
('cccccccc-7000-4000-8000-000000000003','authenticated','authenticated','policy-unauthorized@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
('policy-maker-test','draft maker',false),('policy-approver-test','separate approver',false),('policy-unauthorized-test','no policy access',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='policy-maker-test' AND p.module='policy_settings' AND p.action IN('view','manage'))
 OR (r.name='policy-approver-test' AND ((p.module='policy_settings' AND p.action IN('view','approve')) OR (p.module='audit' AND p.action='view')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7000-4000-8000-000000000001',id FROM public.roles WHERE name='policy-maker-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7000-4000-8000-000000000002',id FROM public.roles WHERE name='policy-approver-test';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000001',true);
DO $maker_one$
DECLARE v_blank uuid; v_first uuid; v_rejected boolean:=false;
BEGIN
 v_blank:=public.policy_settings_create_draft('student_finance.test_rule','Student Finance','Test rule',NULL,NULL,'number',NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'id'=v_blank::text AND x->>'value_text' IS NULL AND x->>'status'='draft') THEN
  RAISE EXCEPTION 'Blank policy draft was not retained as unconfigured.';
 END IF;
 v_first:=public.policy_settings_create_draft('student_finance.test_rule','Student Finance','Test rule',NULL,'1250.00','number','2026-01-01',NULL);
 BEGIN PERFORM public.policy_settings_approve(v_first,'APPROVAL-SELF'); EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Draft creator approved their own policy change.'; END IF;
END $maker_one$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000002',true);
DO $approver_one$
DECLARE v_blank uuid; v_first uuid; v_rejected boolean:=false;
BEGIN
 SELECT (x->>'id')::uuid INTO v_blank FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'setting_key'='student_finance.test_rule' AND (x->>'version')::int=1;
 BEGIN PERFORM public.policy_settings_approve(v_blank,'APPROVAL-BLANK'); EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A blank policy draft was approved.'; END IF;
 SELECT (x->>'id')::uuid INTO v_first FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'setting_key'='student_finance.test_rule' AND (x->>'version')::int=2;
 PERFORM public.policy_settings_approve(v_first,'APPROVAL-2026-01');
END $approver_one$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000001',true);
DO $maker_two$
DECLARE v_second uuid;
BEGIN
 v_second:=public.policy_settings_create_draft('student_finance.test_rule','Student Finance','Test rule revised',NULL,'1500.00','number','2027-01-01',NULL);
END $maker_two$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000002',true);
DO $approver_two$
DECLARE v_first uuid; v_second uuid;
BEGIN
 SELECT (x->>'id')::uuid INTO v_first FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'setting_key'='student_finance.test_rule' AND (x->>'version')::int=2;
 SELECT (x->>'id')::uuid INTO v_second FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'setting_key'='student_finance.test_rule' AND (x->>'version')::int=3;
 PERFORM public.policy_settings_approve(v_second,'APPROVAL-2027-01');
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'id'=v_first::text AND x->>'status'='superseded' AND x->>'effective_to' IS NULL AND x->>'operational_effective_to'='2026-12-31') THEN
  RAISE EXCEPTION 'Previous policy version was not preserved with its closing effective date.';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.policy_settings_list()) AS x WHERE x->>'id'=v_second::text AND x->>'status'='active' AND x->>'approved_by'='cccccccc-7000-4000-8000-000000000002') THEN
  RAISE EXCEPTION 'Approved policy version was not activated with approver metadata.';
 END IF;
END $approver_two$;

SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000001',true);
SELECT public.policy_settings_create_draft('student_finance.test_rule','Student Finance','Short replacement',NULL,'1600.00','number','2027-01-01','2027-01-31');
SELECT public.policy_settings_create_draft('student_finance.test_rule','Student Finance','Unapproved future',NULL,'9999.00','number','2027-02-01',NULL);
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000002',true);
DO $timeline_approval$
DECLARE replacement uuid;
BEGIN
 SELECT (x->>'id')::uuid INTO replacement FROM jsonb_array_elements(public.policy_settings_list()) x
 WHERE x->>'setting_key'='student_finance.test_rule' AND x->>'version'='4';
 PERFORM public.policy_settings_approve(replacement,'APPROVAL-SHORT');
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.policy_settings_list()) x
 WHERE x->>'setting_key'='student_finance.test_rule' AND x->>'version'='3'
 AND x->>'effective_to' IS NULL AND x->>'has_operational_interval'='false') THEN
  RAISE EXCEPTION 'A same-day replacement must preserve the prior declaration without operational coverage.';
 END IF;
END
$timeline_approval$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7000-4000-8000-000000000003',true);
DO $policy_denied$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN PERFORM public.policy_settings_list(); EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'User without policy permissions listed institutional settings.'; END IF;
 v_rejected:=false;
 BEGIN INSERT INTO public.institutional_policy_settings(setting_key,category,label,version) VALUES('x.y','x','x',1); EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Direct table write was allowed.'; END IF;
 v_rejected:=false;
 BEGIN PERFORM * FROM public.institutional_policy_settings; EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Direct table read was allowed.'; END IF;
END $policy_denied$;
RESET ROLE;

DO $timeline$
DECLARE val text;
BEGIN
 SELECT value_text INTO val FROM private.effective_institutional_policy('student_finance.test_rule','2026-12-31');
 IF val IS DISTINCT FROM '1250.00' THEN RAISE EXCEPTION 'The previous interval does not resolve as recorded.'; END IF;
 SELECT value_text INTO val FROM private.effective_institutional_policy('student_finance.test_rule','2027-01-31');
 IF val IS DISTINCT FROM '1600.00' THEN RAISE EXCEPTION 'The newer same-day policy did not govern its final effective day.'; END IF;
 IF EXISTS(SELECT 1 FROM private.effective_institutional_policy('student_finance.test_rule','2027-02-01')) THEN
   RAISE EXCEPTION 'An expired replacement revived a prior policy or activated an unapproved draft.';
 END IF;
 IF EXISTS(SELECT 1 FROM private.institutional_policy_for_period('student_finance.test_rule','2026-12-31','2027-01-01')) THEN
   RAISE EXCEPTION 'An interval spanning policy versions unexpectedly resolved to one policy.';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.institutional_policy_for_period('student_finance.test_rule','2027-01-28','2027-01-31')) THEN
   RAISE EXCEPTION 'The final effective day was not included in the policy interval.';
 END IF;
 IF has_function_privilege('authenticated','private.effective_institutional_policy(text,date)','EXECUTE') THEN
   RAISE EXCEPTION 'The internal policy resolver is accessible outside authorized workflows.';
 END IF;
END
$timeline$;
DO $policy_audit$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.audit_logs WHERE module='policy_settings' AND action='approve_activate' AND new_values->>'setting_key'='student_finance.test_rule') THEN
  RAISE EXCEPTION 'Policy activation audit event is missing.';
 END IF;
END $policy_audit$;
ROLLBACK;
