BEGIN;
DO $trigger_contract$
DECLARE v_function_count integer;
BEGIN
  SELECT count(*) INTO v_function_count
  FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.proname IN ('prevent_coa_hierarchy_cycles','validate_coa_parent_type','validate_coa_postable_hierarchy')
    AND p.prosecdef=true
    AND p.proowner=(SELECT oid FROM pg_catalog.pg_roles WHERE rolname='postgres')
    AND p.proconfig @> ARRAY['search_path=""'];
  IF v_function_count<>3 THEN RAISE EXCEPTION 'Hierarchy trigger security contract failed.'; END IF;
  IF pg_catalog.has_function_privilege('authenticated','public.prevent_coa_hierarchy_cycles()','EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated','public.validate_coa_parent_type()','EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated','public.validate_coa_postable_hierarchy()','EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated users must not execute hierarchy trigger functions directly.';
  END IF;
END;
$trigger_contract$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('bbbbbbbb-cc01-4000-8000-000000000001','authenticated','authenticated','coa-create-only@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES
('accounting','view','COA hierarchy test'),('accounting','create','COA hierarchy test'),('accounting','edit','COA hierarchy test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('coa-create-only-test','Synthetic create-only regression role');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='coa-create-only-test' AND p.module='accounting' AND p.action IN ('view','create');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-cc01-4000-8000-000000000001',id FROM public.roles WHERE name='coa-create-only-test';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-cc01-4000-8000-000000000001',true);
DO $create_only_hierarchy$
DECLARE v_parent_id uuid; v_child_id uuid; v_locked_parent_id uuid; v_updated_rows integer;
BEGIN
 IF NOT public.has_permission('accounting','view') OR NOT public.has_permission('accounting','create')
    OR public.has_permission('accounting','edit') THEN RAISE EXCEPTION 'Unexpected fixture permissions.'; END IF;
 INSERT INTO public.chart_of_accounts(account_code,account_name,account_type,normal_balance,is_postable,is_active)
 VALUES ('COA-RLS-PARENT','RLS-safe parent','asset','debit',false,true) RETURNING id INTO v_parent_id;
 SELECT id INTO v_locked_parent_id FROM public.chart_of_accounts WHERE id=v_parent_id FOR SHARE;
 IF v_locked_parent_id IS NOT NULL THEN RAISE EXCEPTION 'Expected UPDATE RLS to filter SELECT FOR SHARE.'; END IF;
 INSERT INTO public.chart_of_accounts(account_code,account_name,account_type,normal_balance,parent_id,is_postable,is_active)
 VALUES ('COA-RLS-CHILD','RLS-safe child','asset','debit',v_parent_id,true,true) RETURNING id INTO v_child_id;
 IF NOT EXISTS (SELECT 1 FROM public.chart_of_accounts WHERE id=v_child_id AND parent_id=v_parent_id)
 THEN RAISE EXCEPTION 'Create-only child insert failed.'; END IF;
 UPDATE public.chart_of_accounts SET account_name='Unauthorized rename' WHERE id=v_parent_id;
 GET DIAGNOSTICS v_updated_rows=ROW_COUNT;
 IF v_updated_rows<>0 THEN RAISE EXCEPTION 'Create-only user unexpectedly updated an account.'; END IF;
END;
$create_only_hierarchy$;
RESET ROLE;

INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
VALUES ('cccccccc-cc01-4000-8000-000000000001','COA-RLS-POSTABLE','Postable parent fixture','asset','debit',true,true);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-cc01-4000-8000-000000000001',true);
DO $reject_postable_parent$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN
  INSERT INTO public.chart_of_accounts(account_code,account_name,account_type,normal_balance,parent_id,is_postable,is_active)
  VALUES ('COA-RLS-INVALID-CHILD','Invalid child','asset','debit','cccccccc-cc01-4000-8000-000000000001',true,true);
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM='A postable account cannot have child accounts.' THEN v_rejected:=true; ELSE RAISE; END IF;
 END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Postable parent was not rejected correctly.'; END IF;
END;
$reject_postable_parent$;
RESET ROLE;
ROLLBACK;
