BEGIN;

DO $test$
DECLARE
  v_count integer;
  v_definer boolean;
  v_search_path text;
BEGIN
  SELECT count(*) INTO v_count FROM public.permissions
  WHERE module = 'reports' AND action IN (
    'view','view_accounting','view_budget','view_procurement','view_student_finance',
    'view_payroll','view_assets','view_audit','export_accounting','export_budget',
    'export_procurement','export_student_finance','export_payroll','export_assets','export_audit','export_operational'
  );
  IF v_count <> 16 THEN RAISE EXCEPTION 'Expected 16 report permission definitions, found %.', v_count; END IF;

  SELECT count(*) INTO v_count FROM public.role_permissions rp
  JOIN public.permissions p ON p.id = rp.permission_id WHERE p.module = 'reports';
  IF v_count <> 0 THEN RAISE EXCEPTION 'The migration must not assign report permissions to roles.'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'financial_report_run_requests' AND c.relrowsecurity AND c.relforcerowsecurity
  ) THEN RAISE EXCEPTION 'Report request metadata must enforce RLS.'; END IF;
  IF pg_catalog.has_table_privilege('authenticated','public.financial_report_run_requests','INSERT') OR
     pg_catalog.has_table_privilege('authenticated','public.financial_report_run_requests','UPDATE') OR
     pg_catalog.has_table_privilege('authenticated','public.financial_report_run_requests','DELETE') THEN
    RAISE EXCEPTION 'Clients must not directly mutate report request metadata.';
  END IF;

  IF NOT pg_catalog.has_function_privilege('authenticated','public.record_financial_report_request(text,text,jsonb)','EXECUTE') OR
     pg_catalog.has_function_privilege('anon','public.record_financial_report_request(text,text,jsonb)','EXECUTE') OR
     EXISTS (SELECT 1 FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(p.proacl) acl
       JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='record_financial_report_request'
       AND acl.grantee=0 AND acl.privilege_type='EXECUTE') THEN
    RAISE EXCEPTION 'Report request RPC execute grants are too broad or missing.';
  END IF;
  IF NOT pg_catalog.has_function_privilege('authenticated','public.get_financial_report_page(integer,jsonb,integer,integer)','EXECUTE') OR
     pg_catalog.has_function_privilege('anon','public.get_financial_report_page(integer,jsonb,integer,integer)','EXECUTE') OR
     EXISTS (SELECT 1 FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(p.proacl) acl
       JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='get_financial_report_page'
       AND acl.grantee=0 AND acl.privilege_type='EXECUTE') THEN
    RAISE EXCEPTION 'Report query RPC execute grants are too broad or missing.';
  END IF;

  SELECT p.prosecdef, array_to_string(p.proconfig, ',') INTO v_definer, v_search_path
  FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'record_financial_report_request';
  IF v_definer IS DISTINCT FROM true OR v_search_path IS DISTINCT FROM 'search_path=""' THEN
    RAISE EXCEPTION 'Report request RPC must remain SECURITY DEFINER with empty search_path.';
  END IF;
  SELECT p.prosecdef, array_to_string(p.proconfig, ',') INTO v_definer, v_search_path
  FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'get_financial_report_page';
  IF v_definer IS DISTINCT FROM false OR v_search_path IS DISTINCT FROM 'search_path=""' THEN
    RAISE EXCEPTION 'Report query RPC must remain invoker-rights with empty search_path.';
  END IF;
END;
$test$;

-- Session/RLS test with synthetic local-only identities. No role assignment is
-- provided by the migration; these fixture grants are rolled back below.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
  ('bbbbbbbb-ff01-4000-8000-000000000001','authenticated','authenticated','report-test-maker@example.invalid','','{}','{}',now(),now()),
  ('bbbbbbbb-ff01-4000-8000-000000000002','authenticated','authenticated','report-test-approver@example.invalid','','{}','{}',now(),now()),
  ('bbbbbbbb-ff01-4000-8000-000000000003','authenticated','authenticated','report-test-denied@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES
  ('accounting','create','Financial report SQL test'),('accounting','approve','Financial report SQL test'),('accounting','view','Financial report SQL test'),('accounting','reverse','Financial report SQL test'),('audit','view','Financial report SQL test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES
  ('financial-report-test-maker','Synthetic transaction role'),('financial-report-test-approver','Synthetic transaction role');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='financial-report-test-maker' AND (p.module,p.action) IN
  (('accounting','create'),('accounting','view'),('accounting','reverse'),('audit','view'),('reports','view'),('reports','view_accounting'),('reports','view_audit'),('reports','export_accounting')))
   OR (r.name='financial-report-test-approver' AND (p.module,p.action) IN
  (('accounting','approve'),('accounting','view'),('reports','view'),('reports','view_accounting'),('reports','export_accounting')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-ff01-4000-8000-000000000001',id FROM public.roles WHERE name='financial-report-test-maker';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-ff01-4000-8000-000000000002',id FROM public.roles WHERE name='financial-report-test-approver';
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_name_ku,account_name_ar,account_type,normal_balance,is_postable,is_active)
VALUES
 ('cccccccc-ff01-4000-8000-000000000001','FR-TEST-DR','Synthetic debit','هەژماری تاقیکردنەوە','حساب اختباري','asset','debit',true,true),
 ('cccccccc-ff01-4000-8000-000000000002','FR-TEST-CR','Synthetic revenue','داهاتی تاقیکردنەوە','إيراد اختباري','revenue','credit',true,true);
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
VALUES('dddddddd-ff01-4000-8000-000000000001','Financial report test','2098','annual','2098-01-01','2098-12-31','open');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-ff01-4000-8000-000000000001',true);
DO $make_report_journals$
DECLARE v_posted uuid; v_draft uuid;
BEGIN
  v_posted := public.create_journal_entry('2098-06-15','Exact amount report test',NULL,'dddddddd-ff01-4000-8000-000000000001',
    '[{"account_id":"cccccccc-ff01-4000-8000-000000000001","debit":"9007199254740993.11","credit":"0"},{"account_id":"cccccccc-ff01-4000-8000-000000000002","debit":"0","credit":"9007199254740993.11"}]'::jsonb);
  v_draft := public.create_journal_entry('2098-06-16','Draft must not be actual',NULL,'dddddddd-ff01-4000-8000-000000000001',
    '[{"account_id":"cccccccc-ff01-4000-8000-000000000001","debit":"7.25","credit":"0"},{"account_id":"cccccccc-ff01-4000-8000-000000000002","debit":"0","credit":"7.25"}]'::jsonb);
  PERFORM set_config('test.report.posted_journal',v_posted::text,true);
  PERFORM set_config('test.report.draft_journal',v_draft::text,true);
  UPDATE public.journal_entries SET status='submitted' WHERE id=v_posted;
END;
$make_report_journals$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-ff01-4000-8000-000000000002',true);
UPDATE public.journal_entries SET status='posted' WHERE id=current_setting('test.report.posted_journal')::uuid;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-ff01-4000-8000-000000000001',true);
DO $create_pending_reversal$
DECLARE v_result jsonb;
BEGIN
  v_result := public.create_journal_reversal(current_setting('test.report.posted_journal')::uuid,
    '2098-07-01','dddddddd-ff01-4000-8000-000000000001','Synthetic pending correction',
    'eeeeeeee-ff01-4000-8000-000000000001');
  PERFORM set_config('test.report.correction_journal',v_result->>'journal_entry_id',true);
END;
$create_pending_reversal$;
RESET ROLE;
UPDATE public.chart_of_accounts SET is_active=false WHERE id='cccccccc-ff01-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-ff01-4000-8000-000000000001',true);
DO $report_scope_and_precision$
DECLARE v_result jsonb; v_unposted jsonb; v_reversals jsonb;
BEGIN
  IF NOT public.has_permission('reports','view') OR NOT public.has_permission('reports','view_accounting') THEN
    RAISE EXCEPTION 'Synthetic accounting reporter missing capability; assigned=%',
      (SELECT pg_catalog.string_agg(p.module || '.' || p.action, ', ')
       FROM public.user_roles ur JOIN public.role_permissions rp ON rp.role_id=ur.role_id
       JOIN public.permissions p ON p.id=rp.permission_id WHERE ur.user_id=auth.uid());
  END IF;
  v_result := public.get_financial_report_page(5,'{}'::jsonb,100,0);
  IF v_result->'totals'->>'debit' <> '9007199254740993.11'
     OR v_result->'totals'->>'credit' <> '9007199254740993.11'
     OR v_result->>'count' <> '2'
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_result->'rows') AS result_row(value) WHERE value->>'is_active' = 'false') THEN
    RAISE EXCEPTION 'Posted-only exact decimal report result is incorrect: %', v_result;
  END IF;
  PERFORM public.record_financial_report_request('financial-05-general-ledger','view','{}'::jsonb);
  v_unposted := public.get_financial_report_page(13,'{}'::jsonb,100,0);
  IF v_unposted->>'count' <> '2' OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_unposted->'rows') AS result_row(value) WHERE value ? 'debit' OR value ? 'credit') THEN
    RAISE EXCEPTION 'Unposted journal operational report must omit amounts and exclude posted records: %',v_unposted;
  END IF;
  v_reversals := public.get_financial_report_page(52,'{}'::jsonb,100,0);
  IF v_reversals->>'count' <> '2' OR v_reversals->'totals'->>'debit' <> '0' OR
     NOT EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_reversals->'rows') AS result_row(value) WHERE value->>'journal_status'='draft') THEN
    RAISE EXCEPTION 'Pending reversal must be labeled operational and excluded from posted totals: %',v_reversals;
  END IF;
  BEGIN
    INSERT INTO public.financial_report_run_requests(user_id,report_id,output_format)
    VALUES(auth.uid(),'financial-05-general-ledger','view');
    RAISE EXCEPTION 'Direct report-run metadata insertion succeeded.';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$report_scope_and_precision$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-ff01-4000-8000-000000000003',true);
DO $unassigned_report_denial$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.get_financial_report_page(5,'{}'::jsonb,10,0);
  EXCEPTION WHEN insufficient_privilege THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A user without report permissions accessed report data.'; END IF;
END;
$unassigned_report_denial$;
RESET ROLE;

ROLLBACK;
