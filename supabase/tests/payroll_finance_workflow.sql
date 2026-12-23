\set ON_ERROR_STOP on
BEGIN;
-- All amounts, identifiers, account mappings and members below are synthetic and roll back.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('40f00000-0000-4000-8000-000000000001','authenticated','authenticated','pay-fin-create@example.invalid','','{}','{}',now(),now()),
 ('40f00000-0000-4000-8000-000000000002','authenticated','authenticated','pay-fin-approve@example.invalid','','{}','{}',now(),now()),
 ('40f00000-0000-4000-8000-000000000003','authenticated','authenticated','pay-fin-outside@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES
 ('accounting','view','Synthetic'),('accounting','create','Synthetic'),('accounting','approve','Synthetic'),('budget','view','Synthetic')
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES
 ('payroll-finance-creator-test','Synthetic'),('payroll-finance-approver-test','Synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='payroll-finance-creator-test' AND
   ((p.module='accounting' AND p.action IN ('view','create')) OR (p.module IN ('payroll','budget') AND p.action='view') OR (p.module='reports' AND p.action IN ('view','view_payroll','view_budget'))))
 OR (r.name='payroll-finance-approver-test' AND p.module='accounting' AND p.action IN ('view','approve'));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT u.id,r.id FROM auth.users u CROSS JOIN public.roles r WHERE
  ((u.email IN ('pay-fin-create@example.invalid','pay-fin-outside@example.invalid')) AND r.name='payroll-finance-creator-test')
  OR (u.email='pay-fin-approve@example.invalid' AND r.name='payroll-finance-approver-test');
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
INSERT INTO public.organizational_units(id) VALUES ('40f00000-0000-4000-8000-000000000010'),('40f00000-0000-4000-8000-000000000011');
INSERT INTO private.payroll_scope_grants(org_unit_id,user_id,status,created_by,approved_by,approved_at)
VALUES ('40f00000-0000-4000-8000-000000000010','40f00000-0000-4000-8000-000000000001','approved',
 '40f00000-0000-4000-8000-000000000002','40f00000-0000-4000-8000-000000000003',now()),
 ('40f00000-0000-4000-8000-000000000011','40f00000-0000-4000-8000-000000000003','approved',
 '40f00000-0000-4000-8000-000000000002','40f00000-0000-4000-8000-000000000001',now());

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES ('hr.options','HR','Synthetic HR policy',
 '{"employment_types":[{"value":"synthetic-employee"}],"employment_statuses":[{"value":"synthetic-active"}],"job_titles":[],"contract_types":[],"contract_statuses":[]}',
 'json',CURRENT_DATE-30,1,'active','40f00000-0000-4000-8000-000000000001',
 '40f00000-0000-4000-8000-000000000002',now(),'SYN-PAY-FIN-HR'),
 ('budget.options','Budget','Synthetic budget policy',
 '{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"IQD":{"high_approval_from":null}},
   "procurement_control":"disabled","expense_control":"disabled","enforce_spending_limit":true,
   "allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}',
 'json',CURRENT_DATE,1,'active','40f00000-0000-4000-8000-000000000001',
 '40f00000-0000-4000-8000-000000000002',now(),'SYN-PAY-FIN-BUDGET');
INSERT INTO public.hr_employees(id,employee_number,full_name,employment_type,employment_status,appointment_date)
VALUES('40f00000-0000-4000-8000-000000000012','SYN-PAY-FIN-1','Synthetic employee',
 'synthetic-employee','synthetic-active',CURRENT_DATE-20);
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('40f00000-0000-4000-8000-000000000020','SYN-PF-SAL','Salary','expense','debit',true,true),
 ('40f00000-0000-4000-8000-000000000021','SYN-PF-PAY','Payroll payable','liability','credit',true,true),
 ('40f00000-0000-4000-8000-000000000022','SYN-PF-TAX','Tax payable','liability','credit',true,true),
 ('40f00000-0000-4000-8000-000000000023','SYN-PF-CON','Employer contribution payable','liability','credit',true,true),
 ('40f00000-0000-4000-8000-000000000024','SYN-PF-CASH','Settlement cash','asset','debit',true,true);
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
VALUES('40f00000-0000-4000-8000-000000000030','Synthetic Payroll Finance',extract(year FROM CURRENT_DATE)::text,
 'annual',CURRENT_DATE,CURRENT_DATE,'open');
INSERT INTO private.budget_allocations(id,fiscal_year,account_id,currency,allocated,revision)
VALUES('40f00000-0000-4000-8000-000000000031',extract(year FROM CURRENT_DATE),
 '40f00000-0000-4000-8000-000000000020','IQD',222,1);
INSERT INTO public.organizational_unit_types(id,type_code,display_name)
 VALUES ('40f00000-0000-4000-8000-000000000037','synthetic-payroll-report','Synthetic reporting unit type');
INSERT INTO public.organizational_unit_versions(organizational_unit_id,organizational_unit_type_id,unit_code,unit_name)
 VALUES ('40f00000-0000-4000-8000-000000000011','40f00000-0000-4000-8000-000000000037','SYN-PF-RPT-U','Synthetic budget reporting unit');
INSERT INTO private.budget_allocations(fiscal_year,account_id,unit_id,currency,allocated,revision)
 VALUES(extract(year FROM CURRENT_DATE),'40f00000-0000-4000-8000-000000000020',
 '40f00000-0000-4000-8000-000000000011','USD',72.15,1);
INSERT INTO public.payroll_periods(id,org_unit_id,name,starts_on,ends_on,created_by)
VALUES('40f00000-0000-4000-8000-000000000033','40f00000-0000-4000-8000-000000000010','Synthetic payroll period',
 CURRENT_DATE-3,CURRENT_DATE,'40f00000-0000-4000-8000-000000000001');
INSERT INTO public.payroll_policy_versions(id,org_unit_id,currency_code,effective_from,version,configuration,created_by,approved_by,approved_at)
VALUES('40f00000-0000-4000-8000-000000000034','40f00000-0000-4000-8000-000000000010','IQD',CURRENT_DATE-30,1,'{"attendance":"optional","components":[
 {"code":"allowance","kind":"earning","report_category":"benefits_allowances"},
 {"code":"overtime","kind":"earning","report_category":"overtime"}]}',
 '40f00000-0000-4000-8000-000000000001','40f00000-0000-4000-8000-000000000002',now());
INSERT INTO public.payroll_runs(id,org_unit_id,period_id,currency_code,kind,created_by,status)
VALUES
 ('40f00000-0000-4000-8000-000000000035','40f00000-0000-4000-8000-000000000010','40f00000-0000-4000-8000-000000000033','IQD',
   'regular','40f00000-0000-4000-8000-000000000001','draft'),
 ('40f00000-0000-4000-8000-000000000036','40f00000-0000-4000-8000-000000000010','40f00000-0000-4000-8000-000000000033','IQD',
   'supplementary','40f00000-0000-4000-8000-000000000001','draft');
INSERT INTO public.payroll_run_results(id,run_id,employee_id,employee_number,employee_name,gross_pay,deductions,net_pay,employer_contributions)
VALUES
 ('40f00000-0000-4000-8000-000000000040','40f00000-0000-4000-8000-000000000035','40f00000-0000-4000-8000-000000000012',
  'SYN-PAY-FIN-1','Synthetic employee',200.55,13.20,187.35,21.45),
 ('40f00000-0000-4000-8000-000000000041','40f00000-0000-4000-8000-000000000036','40f00000-0000-4000-8000-000000000012',
  'SYN-PAY-FIN-1','Synthetic employee',200.55,13.20,187.35,21.45);
INSERT INTO public.payroll_result_lines(result_id,component_code,component_kind,amount,policy_id)
SELECT r.id,x.code,x.kind,x.amount,'40f00000-0000-4000-8000-000000000034'::uuid FROM public.payroll_run_results r
CROSS JOIN (VALUES ('salary','earning',170.45),('allowance','earning',20.05),('overtime','earning',10.05),
 ('tax','deduction',13.20),('employer','employer_contribution',21.45)) x(code,kind,amount)
WHERE r.id IN ('40f00000-0000-4000-8000-000000000040','40f00000-0000-4000-8000-000000000041');
-- The fixture inserts approved results directly. Authorized attendance validation is separately exercised by payroll_workflow.sql.
INSERT INTO private.payroll_attendance_scope_validation(run_id,root_kind)
 VALUES ('40f00000-0000-4000-8000-000000000035','regular'),('40f00000-0000-4000-8000-000000000036','supplementary');
-- Start the finance assertions from an approved, frozen Payroll snapshot.
UPDATE public.payroll_runs SET status='approved'
WHERE id IN ('40f00000-0000-4000-8000-000000000035','40f00000-0000-4000-8000-000000000036');
DO $$
BEGIN
  BEGIN
    UPDATE public.payroll_run_results SET employee_name='Unexpected edit'
    WHERE id='40f00000-0000-4000-8000-000000000040';
    RAISE EXCEPTION 'Finance fixture did not freeze approved Payroll results';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM<>'payroll_transition_invalid' THEN RAISE; END IF;
  END;
END $$;

DO $$
BEGIN
  BEGIN
    UPDATE public.payroll_runs SET status='finalized',finalized_at=now() WHERE id='40f00000-0000-4000-8000-000000000035';
    RAISE EXCEPTION 'Finalized without an approved accounting policy';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM<>'payroll_finance_mapping_required' THEN RAISE; END IF;
  END;
  IF has_table_privilege('authenticated','private.payroll_finance_runs','SELECT')
    OR has_function_privilege('anon','public.generate_payroll_source_journal(uuid,date)','EXECUTE')
    OR has_function_privilege('authenticated','private.record_payroll_budget_event(uuid,text,date)','EXECUTE') THEN
    RAISE EXCEPTION 'Payroll finance is exposed beyond approved RPCs';
  END IF;
END $$;
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES ('payroll.accounting_mappings','Payroll','Synthetic payroll policy',
 '{"ledger_currency":"IQD","posting_date_rule":"source_date","mappings":[{
   "organizational_unit_id":"40f00000-0000-4000-8000-000000000010","currency":"IQD","budget_control":"required",
   "cash_account_id":"40f00000-0000-4000-8000-000000000024","net_payable_account_id":"40f00000-0000-4000-8000-000000000021",
   "components":{"salary":{"kind":"earning","expense_account_id":"40f00000-0000-4000-8000-000000000020"},
   "allowance":{"kind":"earning","expense_account_id":"40f00000-0000-4000-8000-000000000020"},
   "overtime":{"kind":"earning","expense_account_id":"40f00000-0000-4000-8000-000000000020"},
   "tax":{"kind":"deduction","liability_account_id":"40f00000-0000-4000-8000-000000000022"},
   "employer":{"kind":"employer_contribution","expense_account_id":"40f00000-0000-4000-8000-000000000020",
               "liability_account_id":"40f00000-0000-4000-8000-000000000023"}}}]}',
 'json',CURRENT_DATE,1,'active','40f00000-0000-4000-8000-000000000001',
 '40f00000-0000-4000-8000-000000000002',now(),'SYN-PAY-FIN-MAPPING');
UPDATE public.payroll_runs SET status='finalized',finalized_at=now() WHERE id='40f00000-0000-4000-8000-000000000035';

DO $$
DECLARE alloc private.budget_allocations%ROWTYPE;
BEGIN
  SELECT * INTO alloc FROM private.budget_allocations WHERE id='40f00000-0000-4000-8000-000000000031';
  IF alloc.reserved<>222 OR alloc.committed<>0 OR alloc.spent<>0 THEN RAISE EXCEPTION 'Payroll reserve was not exact'; END IF;
  BEGIN
    UPDATE public.payroll_runs SET status='finalized',finalized_at=now() WHERE id='40f00000-0000-4000-8000-000000000036';
    RAISE EXCEPTION 'Second run over-reserved the allocation';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM<>'payroll_finance_budget_funds' THEN RAISE; END IF;
  END;
END $$;
SELECT set_config('test.pay_fin_accrual',(SELECT id::text FROM private.payroll_financial_events
 WHERE run_id='40f00000-0000-4000-8000-000000000035' AND kind='payroll_accrual'),true);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000003',true);
DO $$
BEGIN
  BEGIN
    PERFORM public.payroll_finance_workspace('40f00000-0000-4000-8000-000000000035');
    RAISE EXCEPTION 'Other organization could read finance';
  EXCEPTION WHEN no_data_found THEN NULL;
  END;
  BEGIN
    PERFORM public.generate_payroll_source_journal(current_setting('test.pay_fin_accrual')::uuid,NULL);
    RAISE EXCEPTION 'Other organization could generate finance';
  EXCEPTION WHEN no_data_found THEN NULL;
  END;
END $$;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
SELECT set_config('test.pay_fin_accrual_journal',public.generate_payroll_source_journal(
  current_setting('test.pay_fin_accrual')::uuid,NULL)::text,true);
DO $$
DECLARE j uuid:=current_setting('test.pay_fin_accrual_journal')::uuid;
BEGIN
  IF public.generate_payroll_source_journal(current_setting('test.pay_fin_accrual')::uuid,NULL)<>j THEN
    RAISE EXCEPTION 'Payroll source journal generation was not idempotent';
  END IF;
  IF (SELECT sum(debit) FROM public.journal_entry_lines WHERE journal_entry_id=j)<>222
    OR (SELECT sum(credit) FROM public.journal_entry_lines WHERE journal_entry_id=j)<>222
    OR (SELECT count(*) FROM public.journal_entry_lines WHERE journal_entry_id=j)<>4 THEN
    RAISE EXCEPTION 'Payroll accrual lines or totals do not reconcile';
  END IF;
  UPDATE public.journal_entries SET status='submitted' WHERE id=j;
END $$;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000002',true);
UPDATE public.journal_entries SET status='posted' WHERE id=current_setting('test.pay_fin_accrual_journal')::uuid;
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
UPDATE public.payroll_runs SET status='payment_authorized' WHERE id='40f00000-0000-4000-8000-000000000035';
UPDATE public.payroll_runs SET status='settled',settled_at=now() WHERE id='40f00000-0000-4000-8000-000000000035';
SET LOCAL ROLE authenticated;
DO $report$
DECLARE result jsonb; n integer;
 f jsonb:=jsonb_build_object('start_date',CURRENT_DATE,'end_date',CURRENT_DATE,'org_unit_id','40f00000-0000-4000-8000-000000000010');
 budget_filters jsonb:=jsonb_build_object('financial_year',extract(year FROM CURRENT_DATE));
BEGIN
 FOREACH n IN ARRAY ARRAY[38,39,43] LOOP
  result:=public.get_operational_report_page(n,f,100,0);
  IF (result->>'count')::int IS DISTINCT FROM 1 OR (result->'rows'->0->>'net_pay')::numeric IS DISTINCT FROM 187.35
      OR (result->'rows'->0->>'staff_cost')::numeric IS DISTINCT FROM 222
      OR (result->'rows'->0->>'gross_pay')::numeric IS DISTINCT FROM 200.55
      OR (result->'rows'->0->>'employee_count')::integer IS DISTINCT FROM 1
      OR result->'rows'->0->>'event' IS DISTINCT FROM 'settlement' THEN
   RAISE EXCEPTION 'Settled payroll report % did not reconcile: %',n,result;
  END IF;
 END LOOP;
 FOREACH n IN ARRAY ARRAY[40,41,42] LOOP
  result:=public.get_operational_report_page(n,f,100,0);
  IF (result->>'count')::int IS DISTINCT FROM 1 OR (result->'rows'->0->>'amount')::numeric IS DISTINCT FROM
    (CASE n WHEN 40 THEN 20.05 WHEN 41 THEN 13.20 ELSE 10.05 END) THEN
   RAISE EXCEPTION 'Payroll report % did not reconcile its classified component: %',n,result;
  END IF;
 END LOOP;
 FOREACH n IN ARRAY ARRAY[32,34,35,37] LOOP
  result:=public.get_operational_report_page(n,budget_filters,100,0);
  IF (result->>'count')::int IS DISTINCT FROM (CASE WHEN n=37 THEN 1 ELSE 2 END)
   OR NOT EXISTS (SELECT FROM jsonb_array_elements(result->'rows') x
     WHERE x->>'currency'='USD' AND x->>'organization'='Synthetic budget reporting unit'
      AND (x->>'available')::numeric=72.15 AND (x->>'spent')::numeric=0)
   OR (n<>37 AND NOT EXISTS(SELECT FROM jsonb_array_elements(result->'rows') x WHERE x->>'currency'='IQD'
       AND (x->>'allocated')::numeric=222 AND (x->>'spent')::numeric=222 AND (x->>'available')::numeric=0)) THEN
   RAISE EXCEPTION 'Budget report % did not reconcile approved allocation, currency and actual Payroll spend: %',n,result;
  END IF;
 END LOOP;
 BEGIN
  PERFORM public.record_financial_report_request('financial-38-settled-payroll-summary','xlsx',f);
  RAISE EXCEPTION 'Viewing payroll wire data granted spreadsheet export';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000003',true);
 BEGIN
  PERFORM public.get_operational_report_page(38,f,100,0);
  RAISE EXCEPTION 'Payroll report exposed another unit';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $report$;
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
SELECT set_config('test.pay_fin_settlement',(SELECT id::text FROM private.payroll_financial_events
 WHERE run_id='40f00000-0000-4000-8000-000000000035' AND kind='payroll_settlement'),true);
DO $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM private.budget_allocations WHERE id='40f00000-0000-4000-8000-000000000031'
     AND reserved=0 AND committed=0 AND spent=222) THEN RAISE EXCEPTION 'Payroll amount was not spent exactly once'; END IF;
  BEGIN
    UPDATE public.payroll_runs SET status='reconciled' WHERE id='40f00000-0000-4000-8000-000000000035';
    RAISE EXCEPTION 'Payroll reconciled before settlement journal was posted';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM<>'payroll_finance_posted_required' THEN RAISE; END IF;
  END;
END $$;

SET LOCAL ROLE authenticated;
SELECT set_config('test.pay_fin_settlement_journal',public.generate_payroll_source_journal(
  current_setting('test.pay_fin_settlement')::uuid,NULL)::text,true);
DO $$
DECLARE j uuid:=current_setting('test.pay_fin_settlement_journal')::uuid;
BEGIN
  IF (SELECT sum(debit) FROM public.journal_entry_lines WHERE journal_entry_id=j)<>187.35
    OR (SELECT sum(credit) FROM public.journal_entry_lines WHERE journal_entry_id=j)<>187.35 THEN
     RAISE EXCEPTION 'Net payment did not match the immutable payroll result';
  END IF;
  UPDATE public.journal_entries SET status='submitted' WHERE id=j;
END $$;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000002',true);
UPDATE public.journal_entries SET status='posted' WHERE id=current_setting('test.pay_fin_settlement_journal')::uuid;
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
UPDATE public.payroll_runs SET status='reconciled' WHERE id='40f00000-0000-4000-8000-000000000035';
UPDATE public.payroll_runs SET status='reversed',reversed_at=now() WHERE id='40f00000-0000-4000-8000-000000000035';
UPDATE public.payroll_runs SET status='finalized',finalized_at=now() WHERE id='40f00000-0000-4000-8000-000000000036';
UPDATE public.payroll_runs SET status='payment_cancelled',cancelled_at=now() WHERE id='40f00000-0000-4000-8000-000000000036';

DO $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM private.budget_allocations WHERE id='40f00000-0000-4000-8000-000000000031'
     AND reserved=0 AND committed=0 AND spent=0) THEN RAISE EXCEPTION 'Reversal/cancellation did not restore budget once'; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.payroll_financial_events WHERE run_id='40f00000-0000-4000-8000-000000000036'
    AND voided_at IS NOT NULL AND kind='payroll_accrual') THEN RAISE EXCEPTION 'Unbooked accrual was not cancelled'; END IF;
  IF (SELECT count(*) FROM private.payroll_financial_events r JOIN private.payroll_financial_events o ON o.id=r.original_event_id
    WHERE r.run_id='40f00000-0000-4000-8000-000000000035' AND r.journal_amount=o.journal_amount
    AND r.lines=(SELECT jsonb_agg(jsonb_build_object('account_id',x.item->'account_id','debit',x.item->'credit',
                      'credit',x.item->'debit') ORDER BY x.n)
                 FROM jsonb_array_elements(o.lines) WITH ORDINALITY x(item,n))) <> 2 THEN
    RAISE EXCEPTION 'Reversal was not an exact mirror of the accrual and settlement';
  END IF;
END $$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE r record; j uuid;
BEGIN
  FOR r IN SELECT value AS event FROM jsonb_array_elements(
      public.payroll_finance_workspace('40f00000-0000-4000-8000-000000000035')->'events')
    WHERE value->>'kind' IN ('payroll_accrual_reversal','payroll_settlement_reversal')
  LOOP
    j:=public.generate_payroll_source_journal((r.event->>'id')::uuid,NULL);
    PERFORM set_config('test.'||(r.event->>'kind'),j::text,true);
    UPDATE public.journal_entries SET status='submitted' WHERE id=j;
  END LOOP;
END $$;
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000002',true);
UPDATE public.journal_entries SET status='posted' WHERE id IN (
 current_setting('test.payroll_accrual_reversal')::uuid,current_setting('test.payroll_settlement_reversal')::uuid);
SELECT set_config('request.jwt.claim.sub','40f00000-0000-4000-8000-000000000001',true);
DO $$
BEGIN
  IF (SELECT count(*) FROM jsonb_array_elements(public.payroll_finance_workspace(
      '40f00000-0000-4000-8000-000000000035')->'events') WHERE value->>'status'='reversed')<>2 THEN
    RAISE EXCEPTION 'Posted corrective journals did not reconcile against both originals';
  END IF;
END $$;
RESET ROLE;
-- The native trigger tests above cover an actual same-day reversal. Shift the
-- timestamp in this synthetic snapshot only, to exercise a reversal in a
-- later reporting window independently of the date the CI suite runs.
UPDATE public.payroll_runs SET settled_at=settled_at-interval '1 day'
 WHERE id='40f00000-0000-4000-8000-000000000035';
SET LOCAL ROLE authenticated;
DO $history$
DECLARE result jsonb; n integer; a jsonb; b jsonb; settled_on date:=(now() AT TIME ZONE 'UTC')::date-1;
 reversed_on date:=(now() AT TIME ZONE 'UTC')::date;
BEGIN
 a:=jsonb_build_object('start_date',settled_on,'end_date',settled_on,'org_unit_id','40f00000-0000-4000-8000-000000000010');
 b:=jsonb_build_object('start_date',reversed_on,'end_date',reversed_on,'org_unit_id','40f00000-0000-4000-8000-000000000010');
 FOREACH n IN ARRAY ARRAY[38,39,40,41,42,43] LOOP
  result:=public.get_operational_report_page(n,a,100,0);
  IF (result->>'count')::int IS DISTINCT FROM 1 OR result->'rows'->0->>'event' IS DISTINCT FROM 'settlement'
   OR (COALESCE(result->'rows'->0->>'amount',result->'rows'->0->>'net_pay'))::numeric IS DISTINCT FROM
      (CASE n WHEN 40 THEN 20.05 WHEN 41 THEN 13.20 WHEN 42 THEN 10.05 ELSE 187.35 END)
   THEN RAISE EXCEPTION 'A later reversal changed original Payroll report %: %',n,result; END IF;
  result:=public.get_operational_report_page(n,b,100,0);
  IF (result->>'count')::int IS DISTINCT FROM 1 OR result->'rows'->0->>'event' IS DISTINCT FROM 'payroll_reversal'
   OR (COALESCE(result->'rows'->0->>'amount',result->'rows'->0->>'net_pay'))::numeric IS DISTINCT FROM
    (CASE n WHEN 40 THEN -20.05 WHEN 41 THEN -13.20 WHEN 42 THEN -10.05 ELSE -187.35 END)
   THEN RAISE EXCEPTION 'Payroll report % did not show exactly one reversal and exclude an unsettled cancellation: %',n,result; END IF;
 END LOOP;
END
$history$;
RESET ROLE;
ROLLBACK;
