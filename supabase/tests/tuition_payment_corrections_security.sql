
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('cccccccc-6000-4000-8000-000000000041','authenticated','authenticated','tuition-correction-maker@example.invalid','','{}','{}',now(),now()),
 ('cccccccc-6000-4000-8000-000000000042','authenticated','authenticated','tuition-correction-approver@example.invalid','','{}','{}',now(),now()),
 ('cccccccc-6000-4000-8000-000000000043','authenticated','authenticated','tuition-correction-viewer@example.invalid','','{}','{}',now(),now());

-- Synthetic academic options for this suite; no institutional values are seeded.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES (
 'student_finance.academic_options','Student Finance','Synthetic academic test options',
 $academic${"study_levels":[{"value":"Bachelor"}],"study_modes":[{"value":"morning"}]}$academic$,
 'json',DATE '2000-01-01',1,'active','cccccccc-6000-4000-8000-000000000041','cccccccc-6000-4000-8000-000000000042',now(),'SYNTHETIC-ACADEMIC-OPTIONS'
);


INSERT INTO public.permissions(module,action,description) VALUES
 ('tuition','view','test'),('tuition','manage_schedules','test'),('tuition','approve_schedules','test'),
 ('tuition','approve_plans','test'),('tuition','create_accounts','test'),('tuition','record_payments','test'),
 ('tuition','request_payment_corrections','test'),('tuition','approve_payment_corrections','test'),
 ('tuition','record_payment_correction_execution','test'),('tuition','confirm_payment_correction_settlement','test'),
 ('accounting','view','test'),('accounting','create','test'),('accounting','edit','test'),('accounting','approve','test'),
 ('reports','view','test'),('reports','view_student_finance','test'),
 ('student_finance','view','test'),('student_finance','create','test'),('student_finance','manage_enrollments','test')
ON CONFLICT(module,action) DO NOTHING;

INSERT INTO public.roles(name,description) VALUES
 ('tuition-correction-maker-test','synthetic correction requester and self-approval tester'),
 ('tuition-correction-approver-test','synthetic independent correction approver'),
 ('tuition-correction-viewer-test','synthetic view-only user');

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='tuition-correction-maker-test'
 AND ((p.module='tuition' AND p.action IN('view','manage_schedules','create_accounts','record_payments','request_payment_corrections','approve_payment_corrections','record_payment_correction_execution','confirm_payment_correction_settlement'))
  OR (p.module='student_finance' AND p.action IN('view','create','manage_enrollments')));
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='tuition-correction-approver-test'
 AND ((p.module='tuition' AND p.action IN('view','approve_schedules','approve_plans','approve_payment_corrections','confirm_payment_correction_settlement'))
  OR (p.module='student_finance' AND p.action='view'));
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='tuition-correction-viewer-test'
 AND ((p.module='tuition' AND p.action='view') OR (p.module='student_finance' AND p.action='view'));

INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-6000-4000-8000-000000000041',id FROM public.roles WHERE name='tuition-correction-maker-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-6000-4000-8000-000000000042',id FROM public.roles WHERE name='tuition-correction-approver-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-6000-4000-8000-000000000043',id FROM public.roles WHERE name='tuition-correction-viewer-test';

-- Synthetic policy values exist only inside this rolled-back test transaction.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES
 ('tuition.options','Student Finance','Synthetic payment options',
  '{"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}',
  'json',DATE '2026-12-01',9901,'active',
  'cccccccc-6000-4000-8000-000000000041','cccccccc-6000-4000-8000-000000000042',now(),'SYNTHETIC-TUITION-OPTIONS'),
 ('tuition.payment_corrections','Student Finance','Synthetic payment-correction policy',
  '{"request_types":["refund","payment_reversal","receipt_void"],"refund_methods":["cash","bank_transfer"],"refund_reasons":["overpayment","student_withdrawal"],"reversal_reasons":["duplicate_payment","incorrect_payment_record"],"receipt_void_reasons":["duplicate_receipt","printing_error"],"require_policy_reference":false,"require_supporting_document":false,"require_settlement_evidence":false,"refund_effective_stage":"settlement_confirmation","reversal_effective_stage":"settlement_confirmation","allow_partial_refunds":true,"allow_multiple_refunds":true,"allow_refund_after_period_close":false,"allow_reversal_after_period_close":false,"allow_receipt_void_after_period_close":false}',
  'json',DATE '2026-12-01',9902,'active',
  'cccccccc-6000-4000-8000-000000000041','cccccccc-6000-4000-8000-000000000042',now(),'SYNTHETIC-PAYMENT-CORRECTIONS');

DO $invalid_policy$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(
   setting_key,category,label,value_text,value_type,effective_from,version,status,
   created_by,approved_by,approved_at,approval_reference
  ) VALUES(
   'tuition.payment_corrections','Student Finance','Invalid synthetic correction policy',
   '{"request_types":[],"require_policy_reference":false,"require_supporting_document":false}',
   'json',DATE '2026-12-01',9903,'active',
   'cccccccc-6000-4000-8000-000000000041','cccccccc-6000-4000-8000-000000000042',now(),'SYNTHETIC-INVALID'
  );
 EXCEPTION WHEN check_violation THEN v_rejected:=true;
 END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'An incomplete payment-correction policy was activated'; END IF;
END;
$invalid_policy$;

INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
VALUES
 ('cccccccc-6000-4000-8000-000000000044','SYN-TUITION-CASH','Synthetic cash','asset','debit',true,true),
 ('cccccccc-6000-4000-8000-000000000045','SYN-TUITION-FEE','Synthetic fee','revenue','credit',true,true);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='tuition-correction-maker-test' AND (p.module,p.action) IN
       (('accounting','view'),('accounting','create'),('accounting','edit'),('accounting','approve'),('policy_settings','manage')))
   OR (r.name='tuition-correction-approver-test' AND (p.module,p.action) IN
       (('accounting','view'),('accounting','approve'),('policy_settings','approve')))
     OR (r.name='tuition-correction-viewer-test' AND (p.module,p.action) = ('accounting','view'))
   OR (r.name IN('tuition-correction-maker-test','tuition-correction-approver-test')
     AND (p.module,p.action) IN (('reports','view'),('reports','view_student_finance')));

SELECT set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);

INSERT INTO public.accounting_periods(
 period_name,financial_year,period_type,start_date,end_date,status,created_by
) VALUES(
 'Synthetic Tuition correction test period','SYNTHETIC-2026','monthly',LEAST(CURRENT_DATE,DATE '2026-12-22'),GREATEST(CURRENT_DATE,DATE '2026-12-22'),'open',
 'cccccccc-6000-4000-8000-000000000041'
);

DO $period$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.accounting_periods WHERE CURRENT_DATE BETWEEN start_date AND end_date AND status='open') THEN
  RAISE EXCEPTION 'The synthetic test period was not created.';
 END IF;
END;
$period$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);

DO $workflow$
DECLARE
 v_student uuid;v_schedule uuid;v_plan uuid;v_account uuid;v_installment uuid;
 v_payments uuid[]:=ARRAY[]::uuid[];v_id uuid;v_req1 uuid;v_req2 uuid;v_reversal uuid;v_void uuid;v_cancel uuid;v_reject uuid;
 v_report jsonb; v_register jsonb;v_receipt jsonb;v_receipts jsonb;v_requests jsonb;v_self_denied boolean:=false;
 v_i integer;v_execution uuid;v_settlement uuid;
 v_mapping uuid; v_journal uuid; v_source_rows jsonb;
 report_no integer; report_day date; report_row jsonb; collected numeric; corrected numeric; net numeric;

 -- Anchor the synthetic plan to enrollment rather than the CI runner's date.
 v_enrollment_date constant date := DATE '2026-12-22';
BEGIN
 v_student:=public.create_student_record(
  'TUITION-PAYMENT-CORRECTION-TEST','Payment Correction Test Student',NULL,NULL,NULL,NULL,
  DATE '2026-12-01','2026-2027','Faculty of Science','Computer Science','Bachelor','morning',
  v_enrollment_date,true
 );
 v_schedule:=public.create_tuition_fee_schedule(
  '2026-2027','Faculty of Science','Computer Science','Bachelor','morning',
  4000,'IQD',DATE '2026-12-01',NULL,'Synthetic payment correction test'
 );
 v_plan:=public.create_tuition_installment_plan_version(
  'Payment correction test plan','2026-2027',NULL,
  '[{"percentage":100,"due_date":"2026-12-22","label":"Annual fee"}]'::jsonb,
  v_enrollment_date,NULL,NULL
 );

 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.activate_tuition_fee_schedule(v_schedule,'SYNTHETIC-FEE-APPROVAL');
 PERFORM public.activate_tuition_installment_plan(v_plan,'SYNTHETIC-PLAN-APPROVAL');

 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_account:=public.assess_student_tuition(v_student,v_schedule,v_plan);
 SELECT id INTO v_installment FROM public.tuition_installments WHERE account_id=v_account AND installment_type='scheduled';
 FOR v_i IN 1..4 LOOP
  v_id:=public.record_tuition_payment(v_installment,1000,DATE '2026-12-22','cash','SYNTHETIC-CORRECTION-PAY-'||v_i,gen_random_uuid());
  v_payments:=array_append(v_payments,v_id);
 END LOOP;

 -- Financial source journals use an independently approved mapping and immutable lines.
 IF has_table_privilege('authenticated','private.financial_journal_links','INSERT')
    OR has_function_privilege('anon','public.generate_source_journal(text,uuid,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Source journal privileges permit direct writes or anonymous generation';
 END IF;
 BEGIN
  PERFORM public.generate_source_journal('tuition_receipt',v_payments[1]);
  RAISE EXCEPTION 'Generated a source draft without a mapping';
 EXCEPTION WHEN check_violation THEN
  IF SQLERRM <> 'source_mapping_required' THEN RAISE; END IF;
 END;
 v_mapping:=public.policy_settings_create_draft('tuition.accounting_mappings','Accounting','Synthetic mapping',NULL,
  '{"ledger_currency":"IQD","recognition_basis":"cash","posting_date_rule":"source_date","mappings":[{"event":"tuition_receipt","currency":"IQD","debit_account_id":"cccccccc-6000-4000-8000-000000000044","credit_account_id":"cccccccc-6000-4000-8000-000000000045"}]}',
  'json',DATE '2026-12-01',NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.policy_settings_approve(v_mapping,'SYNTHETIC-MAPPING-APPROVAL');
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000043',true);
 BEGIN
  PERFORM public.generate_source_journal('tuition_receipt',v_payments[1]);
  RAISE EXCEPTION 'A reader generated a source journal';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_journal:=public.generate_source_journal('tuition_receipt',v_payments[1]);
 IF v_journal IS DISTINCT FROM public.generate_source_journal('tuition_receipt',v_payments[1]) THEN
  RAISE EXCEPTION 'Source journal retry created a different draft';
 END IF;
 BEGIN
  UPDATE public.journal_entry_lines SET debit=debit+1 WHERE journal_entry_id=v_journal AND debit>0;
  RAISE EXCEPTION 'Source draft lines were editable';
 EXCEPTION WHEN check_violation THEN NULL;
 END;
 UPDATE public.journal_entries SET status='submitted' WHERE id=v_journal;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 UPDATE public.journal_entries SET status='posted' WHERE id=v_journal;
 v_source_rows:=public.reconcile_source_journals('tuition_receipt',DATE '2026-12-22',DATE '2026-12-22');
 IF NOT EXISTS (SELECT FROM jsonb_array_elements(v_source_rows) x
   WHERE x->>'journal_id'=v_journal::text AND x->>'status'='posted'
      AND (x->>'journal_amount')::numeric=1000 AND x->>'mapping_version'='1') THEN
  RAISE EXCEPTION 'Posted source journal did not reconcile to the original receipt';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);

 -- Refund request: pending does not change the balance.
 v_req1:=public.request_tuition_payment_correction(v_payments[1],'refund',200,'cash','overpayment',
  'Synthetic partial refund request',NULL,NULL,NULL);
 v_register:=public.get_tuition_register(NULL,'2026-2027',NULL,NULL,NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_register->'rows') x
  WHERE x->>'installment_id'=v_installment::text AND x->>'paid_amount'='4000.00') THEN
  RAISE EXCEPTION 'A pending refund changed the Tuition balance';
 END IF;
 BEGIN
  PERFORM public.approve_tuition_payment_correction(v_req1,'SELF-APPROVAL-ATTEMPT');
 EXCEPTION WHEN insufficient_privilege THEN v_self_denied:=true;
 END;
 IF NOT v_self_denied THEN RAISE EXCEPTION 'The requester approved their own payment correction'; END IF;

 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.approve_tuition_payment_correction(v_req1,'SYNTHETIC-REFUND-APPROVAL-1');
 IF public.reconcile_source_journals('tuition_refund',CURRENT_DATE,CURRENT_DATE) <> '[]'::jsonb THEN
  RAISE EXCEPTION 'An approved refund awaiting settlement was available for journal generation';
 END IF;
 v_receipt:=public.get_tuition_receipt(v_payments[1]);
 IF v_receipt->>'receipt_status'<>'refund_pending_settlement' OR COALESCE((v_receipt->>'refunded_amount')::numeric,0)<>0
  OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>1000 THEN
  RAISE EXCEPTION 'Approval alone incorrectly changed the paid balance: %',v_receipt;
 END IF;
 v_receipts:=public.get_tuition_receipt_register(NULL,'2026-2027',NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_receipts->'by_currency') x
  WHERE x->>'currency'='IQD' AND COALESCE((x->>'gross_collected')::numeric,0)=4000
   AND COALESCE((x->>'refunded')::numeric,0)=0 AND COALESCE((x->>'reversed')::numeric,0)=0 AND COALESCE((x->>'net_collected')::numeric,0)=4000) THEN
  RAISE EXCEPTION 'Pending refund approval incorrectly changed receipt-register financial totals: %',v_receipts;
 END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 BEGIN
  PERFORM public.record_tuition_payment_correction_execution(
   (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_req1),
   'SYNTHETIC-FUTURE-EXECUTION',NULL,clock_timestamp()+interval '1 day');
  RAISE EXCEPTION 'A future correction execution was accepted';
 EXCEPTION WHEN invalid_parameter_value THEN
  IF SQLERRM NOT LIKE 'Tuition correction execution must not be in the future%' THEN RAISE; END IF;
 END;
 v_self_denied:=false;
 v_execution:=public.record_tuition_payment_correction_execution(
  (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_req1),
  'SYNTHETIC-REFUND-EXECUTION-1',NULL,now());
 BEGIN
  PERFORM public.confirm_tuition_payment_correction_settlement(v_execution,'confirmed','SELF-SETTLEMENT-ATTEMPT',NULL);
 EXCEPTION WHEN insufficient_privilege THEN v_self_denied:=true;
 END;
 IF NOT v_self_denied THEN RAISE EXCEPTION 'The execution recorder confirmed their own settlement'; END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 v_settlement:=public.confirm_tuition_payment_correction_settlement(v_execution,'confirmed','SYNTHETIC-SETTLEMENT-1',NULL);
 v_receipt:=public.get_tuition_receipt(v_payments[1]);
 IF v_receipt->>'receipt_status'<>'partially_refunded' OR COALESCE((v_receipt->>'refunded_amount')::numeric,0)<>200
  OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>800 THEN
  RAISE EXCEPTION 'Confirmed partial refund totals or status are incorrect: %',v_receipt;
 END IF;

 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_req2:=public.request_tuition_payment_correction(v_payments[1],'refund',800,'bank_transfer','student_withdrawal',
  'Synthetic final refund request',NULL,NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.approve_tuition_payment_correction(v_req2,'SYNTHETIC-REFUND-APPROVAL-2');
 v_receipt:=public.get_tuition_receipt(v_payments[1]);
 IF v_receipt->>'receipt_status'<>'partially_refunded_pending_settlement' OR COALESCE((v_receipt->>'refunded_amount')::numeric,0)<>200
  OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>800 THEN
  RAISE EXCEPTION 'Second refund approval changed the balance before settlement: %',v_receipt;
 END IF;
 v_receipts:=public.get_tuition_receipt_register(NULL,'2026-2027',NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_receipts->'by_currency') x
  WHERE x->>'currency'='IQD' AND COALESCE((x->>'gross_collected')::numeric,0)=4000
   AND COALESCE((x->>'refunded')::numeric,0)=200 AND COALESCE((x->>'reversed')::numeric,0)=0 AND COALESCE((x->>'net_collected')::numeric,0)=3800) THEN
  RAISE EXCEPTION 'Pending second refund incorrectly changed receipt-register financial totals: %',v_receipts;
 END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_execution:=public.record_tuition_payment_correction_execution(
  (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_req2),
  'SYNTHETIC-REFUND-EXECUTION-2',NULL,now()-interval '1 minute');
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.confirm_tuition_payment_correction_settlement(v_execution,'confirmed','SYNTHETIC-SETTLEMENT-2',NULL);
 v_receipt:=public.get_tuition_receipt(v_payments[1]);
 IF v_receipt->>'receipt_status'<>'refunded' OR COALESCE((v_receipt->>'refunded_amount')::numeric,0)<>1000
  OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>0 THEN
  RAISE EXCEPTION 'Full refund settlement totals or status are incorrect: %',v_receipt;
 END IF;

 -- A payment reversal removes the full payment from the net Tuition balance.
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_reversal:=public.request_tuition_payment_correction(v_payments[2],'payment_reversal',NULL,NULL,'duplicate_payment',
  'Synthetic duplicate payment reversal',NULL,NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.approve_tuition_payment_correction(v_reversal,'SYNTHETIC-REVERSAL-APPROVAL');
 v_receipt:=public.get_tuition_receipt(v_payments[2]);
 IF v_receipt->>'receipt_status'<>'reversal_pending_settlement' OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>1000 THEN
  RAISE EXCEPTION 'Payment reversal approval changed the balance before settlement';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_execution:=public.record_tuition_payment_correction_execution(
  (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_reversal),
  'SYNTHETIC-REVERSAL-EXECUTION',NULL,now());
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.confirm_tuition_payment_correction_settlement(v_execution,'failed','SYNTHETIC-FAILED',NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 BEGIN
  PERFORM public.record_tuition_payment_correction_execution(
   (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_reversal),
   'SYNTHETIC-REVERSAL-EXECUTION',NULL,now());
  RAISE EXCEPTION 'A replay created another execution with the same reference';
 EXCEPTION WHEN unique_violation THEN NULL;
 END;
 v_execution:=public.record_tuition_payment_correction_execution(
  (SELECT id FROM public.tuition_payment_correction_events WHERE request_id=v_reversal),
  'SYNTHETIC-REVERSAL-RETRY',NULL,now());
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.confirm_tuition_payment_correction_settlement(v_execution,'confirmed','SYNTHETIC-REVERSAL-SETTLEMENT',NULL);
 v_receipt:=public.get_tuition_receipt(v_payments[2]);
 IF v_receipt->>'receipt_status'<>'reversed' OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>0 THEN
  RAISE EXCEPTION 'Confirmed payment reversal did not reverse the receipt net amount';
 END IF;

 -- Receipt void invalidates the document only; it does not reverse the payment.
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_void:=public.request_tuition_payment_correction(v_payments[3],'receipt_void',NULL,NULL,'duplicate_receipt',
  'Synthetic receipt document void',NULL,NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.approve_tuition_payment_correction(v_void,'SYNTHETIC-VOID-APPROVAL');
 v_receipt:=public.get_tuition_receipt(v_payments[3]);
 IF v_receipt->>'receipt_status'<>'voided' OR COALESCE((v_receipt->>'net_amount')::numeric,0)<>1000 THEN
  RAISE EXCEPTION 'Receipt void changed the payment balance or status incorrectly';
 END IF;

 -- Cancellation and rejection leave the original payment intact and create no event.
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 v_cancel:=public.request_tuition_payment_correction(v_payments[4],'receipt_void',NULL,NULL,'printing_error',
  'Synthetic cancellation request',NULL,NULL,NULL);
 PERFORM public.cancel_tuition_payment_correction(v_cancel);
 v_reject:=public.request_tuition_payment_correction(v_payments[4],'payment_reversal',NULL,NULL,'incorrect_payment_record',
  'Synthetic rejection request',NULL,NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.reject_tuition_payment_correction(v_reject,'SYNTHETIC-REJECTION','Synthetic rejection reason');

 v_register:=public.get_tuition_register(NULL,'2026-2027',NULL,NULL,NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_register->'rows') x
  WHERE x->>'installment_id'=v_installment::text AND x->>'paid_amount'='2000.00' AND x->>'outstanding_amount'='2000.00') THEN
  RAISE EXCEPTION 'Net Tuition balance did not account for refunds and reversals correctly: %',v_register;
 END IF;
 v_report:=public.get_tuition_financial_report_page(19,NULL,NULL,'2026-2027',1,0);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_report->'rows') x WHERE x->>'row_id'=v_installment::text
   AND (x->>'outstanding_amount')::numeric=2000)
   OR (v_report->'totals'->>'collected')::numeric IS DISTINCT FROM 2000 THEN
  RAISE EXCEPTION 'The outstanding report did not agree with the correction-aware Tuition register: %',v_report;
 END IF;
 v_report:=public.get_tuition_financial_report_page(17,NULL,NULL,'2026-2027',1,0);
 IF (v_report->'totals'->>'collected')::numeric IS DISTINCT FROM 2000 THEN
  RAISE EXCEPTION 'Collections report totals did not net all effective movements across pages: %',v_report;
 END IF;
 v_report:=public.get_tuition_financial_report_page(23,NULL,NULL,'2026-2027',1,0);
 IF (v_report->>'count')::integer<>4 OR jsonb_array_length(v_report->'rows')<>1
   OR (v_report->'totals'->>'collected')::numeric IS DISTINCT FROM 2000 THEN
  RAISE EXCEPTION 'Receipt pagination/correction totals did not reconcile: %',v_report;
 END IF;


 -- Compare all operational Tuition movement reports with the receipt
 -- register, using both the original receipt day and the correction day.
 FOREACH report_no IN ARRAY ARRAY[15,20,21,22] LOOP
  collected:=0; corrected:=0; net:=0;
  FOR report_day IN SELECT DISTINCT d FROM unnest(ARRAY[DATE '2026-12-22',CURRENT_DATE]) d LOOP
   v_report:=public.get_operational_report_page(report_no,jsonb_build_object('start_date',report_day,'end_date',report_day),100,0);
   FOR report_row IN SELECT value FROM jsonb_array_elements(v_report->'rows') LOOP
    IF report_row->>'currency' IS DISTINCT FROM 'IQD' OR report_row->>'dimension' IS DISTINCT FROM
      (CASE report_no WHEN 20 THEN 'Faculty of Science' WHEN 21 THEN 'Computer Science'
        WHEN 22 THEN '2026-2027' ELSE to_char(report_day,'YYYY-MM') END) THEN
     RAISE EXCEPTION 'Tuition report % lost its recorded dimension or currency: %',report_no,report_row;
    END IF;
    collected:=collected+(report_row->>'collected_amount')::numeric;
    corrected:=corrected+(report_row->>'corrected_amount')::numeric;
    net:=net+(report_row->>'net_collected')::numeric;
   END LOOP;
  END LOOP;
  IF collected IS DISTINCT FROM 4000 OR corrected IS DISTINCT FROM 2000 OR net IS DISTINCT FROM 2000 THEN
   RAISE EXCEPTION 'Tuition report % did not reconcile with 4,000 receipts and 2,000 effective corrections: %, %, %',
    report_no,collected,corrected,net;
  END IF;
 END LOOP;

 v_receipts:=public.get_tuition_receipt_register(NULL,'2026-2027',NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_receipts->'by_currency') x
  WHERE x->>'currency'='IQD' AND COALESCE((x->>'gross_collected')::numeric,0)=4000 AND COALESCE((x->>'refunded')::numeric,0)=1000
   AND COALESCE((x->>'reversed')::numeric,0)=1000 AND COALESCE((x->>'net_collected')::numeric,0)=2000) THEN
  RAISE EXCEPTION 'Receipt register currency totals are incorrect: %',v_receipts;
 END IF;

 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000043',true);
 v_requests:=public.get_tuition_payment_correction_requests(NULL);
 IF jsonb_array_length(v_requests->'rows')<>0 OR (SELECT count(*) FROM public.tuition_payment_correction_requests)<>0 THEN
  RAISE EXCEPTION 'A view-only user can see another user payment-correction requests';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 v_requests:=public.get_tuition_payment_correction_requests(NULL);
 IF EXISTS(SELECT FROM jsonb_array_elements(v_requests->'rows') x
  WHERE x->>'id'=v_void::text AND x->>'settlement_status' IS NOT NULL) THEN
  RAISE EXCEPTION 'Receipt void incorrectly entered settlement workflow';
 END IF;
 IF jsonb_array_length(v_requests->'rows')<>6 THEN
  RAISE EXCEPTION 'An authorized approver cannot see all correction requests: %',v_requests;
 END IF;

 IF has_table_privilege('authenticated','public.tuition_payment_correction_requests','UPDATE')
  OR has_table_privilege('authenticated','public.tuition_payment_correction_events','INSERT')
  OR has_table_privilege('authenticated','public.tuition_payment_correction_events','DELETE') THEN
  RAISE EXCEPTION 'Authenticated users have direct mutation privileges on correction records';
 END IF;
END;
$workflow$;

RESET ROLE;
-- Model the value assigned to pre-upgrade rows by ADD COLUMN, using a fresh
-- synthetic event and ordinary approval RPCs. ROLLBACK restores the default.
ALTER TABLE public.tuition_payment_correction_events
 ALTER COLUMN predates_settlement_workflow SET DEFAULT true;
SET LOCAL ROLE authenticated;
DO $historical$
DECLARE
 payment uuid; installment uuid; request_id uuid; receipt jsonb; before_paid numeric;
BEGIN
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000041',true);
 SELECT p.id,p.installment_id INTO STRICT payment,installment FROM public.tuition_payments p
 WHERE p.reference_number='SYNTHETIC-CORRECTION-PAY-4';
 SELECT private.tuition_payment_net_paid_for_installment(installment) INTO before_paid;
 request_id:=public.request_tuition_payment_correction(payment,'refund',200,'cash','overpayment',
  'Synthetic historical refund',NULL,NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','cccccccc-6000-4000-8000-000000000042',true);
 PERFORM public.approve_tuition_payment_correction(request_id,'SYNTHETIC-HISTORICAL');
 receipt:=public.get_tuition_receipt(payment);
 IF (receipt->>'net_amount')::numeric IS DISTINCT FROM 800 OR
  receipt->>'receipt_status' IS DISTINCT FROM 'partially_refunded' OR
  private.tuition_payment_net_paid_for_installment(installment) IS DISTINCT FROM before_paid-200 THEN
  RAISE EXCEPTION 'Historical refund lost its original financial effect';
 END IF;
END;
$historical$;
DO $accrual$
DECLARE
 maker uuid:='cccccccc-6000-4000-8000-000000000041';
 checker uuid:='cccccccc-6000-4000-8000-000000000042';
 v_mapping uuid; account uuid; installment uuid; payment uuid; journal uuid; reconciliation jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 SELECT s.account_id,p.installment_id INTO STRICT account,installment
 FROM public.tuition_payments p JOIN public.tuition_installments s ON s.id=p.installment_id
 WHERE p.reference_number='SYNTHETIC-CORRECTION-PAY-4';
 v_mapping:=public.policy_settings_create_draft('tuition.accounting_mappings','Accounting','Synthetic accrual mapping',NULL,
  '{"ledger_currency":"IQD","recognition_basis":"accrual","posting_date_rule":"source_date","mappings":[
    {"event":"tuition_assessment","currency":"IQD","debit_account_id":"cccccccc-6000-4000-8000-000000000044","credit_account_id":"cccccccc-6000-4000-8000-000000000045"},
    {"event":"tuition_receipt","currency":"IQD","debit_account_id":"cccccccc-6000-4000-8000-000000000045","credit_account_id":"cccccccc-6000-4000-8000-000000000044"}]}',
  'json',CURRENT_DATE,NULL);
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.policy_settings_approve(v_mapping,'SYNTHETIC-ACCRUAL-APPROVAL');
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 payment:=public.record_tuition_payment(installment,1,CURRENT_DATE,'cash','SYNTHETIC-ACCRUAL-RECEIPT',gen_random_uuid());
 BEGIN
  PERFORM public.generate_source_journal('tuition_receipt',payment);
  RAISE EXCEPTION 'An accrual receipt bypassed the assessment posting requirement';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'source_original_required' THEN RAISE; END IF;
 END;
 journal:=public.generate_source_journal('tuition_assessment',account);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 PERFORM public.generate_source_journal('tuition_receipt',payment);
 reconciliation:=public.reconcile_source_journals('tuition_assessment',CURRENT_DATE,CURRENT_DATE);
 IF reconciliation->0->>'status' IS DISTINCT FROM 'posted' OR (reconciliation->0->>'source_amount')::numeric<>4000 THEN
  RAISE EXCEPTION 'The posted Tuition assessment did not reconcile';
 END IF;
END;
$accrual$;
RESET ROLE;
ROLLBACK;
