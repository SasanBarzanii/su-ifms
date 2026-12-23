\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('eeeeeeee-2000-4000-8000-00000000000'||i)::uuid,'authenticated','authenticated',
 'expense-correction-'||i||'@example.invalid','','{}','{}',now(),now() FROM generate_series(1,4) i;

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference) VALUES
 ('expenses.options','Expenses','Synthetic correction options',
  '{"categories":[{"value":"Utilities","label":"Utilities"}],"currencies":[{"value":"EUR","label":"Euro"}],"payment_methods":[{"value":"cash","label":"Cash"}]}',
  'json',CURRENT_DATE-1,1,'active','eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYNTHETIC-1');
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference) VALUES
 ('expenses.workflow','Expenses','Synthetic accrual options',
  '{"currencies":{"EUR":{"tax_percent":0,"fixed_fee":0,"high_approval_from":null,"reimbursement_max":null}},
   "recognition":"accrual","rounding":"exact","invoice_match":"order_optional","allow_partial_payments":true,
   "allow_prior_payment_date":false,"require_supporting_document":true,"require_reimbursement_evidence":true}',
  'json',CURRENT_DATE-1,1,'active','eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYNTHETIC-2'),
 ('budget.options','Budget','Synthetic required expense control',
  '{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"EUR":{"high_approval_from":null}},
    "procurement_control":"disabled","expense_control":"required","enforce_spending_limit":true,
    "allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}',
  'json',CURRENT_DATE-1,1,'active','eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYNTHETIC-3');

INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('eeeeeeee-2000-4000-8000-000000000010','SYN-CORR-EXP','Synthetic expense','expense','debit',true,true),
 ('eeeeeeee-2000-4000-8000-000000000011','SYN-CORR-PAY','Synthetic payable','liability','credit',true,true),
 ('eeeeeeee-2000-4000-8000-000000000012','SYN-CORR-CASH','Synthetic cash','asset','debit',true,true);
INSERT INTO public.accounting_periods(period_name,financial_year,period_type,start_date,end_date,status)
VALUES('Synthetic correction period',extract(year from CURRENT_DATE)::text,'monthly',
 date_trunc('month',CURRENT_DATE)::date,(date_trunc('month',CURRENT_DATE)+INTERVAL '1 month - 1 day')::date,'open');
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference) VALUES
 ('expenses.accounting_mappings','Expenses','Synthetic journal mappings',
  '{"ledger_currency":"EUR","posting_date_rule":"open_period_date","mappings":[
   {"event":"expense_recognition","currency":"EUR","debit_account_id":"eeeeeeee-2000-4000-8000-000000000010","credit_account_id":"eeeeeeee-2000-4000-8000-000000000011"},
   {"event":"expense_payment","currency":"EUR","debit_account_id":"eeeeeeee-2000-4000-8000-000000000011","credit_account_id":"eeeeeeee-2000-4000-8000-000000000012"}]}',
  'json',CURRENT_DATE-1,1,'active','eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYNTHETIC-4');
INSERT INTO private.budget_allocations(id,fiscal_year,account_id,currency,allocated,revision)
 VALUES('eeeeeeee-2000-4000-8000-000000000020',extract(year FROM CURRENT_DATE)::int,'eeeeeeee-2000-4000-8000-000000000010','EUR',500,1);
INSERT INTO public.permissions(module,action,description) VALUES
 ('accounting','view','Synthetic correction test'),('accounting','create','Synthetic correction test'),
 ('accounting','approve','Synthetic correction test'),('procurement','view','Synthetic correction test'),
 ('reports','view','Synthetic correction test'),('reports','view_procurement','Synthetic correction test') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('expense-correction-makers-test','Synthetic expense correction roles');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='expense-correction-makers-test' AND ((p.module='expenses' AND p.action IN
 ('view','create','submit','approve','pay','confirm_payment','request_correction','decide_correction','record_correction','confirm_correction'))
 OR (p.module='accounting' AND p.action IN ('view','create','approve'))
 OR (p.module,p.action) IN (('procurement','view'),('reports','view'),('reports','view_procurement')));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT u.id,r.id FROM auth.users u JOIN public.roles r ON r.name='expense-correction-makers-test'
 WHERE u.email LIKE 'expense-correction-%@example.invalid' AND u.email<>'expense-correction-4@example.invalid';

INSERT INTO public.suppliers(id,supplier_code,supplier_name,created_by)
VALUES('eeeeeeee-2000-4000-8000-000000000099','SYN-CORR-SUPPLIER','Synthetic expense correction supplier',
 'eeeeeeee-2000-4000-8000-000000000001');

-- Invalid active policy must not be approved. Fixture tests missing policy before installing an approved version.
DO $policy$
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
   created_by,approved_by,approved_at,approval_reference) VALUES
  ('expenses.corrections','Expenses','Invalid synthetic settings','{"allow_recovery":true}','json',CURRENT_DATE,1,'active',
   'eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYN-INVALID');
  RAISE EXCEPTION 'Incomplete correction policy was activated';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_policy' THEN RAISE; END IF;
 END;
END $policy$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-2000-4000-8000-000000000001',true);
DO $before_policy$
DECLARE expense uuid; payment uuid; maker text:='eeeeeeee-2000-4000-8000-000000000001'; checker text:='eeeeeeee-2000-4000-8000-000000000002';
BEGIN
 expense:=public.create_configured_expense_record('SYN-CORRECTION-EXP','supplier_invoice','Utilities','Synthetic expense record',CURRENT_DATE,NULL,
   100,'EUR','eeeeeeee-2000-4000-8000-000000000099',NULL,'SYN-CORR-INVOICE','SYN-EVIDENCE','eeeeeeee-2000-4000-8000-000000000020');
 PERFORM public.transition_expense_record(expense,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.transition_expense_record(expense,'approve',NULL);
 payment:=public.record_expense_payment(expense,100,'EUR',CURRENT_DATE,'cash','SYN-ORIGINAL',NULL);
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'request',
   jsonb_build_object('amount','10.00','mode','recovery','reason','adjust','reference','SYN-BEFORE','request_key',gen_random_uuid()));
  RAISE EXCEPTION 'Pending payment accepted a correction';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_requires_settlement' THEN RAISE; END IF;
 END;
 PERFORM public.decide_expense_payment(expense,payment,'confirmed','SYN-ORIGINAL-CONFIRMED');
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'request',
   jsonb_build_object('amount','10.00','mode','recovery','reason','adjust','reference','SYN-BEFORE','request_key',gen_random_uuid()));
  RAISE EXCEPTION 'Missing correction policy was ignored';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_policy' THEN RAISE; END IF;
 END;
END $before_policy$;
RESET ROLE;

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference) VALUES
 ('expenses.corrections','Expenses','Synthetic correction settings',
  '{"allow_recovery":true,"allow_reissue":true,"allow_partial":true,"recovery_budget_mode":"release",
  "partial_journal_rounding":"exact","journal_date_rule":"open_period_date"}',
  'json',CURRENT_DATE,1,'active','eeeeeeee-2000-4000-8000-000000000001','eeeeeeee-2000-4000-8000-000000000002',now(),'SYNTHETIC-5');

SET LOCAL ROLE authenticated;
DO $correction_test$
DECLARE
 maker text:='eeeeeeee-2000-4000-8000-000000000001'; checker text:='eeeeeeee-2000-4000-8000-000000000002';
 settler text:='eeeeeeee-2000-4000-8000-000000000003'; outsider text:='eeeeeeee-2000-4000-8000-000000000004';
 expense uuid; payment uuid; recovery uuid; reissue uuid; replacement uuid; rejected uuid; failed uuid; original_gl uuid; recognition_gl uuid;
 returned_gl uuid; released_gl uuid; reissue_gl uuid; replacement_gl uuid; retry jsonb; data jsonb; payload jsonb; ref jsonb; report jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 SELECT id INTO STRICT expense FROM public.expense_records WHERE reference_number='SYN-CORRECTION-EXP';
 SELECT id INTO STRICT payment FROM public.expense_payments WHERE expense_record_id=expense;
 recognition_gl:=public.generate_source_journal('expense_recognition',expense);
 UPDATE public.journal_entries SET status='submitted' WHERE id=recognition_gl;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=recognition_gl;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 original_gl:=public.generate_source_journal('expense_payment',payment);
 UPDATE public.journal_entries SET status='submitted' WHERE id=original_gl;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=original_gl;

 PERFORM set_config('request.jwt.claim.sub',outsider,true);
 BEGIN
  PERFORM public.read_expense_corrections(expense,payment,0);
  RAISE EXCEPTION 'Unprivileged role read correction history';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 BEGIN
  PERFORM 1 FROM private.expense_payment_corrections;
  RAISE EXCEPTION 'Authenticated caller directly read the correction table';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 payload:=jsonb_build_object('amount','60.00','mode','recovery','reason','Synthetic recovery','reference','SYN-REQ-1','request_key',gen_random_uuid());
 recovery:=public.change_expense_correction(expense,payment,'request',payload);
 IF public.change_expense_correction(expense,payment,'request',payload)<>recovery THEN RAISE EXCEPTION 'Request was not idempotent'; END IF;
 ref:=jsonb_build_object('correction_id',recovery,'reference','SYN-DECISION');
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'approve',ref);
  RAISE EXCEPTION 'Maker approved their own correction';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'request',payload||jsonb_build_object('amount','40.01','request_key',gen_random_uuid()));
  RAISE EXCEPTION 'Original payment was over-reserved';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_limit' THEN RAISE; END IF;
 END;
 rejected:=public.change_expense_correction(expense,payment,'request',payload||
   jsonb_build_object('amount','10.00','request_key',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.change_expense_correction(expense,payment,'reject',ref||jsonb_build_object('correction_id',rejected));
 PERFORM public.change_expense_correction(expense,payment,'approve',ref);
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'record',ref||jsonb_build_object('effective_on',CURRENT_DATE));
  RAISE EXCEPTION 'Approver also recorded the recovery';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 PERFORM public.change_expense_correction(expense,payment,'record',ref||jsonb_build_object('reference','SYN-RETURN-1','effective_on',CURRENT_DATE));
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'confirm',ref||jsonb_build_object('reference','SYN-BAD','effective_on',CURRENT_DATE));
  RAISE EXCEPTION 'Recorder confirmed their own recovery';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.generate_expense_correction_journals(expense,payment,recovery,NULL);
  RAISE EXCEPTION 'Accounting effect before settlement';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_transition' THEN RAISE; END IF;
 END;
 PERFORM set_config('request.jwt.claim.sub',settler,true);
 PERFORM public.change_expense_correction(expense,payment,'confirm',ref||jsonb_build_object('reference','SYN-CLEAR-1','effective_on',CURRENT_DATE));
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 data:=public.generate_expense_correction_journals(expense,payment,recovery,NULL);
 retry:=public.generate_expense_correction_journals(expense,payment,recovery,NULL);
 IF data IS DISTINCT FROM retry THEN RAISE EXCEPTION 'Journal generation was not idempotent'; END IF;
 returned_gl:=(data->>'payment_journal_id')::uuid;
 released_gl:=(data->>'recognition_journal_id')::uuid;
 IF NOT EXISTS(SELECT 1 FROM public.journal_entry_lines WHERE journal_entry_id=returned_gl
     AND account_id='eeeeeeee-2000-4000-8000-000000000012' AND debit=60)
 OR NOT EXISTS(SELECT 1 FROM public.journal_entry_lines WHERE journal_entry_id=released_gl
     AND account_id='eeeeeeee-2000-4000-8000-000000000010' AND credit=60) THEN
  RAISE EXCEPTION 'Recovery did not reverse original accrual and payment accounts exactly';
 END IF;
 UPDATE public.journal_entries SET status='submitted' WHERE id IN (returned_gl,released_gl);
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id IN (returned_gl,released_gl);

 PERFORM set_config('request.jwt.claim.sub',maker,true);
 failed:=public.change_expense_correction(expense,payment,'request',payload||
   jsonb_build_object('amount','40.00','request_key',gen_random_uuid(),'reference','SYN-FAILED-REQ'));
 ref:=jsonb_build_object('correction_id',failed,'reference','SYN-FAILED-DECISION');
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.change_expense_correction(expense,payment,'approve',ref);
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 BEGIN
  PERFORM public.change_expense_correction(expense,payment,'record',ref||jsonb_build_object('reference','syn-return-1','effective_on',CURRENT_DATE));
  RAISE EXCEPTION 'Execution reused a prior transaction reference';
 EXCEPTION WHEN unique_violation THEN NULL;
 END;
 PERFORM public.change_expense_correction(expense,payment,'record',ref||jsonb_build_object('reference','SYN-FAILED-ATTEMPT','effective_on',CURRENT_DATE));
 PERFORM set_config('request.jwt.claim.sub',settler,true);
 PERFORM public.change_expense_correction(expense,payment,'fail',ref||jsonb_build_object('reference','SYN-FAILED-RETURN','effective_on',CURRENT_DATE));
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 reissue:=public.change_expense_correction(expense,payment,'request',payload||
   jsonb_build_object('amount','40.00','mode','reissue','request_key',gen_random_uuid(),'reference','SYN-REQ-2'));
 ref:=jsonb_build_object('correction_id',reissue,'reference','SYN-DECISION-2');
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.change_expense_correction(expense,payment,'approve',ref);
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 PERFORM public.change_expense_correction(expense,payment,'record',ref||jsonb_build_object('reference','SYN-RETURN-2','effective_on',CURRENT_DATE));
 PERFORM set_config('request.jwt.claim.sub',settler,true);
 PERFORM public.change_expense_correction(expense,payment,'confirm',ref||jsonb_build_object('reference','SYN-CLEAR-2','effective_on',CURRENT_DATE));
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 BEGIN
  PERFORM public.record_expense_payment(expense,1,'EUR',CURRENT_DATE,'cash','SYN-UNLINKED',NULL);
  RAISE EXCEPTION 'An unlinked payment bypassed replacement restrictions';
 EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'expense_payment_balance' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.record_expense_replacement_payment(expense,payment,reissue,40.01,'EUR',CURRENT_DATE,'cash','SYN-HIGH-REISSUE');
  RAISE EXCEPTION 'Replacement payment exceeded authorized returned funds';
 EXCEPTION WHEN invalid_parameter_value THEN IF SQLERRM<>'expense_payment_balance' THEN RAISE; END IF;
 END;
 replacement:=public.record_expense_replacement_payment(expense,payment,reissue,40,'EUR',CURRENT_DATE,'cash','SYN-REPLACEMENT');
 IF public.record_expense_replacement_payment(expense,payment,reissue,40,'EUR',CURRENT_DATE,'cash','SYN-REPLACEMENT')<>replacement THEN
  RAISE EXCEPTION 'Replacement retry was not idempotent';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',settler,true);
 PERFORM public.decide_expense_payment(expense,replacement,'confirmed','SYN-REPLACEMENT-CLEAR');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 BEGIN
  PERFORM public.generate_source_journal('expense_payment',replacement);
  RAISE EXCEPTION 'Replacement journal preceded the cash return journal';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_correction_original_journal' THEN RAISE; END IF;
 END;
 data:=public.generate_expense_correction_journals(expense,payment,reissue,NULL);
 IF data->>'recognition_journal_id' IS NOT NULL THEN RAISE EXCEPTION 'Reissue incorrectly reversed recognition'; END IF;
 reissue_gl:=(data->>'payment_journal_id')::uuid;
 UPDATE public.journal_entries SET status='submitted' WHERE id=reissue_gl;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=reissue_gl;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 replacement_gl:=public.generate_source_journal('expense_payment',replacement);
 report:=public.get_operational_report_page(26,jsonb_build_object('start_date',CURRENT_DATE,'end_date',CURRENT_DATE),10,0);
 IF (report->>'count')::int IS DISTINCT FROM 4
    OR (report->'totals'->'source_by_currency'->>'EUR')::numeric IS DISTINCT FROM 40
    OR (report->'totals'->'posted_by_currency'->>'EUR')::numeric IS DISTINCT FROM 0
    OR (SELECT count(*) FROM jsonb_array_elements(report->'rows') x WHERE x->>'event'='confirmed_return' AND (x->>'amount')::numeric<0)<>2 THEN
  RAISE EXCEPTION 'Supplier settlement report did not reconcile signed returns and the unposted replacement: %',report;
 END IF;
 UPDATE public.journal_entries SET status='submitted' WHERE id=replacement_gl;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=replacement_gl;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 report:=public.get_operational_report_page(26,jsonb_build_object('start_date',CURRENT_DATE,'end_date',CURRENT_DATE),10,0);
 IF (report->'totals'->'posted_by_currency'->>'EUR')::numeric IS DISTINCT FROM 40 THEN
  RAISE EXCEPTION 'Supplier posted cash did not reconcile after replacement, recovery, and separately confirmed returns';
 END IF;
 data:=public.read_expense_corrections(expense,payment,0);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(data->'corrections') a
  WHERE a->>'id'=reissue::text AND a->>'replacement_confirmed'='40.00'
    AND a->'journals'->0->>'status'='posted') THEN RAISE EXCEPTION 'Read entry point did not reconcile the linked reissue'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.expense_payments WHERE id=payment AND amount=100)
 OR NOT EXISTS(SELECT 1 FROM public.expense_payment_decisions WHERE payment_id=payment AND decision='confirmed')
 OR NOT EXISTS(SELECT 1 FROM public.journal_entries WHERE id=original_gl AND status='posted') THEN
  RAISE EXCEPTION 'An original accounting or payment record changed';
 END IF;
END $correction_test$;
RESET ROLE;
DO $budget_test$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.budget_allocations WHERE id='eeeeeeee-2000-4000-8000-000000000020' AND spent=40)
 OR NOT EXISTS(SELECT 1 FROM private.budget_source_events s JOIN private.budget_source_events orig ON orig.id=s.parent_event_id
   WHERE s.action='recover_spend' AND s.amount=60 AND orig.action='spend_direct' AND orig.amount=100) THEN
  RAISE EXCEPTION 'Budget recovery did not release exactly the confirmed permanent recovery';
 END IF;
END $budget_test$;
ROLLBACK;
