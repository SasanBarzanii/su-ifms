-- Expense workflow authorization, maker-checker, payment bounds and audit regression.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('bbbbbbbb-2000-4000-8000-000000000001','authenticated','authenticated','expense-maker@example.invalid','','{}','{}',now(),now()),
('bbbbbbbb-2000-4000-8000-000000000002','authenticated','authenticated','expense-approver@example.invalid','','{}','{}',now(),now());
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES(
 'expenses.options','Expenses','Expense policy',
 '{"categories":[{"value":"Utilities","label":"Utilities"}],"currencies":[{"value":"EUR","label":"Euro"}],"payment_methods":[{"value":"bank_transfer","label":"Bank transfer"},{"value":"cash","label":"Cash"},{"value":"institutional_wallet","label":"Institutional wallet"}]}',
 'json',DATE '2026-01-01',1,'active',
 'bbbbbbbb-2000-4000-8000-000000000001','bbbbbbbb-2000-4000-8000-000000000002',now(),'TEST-POLICY-APPROVAL'
);
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES
 ('expenses.workflow','Expenses','Synthetic workflow',
  '{"currencies":{"EUR":{"tax_percent":10,"fixed_fee":0,"high_approval_from":null,"reimbursement_max":150}},
    "recognition":"accrual","rounding":"round_2","invoice_match":"received","allow_partial_payments":true,
    "allow_prior_payment_date":true,"require_supporting_document":true,"require_reimbursement_evidence":true}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-2000-4000-8000-000000000001','bbbbbbbb-2000-4000-8000-000000000002',now(),'TEST-WORKFLOW'),
 ('budget.options','Budget','Synthetic expense budget policy',
  '{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"EUR":{"high_approval_from":null}},
    "procurement_control":"disabled","expense_control":"disabled","enforce_spending_limit":true,
    "allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-2000-4000-8000-000000000001','bbbbbbbb-2000-4000-8000-000000000002',now(),'TEST-BUDGET');
INSERT INTO public.permissions(module,action,description) VALUES
('expenses','view','test'),('expenses','create','test'),('expenses','submit','test'),('expenses','approve','test'),('expenses','reject','test'),('expenses','cancel','test'),('expenses','pay','test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('expense-maker-test','test'),('expense-approver-test','test');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name IN('expense-maker-test','expense-approver-test') AND p.module='expenses'
AND (r.name='expense-maker-test' OR p.action IN('view','approve','reject','pay','confirm_payment'));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-2000-4000-8000-000000000001',id FROM public.roles WHERE name='expense-maker-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-2000-4000-8000-000000000002',id FROM public.roles WHERE name='expense-approver-test';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-2000-4000-8000-000000000001',true);
DO $test$
DECLARE v_id uuid; v_payment uuid; v_rejected boolean; v_count integer;
BEGIN
 IF NOT public.has_permission('expenses','create') OR NOT public.has_permission('expenses','submit') THEN RAISE EXCEPTION 'maker permissions missing'; END IF;
 v_id:=public.create_expense_record('EXPENSE-TEST-001','direct','Utilities','Synthetic expense record',DATE '2026-12-01',NULL, '100.00'::numeric,'EUR',NULL,NULL,NULL,'VOUCHER-TEST');
 v_rejected:=false;
 BEGIN
  PERFORM public.create_expense_record('EXPENSE-DISALLOWED','direct','Unconfigured','Synthetic expense',DATE '2026-12-01',NULL,'1.00'::numeric,'IQD',NULL,NULL,NULL,NULL);
 EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'unconfigured expense category was accepted'; END IF;
 v_rejected:=false;
 BEGIN
  PERFORM public.create_expense_record('EXPENSE-DISALLOWED-CURRENCY','direct','Utilities','Synthetic expense',DATE '2026-12-01',NULL,'1.00'::numeric,'IQD',NULL,NULL,NULL,NULL);
 EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'unconfigured expense currency was accepted'; END IF;
 PERFORM public.transition_expense_record(v_id,'submit',NULL);
 v_rejected:=false;
 BEGIN PERFORM public.transition_expense_record(v_id,'approve',NULL);
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'maker was able to approve own expense'; END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-2000-4000-8000-000000000002',true);
 PERFORM public.transition_expense_record(v_id,'approve',NULL);
 v_payment:=public.record_expense_payment(v_id,'40.00'::numeric,'EUR',DATE '2026-12-10','institutional_wallet','PAYMENT-TEST-001',NULL);
 v_rejected:=false;
 BEGIN
  PERFORM public.record_expense_payment(v_id,'1.00'::numeric,'EUR',DATE '2026-12-10','unconfigured_method','PAYMENT-DISALLOWED',NULL);
 EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'unconfigured payment method was accepted'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.expense_records WHERE id=v_id AND amount=110 AND tax_and_fees=10 AND net_amount=100
    AND workflow_policy_id IS NOT NULL AND options_policy_id IS NOT NULL) THEN
  RAISE EXCEPTION 'Expense tax, fee or policy provenance did not persist';
 END IF;
 IF public.record_expense_payment(v_id,40,'EUR',DATE '2026-12-10','institutional_wallet','PAYMENT-TEST-001',NULL)<>v_payment THEN
  RAISE EXCEPTION 'Expense payment retry did not return the original payment';
 END IF;
 BEGIN
  PERFORM public.decide_expense_payment(v_id,v_payment,'confirmed','SELF-SETTLEMENT');
  RAISE EXCEPTION 'Payment recorder confirmed own settlement';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-2000-4000-8000-000000000001',true);
 PERFORM public.decide_expense_payment(v_id,v_payment,'confirmed','SYNTHETIC-SETTLEMENT');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-2000-4000-8000-000000000002',true);
 SELECT count(*) INTO v_count FROM public.expense_payments WHERE expense_record_id=v_id;
 IF v_count<>1 THEN RAISE EXCEPTION 'expected one recorded payment'; END IF;
 v_rejected:=false;
 BEGIN PERFORM public.record_expense_payment(v_id,'70.01'::numeric,'EUR',DATE '2026-12-11','cash','PAYMENT-OVER-001',NULL);
 EXCEPTION WHEN invalid_parameter_value THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'overpayment was not rejected'; END IF;
 v_rejected:=false;
 BEGIN INSERT INTO public.expense_records(reference_number,expense_type,category,description,expense_date,amount,currency_code) VALUES('FORGED','direct','Test','Forged direct insert',CURRENT_DATE,1,'IQD');
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'authenticated client inserted expense row directly'; END IF;
 v_rejected:=false;
 BEGIN UPDATE public.expense_records SET status='paid' WHERE id=v_id;
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'authenticated client changed expense status directly'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.expense_records WHERE id=v_id AND status='approved') THEN RAISE EXCEPTION 'approved status not persisted'; END IF;
END;
$test$;
RESET ROLE;
DO $audit$
BEGIN
 IF (SELECT count(*) FROM public.audit_logs WHERE module='expenses' AND table_name='expense_records' AND action IN('CREATED','STATUS_CHANGED'))<3 THEN RAISE EXCEPTION 'expense lifecycle audit events missing'; END IF;
 IF (SELECT count(*) FROM public.audit_logs WHERE module='expenses' AND table_name='expense_payments' AND action='PAYMENT_RECORDED')<>1 THEN RAISE EXCEPTION 'expense payment audit event missing'; END IF;
 IF EXISTS(SELECT 1 FROM public.expense_records WHERE reference_number='EXPENSE-TEST-001' AND description='Synthetic expense record' AND EXISTS(SELECT 1 FROM public.audit_logs a WHERE a.record_id=expense_records.id AND a.new_values ? 'description')) THEN RAISE EXCEPTION 'free-form description leaked into audit metadata'; END IF;
END;
$audit$;
ROLLBACK;
