\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, aud, role, email, encrypted_password, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
 ('bbbbbbbb-3000-4000-8000-000000000001','authenticated','authenticated','budget-editor@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-3000-4000-8000-000000000002','authenticated','authenticated','budget-reader@example.invalid','','{}','{}',now(),now());

INSERT INTO public.permissions (module, action, description)
VALUES ('budget','edit','Synthetic budget management test'),('budget','view','Synthetic budget management test')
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

 INSERT INTO public.budget_lines(financial_year,account_id,planned_amount,created_by)
 VALUES(2098,v_account,123456789012345678.90,auth.uid()) RETURNING id INTO v_line;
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

ROLLBACK;
