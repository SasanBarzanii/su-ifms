\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('abcdefab-3000-4000-8000-000000000001','authenticated','authenticated','ai-sib-maker@example.invalid','','{}','{}',now(),now()),
('abcdefab-3000-4000-8000-000000000002','authenticated','authenticated','ai-sib-reviewer@example.invalid','','{}','{}',now(),now()),
('abcdefab-3000-4000-8000-000000000003','authenticated','authenticated','ai-sib-limited@example.invalid','','{}','{}',now(),now()),
('abcdefab-3000-4000-8000-000000000004','authenticated','authenticated','ai-sib-second@example.invalid','','{}','{}',now(),now()),
('abcdefab-3000-4000-8000-000000000005','authenticated','authenticated','ai-sib-auto@example.invalid','','{}','{}',now(),now()),
('abcdefab-3000-4000-8000-000000000006','authenticated','authenticated','ai-sib-general@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES('ai-sib-test-hr','synthetic HR pilot role',false),('ai-sib-test-limited','assistant without HR access',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='ai-sib-test-hr' AND ((p.module='ai_sib' AND p.action='use') OR (p.module='hr' AND p.action='view')))
OR (r.name='ai-sib-test-limited' AND p.module='ai_sib' AND p.action='use');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='ai-sib-test-hr' AND p.module='policy_settings' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT actor,id FROM public.roles CROSS JOIN (VALUES ('abcdefab-3000-4000-8000-000000000001'::uuid),('abcdefab-3000-4000-8000-000000000004'::uuid),('abcdefab-3000-4000-8000-000000000005'::uuid),('abcdefab-3000-4000-8000-000000000006'::uuid)) AS actors(actor) WHERE name='ai-sib-test-hr';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'abcdefab-3000-4000-8000-000000000003',id FROM public.roles WHERE name='ai-sib-test-limited';

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,created_by,approved_by,approved_at,approval_reference)
VALUES
('hr.options','HR','Synthetic old options','{"employment_types":[{"value":"synthetic-employment"}],"employment_statuses":[{"value":"synthetic-status"}],"job_titles":[{"value":"synthetic-title"}],"contract_types":[{"value":"synthetic-contract"}],"contract_statuses":[{"value":"synthetic-status"}],"organisational_unit_types":[{"value":"synthetic-unit"}],"assignment_types":[{"value":"synthetic-assignment"}],"leave_types":[{"value":"Old"}]}','json','2026-01-01',NULL,1,'superseded','abcdefab-3000-4000-8000-000000000001','abcdefab-3000-4000-8000-000000000002','2026-01-01','TEST-old'),
('hr.options','HR','Synthetic new options','{"employment_types":[{"value":"synthetic-employment"}],"employment_statuses":[{"value":"synthetic-status"}],"job_titles":[{"value":"synthetic-title"}],"contract_types":[{"value":"synthetic-contract"}],"contract_statuses":[{"value":"synthetic-status"}],"organisational_unit_types":[{"value":"synthetic-unit"}],"assignment_types":[{"value":"synthetic-assignment"}],"leave_types":[{"value":"New"}]}','json','2026-02-01','2026-02-28',2,'active','abcdefab-3000-4000-8000-000000000001','abcdefab-3000-4000-8000-000000000002','2026-01-31','TEST-new'),
('hr.options','HR','Unapproved options','{"employment_types":[{"value":"synthetic-employment"}],"employment_statuses":[{"value":"synthetic-status"}],"job_titles":[{"value":"synthetic-title"}],"contract_types":[{"value":"synthetic-contract"}],"contract_statuses":[{"value":"synthetic-status"}],"organisational_unit_types":[{"value":"synthetic-unit"}],"assignment_types":[{"value":"synthetic-assignment"}],"leave_types":[{"value":"Draft"}]}','json','2026-03-01',NULL,3,'draft','abcdefab-3000-4000-8000-000000000001',NULL,NULL,NULL);

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,created_by,approved_by,approved_at,approval_reference)
VALUES
('hr.ai_live_fixture','HR','Synthetic configurable value','1','number','2026-01-01','2026-01-31',1,'superseded','abcdefab-3000-4000-8000-000000000001','abcdefab-3000-4000-8000-000000000002','2026-01-01','TEST-live-old'),
('hr.ai_live_fixture','HR','Synthetic configurable value','2','number','2026-02-01','2026-02-28',2,'active','abcdefab-3000-4000-8000-000000000001','abcdefab-3000-4000-8000-000000000002','2026-01-31','TEST-live-new');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000001',true);
DO $test$
DECLARE old_context jsonb; new_context jsonb; expired jsonb; request_id uuid; denied boolean:=false;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.ai_sib_live_policy_context('hr','2026-01-10')) x WHERE x->>'key'='hr.ai_live_fixture' AND x->>'value'='1' AND x->>'version'='1') THEN RAISE EXCEPTION 'Live policy discovery missed prior effective policy'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.ai_sib_live_policy_context('hr','2026-02-10')) x WHERE x->>'key'='hr.ai_live_fixture' AND x->>'value'='2' AND x->>'version'='2') THEN RAISE EXCEPTION 'Live policy discovery missed replacement policy'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(public.ai_sib_live_policy_context('hr','2026-03-10')) x WHERE x->>'key'='hr.ai_live_fixture') THEN RAISE EXCEPTION 'Live policy discovery exposed expired policy'; END IF;
 BEGIN PERFORM public.ai_sib_live_tuition_totals('nonexistent'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Cross-module tuition reading allowed'; END IF;
 denied:=false;
 old_context:=public.ai_sib_policy_context('hr','2026-01-10');
 new_context:=public.ai_sib_policy_context('hr','2026-02-10');
 expired:=public.ai_sib_policy_context('hr','2026-03-10');
 IF old_context->0->>'version'<>'1' OR old_context->0->>'state'<>'approved_effective' OR old_context->0->>'value' NOT LIKE '%Old%' THEN RAISE EXCEPTION 'AI history used wrong effective policy'; END IF;
 IF new_context->0->>'version'<>'2' OR new_context->0->>'value' NOT LIKE '%New%' THEN RAISE EXCEPTION 'AI ignored newly effective approved version'; END IF;
 IF expired->0->>'state'<>'not_configured' OR expired->0 ? 'value' THEN RAISE EXCEPTION 'AI resurrected expired or unapproved policy'; END IF;
 BEGIN PERFORM public.ai_sib_policy_context('payroll','2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Cross-module policy access allowed'; END IF;
 denied:=false;
 BEGIN PERFORM public.ai_sib_reserve(ARRAY['hr','payroll'],'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Unauthorized multi-module reservation allowed'; END IF;
 IF public.ai_sib_capacity_status('free-cloud')->>'user_requests_hour'<>'20' OR public.ai_sib_capacity_status('university-hosted') IS NOT NULL THEN RAISE EXCEPTION 'Wrong AI capacity profile'; END IF;
 denied:=false;
 BEGIN PERFORM public.ai_sib_reserve(ARRAY['hr'],'2026-02-10','university-hosted'); EXCEPTION WHEN object_not_in_prerequisite_state THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Unconfigured hosting profile reserved a request'; END IF;
 denied:=false;
 BEGIN UPDATE private.ai_sib_capacity_settings SET user_requests_hour=100; EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'AI user can change service capacity'; END IF;
 request_id:=public.ai_sib_reserve(ARRAY['hr'],'2026-02-10');
 IF request_id IS NULL THEN RAISE EXCEPTION 'AI reservation not recorded'; END IF;
 denied:=false;
 BEGIN PERFORM public.ai_sib_reserve(ARRAY['hr'],'2026-02-10'); EXCEPTION WHEN raise_exception THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Concurrent/burst request limit not applied'; END IF;
 denied:=false;
 BEGIN PERFORM * FROM private.ai_sib_request_events; EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Private AI ledger readable'; END IF;
END $test$;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000003',true);
DO $limited$
DECLARE denied boolean:=false; m text;
BEGIN
 FOREACH m IN ARRAY ARRAY['dashboard','ledger','journals','periods','accounts','currencies','students','tuition','grants','hr','attendance','payroll','procurement','expenses','budget','assets','reports','audit','settings'] LOOP
  denied:=false;
  BEGIN PERFORM public.ai_sib_live_policy_context(m,'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
  IF NOT denied THEN RAISE EXCEPTION 'AI-only role exposed module policy: %',m; END IF;
  denied:=false;
  BEGIN PERFORM public.ai_sib_policy_context(m,'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
  IF NOT denied THEN RAISE EXCEPTION 'AI-only role exposed synthetic module policy: %',m; END IF;
 END LOOP;
END $limited$;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000002',true);
DO $no_ai$
DECLARE denied boolean:=false;
BEGIN
 BEGIN PERFORM public.ai_sib_reserve(ARRAY['hr'],'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Account without pilot permission reserved an inference'; END IF;
END $no_ai$;

SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000004',true);
DO $independent_quota$
BEGIN
 IF public.ai_sib_reserve(ARRAY['hr'],'2026-02-10') IS NULL THEN RAISE EXCEPTION 'Another user exhausted the individual quota'; END IF;
END $independent_quota$;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000005',true);
DO $auto_route$
DECLARE request_id uuid; denied boolean:=false;
BEGIN
 request_id:=public.ai_sib_begin_auto('2026-02-10','free-cloud');
 IF request_id IS NULL THEN RAISE EXCEPTION 'No automatic question reservation'; END IF;
 BEGIN PERFORM public.ai_sib_record_route(request_id,ARRAY['payroll'],'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Automatic AI routing exposed unauthorized module'; END IF;
 IF NOT public.ai_sib_record_route(request_id,ARRAY['hr'],'2026-02-11') THEN RAISE EXCEPTION 'Authorized routed context was not recorded'; END IF;
 denied:=false;
 BEGIN PERFORM public.ai_sib_record_route(request_id,ARRAY['hr'],'2026-02-10'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Resolved AI scope was changed'; END IF;
END $auto_route$;
RESET ROLE;
UPDATE private.ai_sib_capacity_settings SET profile='university-hosted',user_spacing_seconds=1,user_requests_hour=120,shared_requests_minute=60,shared_requests_day=10000;
SET LOCAL ROLE authenticated;
DO $configured$
BEGIN
 IF public.ai_sib_capacity_status('university-hosted')->>'user_requests_hour'<>'120' OR public.ai_sib_capacity_status('free-cloud') IS NOT NULL THEN RAISE EXCEPTION 'Operator-controlled hosting capacity ignored'; END IF;
END $configured$;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000006',true);
DO $general$
DECLARE request_id uuid; denied boolean:=false;
BEGIN
 request_id:=public.ai_sib_begin_auto('2026-02-10','university-hosted');
 IF NOT public.ai_sib_record_route(request_id,ARRAY[]::text[],'2026-02-10') THEN RAISE EXCEPTION 'General identity question could not be resolved without a module'; END IF;
 BEGIN PERFORM public.ai_sib_record_route(request_id,ARRAY['hr'],'2026-02-11'); EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Resolved general question acquired a new scope'; END IF;
END $general$;
RESET ROLE;
DO $audit$
BEGIN
 IF has_function_privilege('anon','public.ai_sib_reserve(text[],date,text)','EXECUTE') OR has_function_privilege('anon','public.ai_sib_policy_context(text,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Anonymous AI pilot access';
 END IF;
 IF (SELECT count(*) FROM private.ai_sib_request_events WHERE actor='abcdefab-3000-4000-8000-000000000001')<>1 THEN RAISE EXCEPTION 'Invalid request ledger count'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.audit_logs WHERE module='ai_sib' AND action='assistant_request' AND user_id='abcdefab-3000-4000-8000-000000000001' AND new_values->>'effective_date'='2026-02-10') THEN
  RAISE EXCEPTION 'AI request audit evidence missing';
 END IF;
END $audit$;
-- A separate synthetic read-only actor exercises every registered context
-- with actual database role authorization, never operating financial records.
INSERT INTO public.roles(name,description,is_system_role) VALUES('ai-sib-test-all-read','Synthetic assistant module reader',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='ai-sib-test-all-read' AND (
 (p.module='ai_sib' AND p.action='use') OR
 (p.action='view' AND p.module IN('dashboard','accounting','student_finance','tuition','student_grants','hr','attendance','payroll','procurement','expenses','budget','assets','reports','audit','policy_settings'))
);
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'abcdefab-3000-4000-8000-000000000002',id FROM public.roles WHERE name='ai-sib-test-all-read';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','abcdefab-3000-4000-8000-000000000002',true);
DO $all_read$
DECLARE m text;
BEGIN
 IF public.has_permission('accounting','create') OR public.has_permission('accounting','approve') OR public.has_permission('policy_settings','manage') OR public.has_permission('payroll','approve') THEN
  RAISE EXCEPTION 'Read-only test actor has financial action authority';
 END IF;
 FOREACH m IN ARRAY ARRAY['dashboard','ledger','journals','periods','accounts','currencies','students','tuition','grants','hr','attendance','payroll','procurement','expenses','budget','assets','reports','audit','settings'] LOOP
  IF jsonb_typeof(public.ai_sib_policy_context(m,'2026-02-10')) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Authorized synthetic policy lookup failed: %',m; END IF;
  IF jsonb_typeof(public.ai_sib_live_policy_context(m,'2026-02-10')) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Authorized live policy lookup failed: %',m; END IF;
 END LOOP;
END $all_read$;
RESET ROLE;
ROLLBACK;
