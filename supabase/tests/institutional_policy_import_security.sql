\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('cccccccc-7100-4000-8000-000000000001','authenticated','authenticated','policy-import-maker@example.invalid','','{}','{}',now(),now()),
('cccccccc-7100-4000-8000-000000000002','authenticated','authenticated','policy-import-denied@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES('policy-import-maker-test','policy import maker',false),('policy-import-denied-test','no policy import access',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='policy-import-maker-test' AND p.module='policy_settings' AND p.action IN('view','manage');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7100-4000-8000-000000000001',id FROM public.roles WHERE name='policy-import-maker-test';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-7100-4000-8000-000000000001',true);
DO $import_valid$
DECLARE v_result jsonb; v_count integer;
BEGIN
 v_result:=public.policy_settings_import_drafts('[
  {"setting_key":"import_test.alpha","category":"Import Test","label":"Alpha","description":"Imported draft","value_text":null,"value_type":"json","effective_from":null,"effective_to":null},
  {"setting_key":"import_test.beta","category":"Import Test","label":"Beta","value_text":"{\"options\":[]}","value_type":"json","effective_from":"2027-01-01","effective_to":null}
 ]'::jsonb);
 IF jsonb_array_length(v_result)<>2 THEN RAISE EXCEPTION 'Import did not return both created drafts.'; END IF;
 SELECT count(*) INTO v_count
 FROM jsonb_array_elements(public.policy_settings_list()) AS setting
 WHERE setting->>'setting_key' IN('import_test.alpha','import_test.beta')
  AND setting->>'status'='draft' AND setting->>'approved_by' IS NULL;
 IF v_count<>2 THEN RAISE EXCEPTION 'Imported records were not retained as unapproved drafts.'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(public.policy_settings_list()) AS setting
  WHERE setting->>'setting_key' IN('import_test.alpha','import_test.beta') AND setting->>'status'='active') THEN
  RAISE EXCEPTION 'Import activated policy values without separate approval.';
 END IF;
END
$import_valid$;
DO $import_invalid$
DECLARE v_before integer; v_after integer; v_rejected boolean:=false;
BEGIN
 SELECT count(*) INTO v_before FROM jsonb_array_elements(public.policy_settings_list());
 BEGIN
  PERFORM public.policy_settings_import_drafts('[{"setting_key":"import_test.gamma","category":"Import Test","label":"Gamma","value_type":"number","value_text":"3"},{"setting_key":"bad key","category":"Import Test","label":"Bad","value_type":"number","value_text":"3"}]'::jsonb);
 EXCEPTION WHEN OTHERS THEN v_rejected:=true;
 END;
 SELECT count(*) INTO v_after FROM jsonb_array_elements(public.policy_settings_list());
 IF NOT v_rejected OR v_after<>v_before THEN RAISE EXCEPTION 'Invalid import was not rejected atomically.'; END IF;
 v_rejected:=false;
 BEGIN PERFORM public.policy_settings_import_drafts('{"not":"an array"}'::jsonb); EXCEPTION WHEN OTHERS THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Non-array import was accepted.'; END IF;
END
$import_invalid$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7100-4000-8000-000000000002',true);
DO $import_denied$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN PERFORM public.policy_settings_import_drafts('[{"setting_key":"import_test.denied","category":"x","label":"x","value_type":"text"}]'::jsonb); EXCEPTION WHEN OTHERS THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'User without policy manage permission imported settings.'; END IF;
END
$import_denied$;
RESET ROLE;
ROLLBACK;
