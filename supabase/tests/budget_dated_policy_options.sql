\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, aud, role, email, encrypted_password, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
 ('bbbbbbbb-3000-4000-8000-000000000001','authenticated','authenticated','budget-editor@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-3000-4000-8000-000000000002','authenticated','authenticated','budget-reader@example.invalid','','{}','{}',now(),now());

INSERT INTO public.permissions (module, action, description)
VALUES ('budget','edit','Synthetic budget management test'),('budget','view','Synthetic budget management test'),('budget','approve','Synthetic budget management test')
ON CONFLICT (module,action) DO NOTHING;
INSERT INTO public.roles (name, description) VALUES ('budget-management-test-role','Synthetic local budget management test');
INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='budget-management-test-role' AND p.module='budget' AND p.action IN ('view','edit');
INSERT INTO public.user_roles (user_id,role_id)
SELECT 'bbbbbbbb-3000-4000-8000-000000000001',id FROM public.roles WHERE name='budget-management-test-role';

INSERT INTO public.chart_of_accounts (account_code,account_name,account_type,normal_balance,is_postable,is_active,created_by)
VALUES ('LOCAL-BUDGET-MGMT-1','Synthetic budget account','expense','debit',true,true,
 'bbbbbbbb-3000-4000-8000-000000000001');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-3000-4000-8000-000000000001',true);

DO $assert_budget_editor_workflow$
DECLARE v_account uuid; v_line uuid; v_count integer; v_amount text;
BEGIN
 IF NOT public.has_permission('budget','edit') THEN RAISE EXCEPTION 'Budget editor permission missing'; END IF;
 SELECT account_id INTO v_account FROM public.list_budget_account_options()
 WHERE account_code='LOCAL-BUDGET-MGMT-1';
 IF v_account IS NULL THEN RAISE EXCEPTION 'Eligible account was not listed'; END IF;

 INSERT INTO public.budget_lines(financial_year,account_id,planned_amount)
 VALUES(2098,v_account,123456789012345678.90) RETURNING id INTO v_line;
 UPDATE public.budget_lines SET planned_amount=987654321098765432.10 WHERE id=v_line;
 SELECT planned_amount::text INTO v_amount FROM public.budget_lines WHERE id=v_line;
 IF v_amount <> '987654321098765432.10' THEN RAISE EXCEPTION 'Exact budget amount was not preserved: %',v_amount; END IF;

 IF has_table_privilege('authenticated','public.budget_lines','DELETE') THEN
  RAISE EXCEPTION 'Authenticated clients unexpectedly have direct budget deletion';
 END IF;
END;
$assert_budget_editor_workflow$;
RESET ROLE;

DO $assert_budget_audit_events$
DECLARE v_count integer;
BEGIN
 SELECT count(*) INTO v_count FROM public.audit_logs
 WHERE module='budget' AND table_name='budget_lines'
   AND record_id IN (
     SELECT bl.id FROM public.budget_lines bl
     JOIN public.chart_of_accounts coa ON coa.id=bl.account_id
     WHERE bl.financial_year=2098 AND coa.account_code='LOCAL-BUDGET-MGMT-1'
   )
   AND action IN ('CREATE','UPDATE');
 IF v_count <> 2 THEN RAISE EXCEPTION 'Expected create and update audit events; found %',v_count; END IF;
END;
$assert_budget_audit_events$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-3000-4000-8000-000000000002',true);
DO $assert_budget_access_denied$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN PERFORM * FROM public.list_budget_account_options();
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true;
 END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Account option function did not reject non-editor'; END IF;
END;
$assert_budget_access_denied$;
RESET ROLE;

INSERT INTO public.roles(name,description) VALUES ('budget-management-approver-test','Synthetic budget approver');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='budget-management-approver-test' AND p.module='budget' AND p.action IN ('view','approve','approve_high');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-3000-4000-8000-000000000002',id FROM public.roles WHERE name='budget-management-approver-test';

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES ('budget.options','Budget','Synthetic budget policy',
 '{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"IQD":{"high_approval_from":1000}},
   "procurement_control":"required","expense_control":"required","enforce_spending_limit":true,
   "allow_transfers":true,"allow_cross_unit_transfers":false,"allow_carry_forward":true}',
 'json',CURRENT_DATE-1,1,'active','bbbbbbbb-3000-4000-8000-000000000001',
 'bbbbbbbb-3000-4000-8000-000000000002',now(),'SYN-BUDGET-POLICY');


INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 SELECT setting_key,category,'Synthetic current USD',jsonb_set(value_text::jsonb,'{currencies}','{"USD":{"high_approval_from":1000}}')::text,
 'json',CURRENT_DATE,2,'active',created_by,approved_by,now(),'SYN-NEW'
 FROM public.institutional_policy_settings WHERE setting_key='budget.options';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-3000-4000-8000-000000000001',true);
DO $dated_options$
DECLARE old_options jsonb; current_options jsonb; request_id uuid; v_account uuid;
BEGIN
 old_options:=public.budget_transaction_policy_options(CURRENT_DATE-1);
 current_options:=public.budget_transaction_policy_options(CURRENT_DATE);
 IF old_options->'currency_options' IS DISTINCT FROM '["IQD"]'::jsonb OR
    current_options->'currency_options' IS DISTINCT FROM '["USD"]'::jsonb THEN
  RAISE EXCEPTION 'Budget policy options did not follow the requested effective date';
 END IF;
 SELECT account_id INTO v_account FROM public.list_budget_account_options() WHERE account_code='LOCAL-BUDGET-MGMT-1';
 request_id:=public.submit_budget_request(jsonb_build_object('action','allocate','effective_date',CURRENT_DATE-1,
  'reference','SYNTHETIC-HISTORICAL-ALLOCATION','request_id',gen_random_uuid(),'fiscal_year',extract(year from CURRENT_DATE-1)::int,
  'account_id',v_account,'currency','IQD','amount','10.00'));
 IF request_id IS NULL THEN RAISE EXCEPTION 'Historical approved currency request was unavailable'; END IF;
 IF (old_options->>'policy_version')::int <> 1 OR (current_options->>'policy_version')::int <> 2 THEN
  RAISE EXCEPTION 'Budget policy version not traceable';
 END IF;
 BEGIN
  PERFORM public.budget_transaction_policy_options(CURRENT_DATE-2);
  RAISE EXCEPTION 'Unconfigured date unexpectedly returned options';
 EXCEPTION WHEN check_violation THEN
   IF SQLERRM <> 'budget_policy_required' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.budget_transaction_policy_options(CURRENT_DATE+1);
  RAISE EXCEPTION 'Future date unexpectedly returned options';
 EXCEPTION WHEN invalid_parameter_value THEN NULL;
 END;
END $dated_options$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-3000-4000-8000-000000000002',true);
DO $denied$
BEGIN
 BEGIN
  PERFORM public.budget_transaction_policy_options(CURRENT_DATE);
  RAISE EXCEPTION 'Non-editor received options';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 IF has_function_privilege('anon','public.budget_transaction_policy_options(date)','EXECUTE') THEN
   RAISE EXCEPTION 'Anonymous dated budget option access';
 END IF;
END $denied$;
RESET ROLE;
ROLLBACK;
