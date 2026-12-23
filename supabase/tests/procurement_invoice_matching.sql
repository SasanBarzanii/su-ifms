
-- Synthetic integration through the real purchase, receipt and expense RPCs.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('c0ffee00-2468-4000-8000-000000000001','authenticated','authenticated','invoice-maker@example.invalid','','{}','{}',now(),now()),
 ('c0ffee00-2468-4000-8000-000000000002','authenticated','authenticated','invoice-reviewer@example.invalid','','{}','{}',now(),now()),
 ('c0ffee00-2468-4000-8000-000000000003','authenticated','authenticated','invoice-viewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES ('procurement','view','test'),('procurement','create','test') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('test_match_maker','test'),('test_match_reviewer','test'),('test_match_viewer','test');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE
 (r.name='test_match_maker' AND
  ((p.module='procurement' AND p.action IN ('view','create','submit','approve_invoice_variance','reconcile_historical_invoice','approve_historical_invoice','request_financial_close','approve_financial_close')) OR
   (p.module='expenses' AND p.action IN ('view','create','submit','cancel')))) OR
 (r.name='test_match_reviewer' AND
  ((p.module='procurement' AND p.action IN ('view','approve','receive','approve_invoice_variance','approve_historical_invoice','approve_financial_close')) OR
   (p.module='expenses' AND p.action IN ('view','approve','reject')))) OR
 (r.name='test_match_viewer' AND p.module='expenses' AND p.action='view');
INSERT INTO public.user_roles(user_id,role_id)
SELECT CASE name WHEN 'test_match_maker' THEN 'c0ffee00-2468-4000-8000-000000000001'::uuid
 WHEN 'test_match_reviewer' THEN 'c0ffee00-2468-4000-8000-000000000002'::uuid
 ELSE 'c0ffee00-2468-4000-8000-000000000003'::uuid END,id
FROM public.roles WHERE name IN ('test_match_maker','test_match_reviewer','test_match_viewer');

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
SELECT t.key,t.category,t.key,t.body,'json',CURRENT_DATE,1,'active',
 'c0ffee00-2468-4000-8000-000000000001','c0ffee00-2468-4000-8000-000000000002',now(),'TEST-INVOICE-POLICY'
FROM (VALUES
 ('procurement.options','Procurement','{"procurement_methods":[{"value":"fixture_method"}],"purchasing_categories":[{"value":"fixture_category"}],"currencies":[{"value":"IQD"}],"payment_terms":[{"value":"fixture_terms"}],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}'),
 ('procurement.requisitions','Procurement','{"quantity_scale":2,"require_unit":false,"require_evidence":false,"required_categories":[]}'),
 ('procurement.workflow','Procurement','{"currencies":{"IQD":{"tax_percent":0,"high_approval_from":null}},"quantity_scale":2,"rounding":"round_2","allow_partial_receipts":true,"require_receipt_evidence":false,"independent_receiver":false}'),
 ('expenses.options','Expenses','{"categories":[{"value":"fixture_category"}],"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}'),
 ('expenses.workflow','Expenses','{"currencies":{"IQD":{"tax_percent":0,"fixed_fee":0,"high_approval_from":null,"reimbursement_max":null}},"recognition":"cash","rounding":"round_2","invoice_match":"received","allow_partial_payments":true,"allow_prior_payment_date":true,"require_supporting_document":true,"require_reimbursement_evidence":true}'),
 ('budget.options','Budget','{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"IQD":{"high_approval_from":null}},"procurement_control":"disabled","expense_control":"disabled","enforce_spending_limit":true,"allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}')
) t(key,category,body);

DO $assert_acl$
BEGIN
 IF has_function_privilege('anon','public.read_procurement_invoice_match(uuid)','EXECUTE')
    OR has_function_privilege('anon','public.mutate_procurement_invoice_match(uuid,text,jsonb)','EXECUTE')
    OR has_function_privilege('anon','public.purchase_order_close_operation(uuid,text,jsonb)','EXECUTE')
    OR has_table_privilege('authenticated','private.purchase_order_financial_closes','UPDATE')
    OR has_table_privilege('authenticated','private.procurement_invoice_allocations','INSERT')
    OR has_table_privilege('authenticated','private.procurement_invoice_match_evidence','UPDATE')
 THEN RAISE EXCEPTION 'Invoice matching privilege escaped the authenticated, scoped RPCs'; END IF;
END
$assert_acl$;

DO $matching$
DECLARE
 maker uuid:='c0ffee00-2468-4000-8000-000000000001';
 reviewer uuid:='c0ffee00-2468-4000-8000-000000000002';
 scoped_out uuid:='c0ffee00-2468-4000-8000-000000000003';
 supplier uuid;
 po uuid;
 line_id uuid;
 extra_id uuid;
 receipt_a uuid;
 receipt_b uuid;
 expense_a uuid;
 expense_b uuid;
 expense_c uuid;
 expense_d uuid;
 expense_e uuid;
 expense_f uuid;
 history uuid;
 next_invoice uuid;
 reconcile_id uuid;
 document jsonb;
 approval_time timestamptz;
 line_a jsonb;
 line_b jsonb;
 input jsonb;
 stage jsonb;
BEGIN
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 INSERT INTO public.suppliers(supplier_code,supplier_name)
 VALUES('TEST-MATCH-SUPPLIER','Synthetic invoice matching supplier') RETURNING id INTO supplier;
 INSERT INTO public.purchase_orders(po_number,supplier_id,order_date,currency_code,procurement_method,purchasing_category)
 VALUES('TEST-MATCH-PO',supplier,CURRENT_DATE,'IQD','fixture_method','fixture_category') RETURNING id INTO po;
 PERFORM public.purchase_order_operation(po,'save_lines',
  '{"payment_terms":"fixture_terms","lines":[{"description":"Synthetic part","unit":"unit","quantity":"10","unit_price":"10.00"},{"description":"Other received item","unit":"unit","quantity":"1","unit_price":"100.00"}]}');
 PERFORM public.purchase_order_operation(po,'submit','{"reference":"TEST-SUBMIT-PO"}');
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.purchase_order_operation(po,'approve','{"reference":"TEST-APPROVE-PO"}');
 stage:=public.read_purchase_order_workflow(po);
 line_id:=(stage->'lines'->0->>'id')::uuid;
 extra_id:=(stage->'lines'->1->>'id')::uuid;
 receipt_a:=public.purchase_order_operation(po,'receive',jsonb_build_object('reference','TEST-RECEIPT-A','received_on',CURRENT_DATE,
  'lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','3'),jsonb_build_object('id',extra_id,'quantity','1'))));
 receipt_b:=public.purchase_order_operation(po,'receive',jsonb_build_object('reference','TEST-RECEIPT-B','received_on',CURRENT_DATE,
  'lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','7'))));
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 expense_a:=public.create_expense_record('TEST-MATCH-EXP-A','supplier_invoice','fixture_category','Synthetic exact split',CURRENT_DATE,
   NULL,40,'IQD',supplier,po,'TEST-MATCH-INVOICE-A','TEST-EVIDENCE');
 line_a:=jsonb_build_object('supplier_line','1','receipt_id',receipt_a,'order_line_id',line_id,'quantity','2','gross_amount','20');
 line_b:=jsonb_build_object('supplier_line','1','receipt_id',receipt_b,'order_line_id',line_id,'quantity','2','gross_amount','20');
 input:=jsonb_build_object('lines',jsonb_build_array(line_a,line_b));
 PERFORM public.mutate_procurement_invoice_match(expense_a,'save_lines',input);
 BEGIN
   PERFORM public.transition_expense_record(expense_a,'submit',NULL);
   RAISE EXCEPTION 'Missing policy did not block invoice submission';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_policy_required' THEN RAISE; END IF;
 END;
 RESET ROLE;
 BEGIN
   INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
    created_by,approved_by,approved_at,approval_reference)
   VALUES ('procurement.invoice_matching','Procurement','Invalid synthetic policy','{"currencies":{"IQD":{}}}',
    'json',CURRENT_DATE,1,'active',maker,reviewer,now(),'INVALID-TOLERANCES');
   RAISE EXCEPTION 'Malformed invoice matching policy was activated';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_policy_required' THEN RAISE; END IF;
 END;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
   created_by,approved_by,approved_at,approval_reference)
 VALUES ('procurement.invoice_matching','Procurement','Synthetic invoice policy',
   '{"currencies":{"IQD":{"max_line_variance_amount":"2.00","max_line_variance_percent":"10","max_invoice_variance_amount":"2.00","require_variance_evidence":true}}}',
   'json',CURRENT_DATE,1,'active',maker,reviewer,now(),'TEST-TOLERANCES');
 SET LOCAL ROLE authenticated;
 PERFORM public.transition_expense_record(expense_a,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',scoped_out::text,true);
 BEGIN
   PERFORM public.read_procurement_invoice_match(expense_a);
   RAISE EXCEPTION 'Unrelated viewer opened restricted invoice-line evidence';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.transition_expense_record(expense_a,'approve',NULL);
 stage:=public.read_procurement_invoice_match(expense_a);
 IF (stage->'calculation'->>'expected_gross')::numeric<>40 OR jsonb_array_length(stage->'calculation'->'allocations')<>2
   OR (stage->'calculation'->>'absolute_variance')::numeric<>0
 THEN RAISE EXCEPTION 'Split receipt matching did not preserve invoice line calculation'; END IF;

 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 expense_b:=public.create_expense_record('TEST-MATCH-EXP-B','supplier_invoice','fixture_category','Synthetic allowed variance',CURRENT_DATE,
   NULL,19,'IQD',supplier,po,'TEST-MATCH-INVOICE-B','TEST-EVIDENCE');
 PERFORM public.mutate_procurement_invoice_match(expense_b,'save_lines',jsonb_build_object('lines',jsonb_build_array(line_b||'{"gross_amount":"19"}')));
 PERFORM public.transition_expense_record(expense_b,'submit',NULL);
 BEGIN
   PERFORM public.mutate_procurement_invoice_match(expense_b,'authorize_variance','{"reference":"SELF","reason":"Synthetic"}');
   RAISE EXCEPTION 'Maker authorized their own variance';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 BEGIN
   PERFORM public.transition_expense_record(expense_b,'approve',NULL);
   RAISE EXCEPTION 'Expected independent variance authorization before expense approval';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_variance_review_required' THEN RAISE; END IF;
 END;
 PERFORM public.mutate_procurement_invoice_match(expense_b,'authorize_variance','{"reference":"VARIANCE","reason":"Synthetic documented discrepancy"}');
 PERFORM public.mutate_procurement_invoice_match(expense_b,'authorize_variance','{"reference":"VARIANCE","reason":"Synthetic documented discrepancy"}');
 PERFORM public.transition_expense_record(expense_b,'approve',NULL);
 stage:=public.read_procurement_invoice_match(expense_b);
 IF (stage->'calculation'->>'absolute_variance')::numeric<>1 OR stage->>'variance_reference'<>'VARIANCE'
 THEN RAISE EXCEPTION 'Variance evidence not retained'; END IF;

 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 expense_c:=public.create_expense_record('TEST-MATCH-EXP-C','supplier_invoice','fixture_category','Synthetic prior invoice quantity',CURRENT_DATE,
   NULL,20,'IQD',supplier,po,'TEST-MATCH-INVOICE-C','TEST-EVIDENCE');
 PERFORM public.mutate_procurement_invoice_match(expense_c,'save_lines',jsonb_build_object('lines',jsonb_build_array(line_a)));
 BEGIN
   PERFORM public.transition_expense_record(expense_c,'submit',NULL);
   RAISE EXCEPTION 'Previously billed receipt quantity was reused';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_receipt_quantity' THEN RAISE; END IF;
 END;
 expense_d:=public.create_expense_record('TEST-MATCH-EXP-D','supplier_invoice','fixture_category','Synthetic duplicate invoice number',CURRENT_DATE,
   NULL,20,'IQD',supplier,po,'test-match-invoice-b','TEST-EVIDENCE');
 PERFORM public.mutate_procurement_invoice_match(expense_d,'save_lines',jsonb_build_object('lines',jsonb_build_array(line_b)));
 BEGIN
   PERFORM public.transition_expense_record(expense_d,'submit',NULL);
   RAISE EXCEPTION 'Normalized duplicate supplier invoice identity was accepted';
 EXCEPTION WHEN unique_violation THEN IF SQLERRM<>'expense_invoice_duplicate' THEN RAISE; END IF;
 END;
 expense_e:=public.create_expense_record('TEST-MATCH-EXP-E','supplier_invoice','fixture_category','Synthetic competing submission first',CURRENT_DATE,
   NULL,30,'IQD',supplier,po,'TEST-MATCH-INVOICE-E','TEST-EVIDENCE');
 expense_f:=public.create_expense_record('TEST-MATCH-EXP-F','supplier_invoice','fixture_category','Synthetic competing submission second',CURRENT_DATE,
   NULL,30,'IQD',supplier,po,'TEST-MATCH-INVOICE-F','TEST-EVIDENCE');
 input:=jsonb_build_object('lines',jsonb_build_array(line_b||'{"quantity":"3","gross_amount":"30"}'));
 PERFORM public.mutate_procurement_invoice_match(expense_e,'save_lines',input);
 PERFORM public.mutate_procurement_invoice_match(expense_f,'save_lines',input);
 PERFORM public.transition_expense_record(expense_e,'submit',NULL);
 PERFORM public.transition_expense_record(expense_f,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.transition_expense_record(expense_e,'approve',NULL);
 BEGIN
   PERFORM public.transition_expense_record(expense_f,'approve',NULL);
   RAISE EXCEPTION 'Competing invoice approval reused accepted quantities';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_receipt_quantity' THEN RAISE; END IF;
 END;
 RESET ROLE;
 -- Synthetic historical approved header: model an imported pre-matching record only.
 INSERT INTO public.expense_records(reference_number,expense_type,category,description,expense_date,amount,
   currency_code,supplier_id,purchase_order_id,supplier_invoice_number,supporting_reference,status,created_by,submitted_by,approved_by,approved_at)
 VALUES('TEST-LEGACY-EXP','supplier_invoice','fixture_category','Synthetic historical approved record',CURRENT_DATE,
   10,'IQD',supplier,po,'TEST-HISTORICAL-INVOICE','TEST-HISTORICAL-EVIDENCE','approved',maker,maker,reviewer,now())
 RETURNING id,approved_at INTO history,approval_time;
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 next_invoice:=public.create_expense_record('TEST-AFTER-LEGACY','supplier_invoice','fixture_category','Synthetic invoice after history',CURRENT_DATE,
   NULL,100,'IQD',supplier,po,'TEST-INVOICE-AFTER-LEGACY','TEST-EVIDENCE');
 PERFORM public.mutate_procurement_invoice_match(next_invoice,'save_lines',jsonb_build_object('lines',jsonb_build_array(
   jsonb_build_object('supplier_line','2','receipt_id',receipt_a,'order_line_id',extra_id,'quantity','1','gross_amount','100'))));
 BEGIN
   PERFORM public.transition_expense_record(next_invoice,'submit',NULL);
   RAISE EXCEPTION 'Missing historical receipt evidence did not block a new invoice';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_legacy_reconciliation' THEN RAISE; END IF; END;
 document:=jsonb_build_object('reference','LEGACY-DOCUMENT','request_key',gen_random_uuid(),
  'lines',jsonb_build_array(line_a||'{"quantity":"1","gross_amount":"10"}'));
 BEGIN
   PERFORM public.reconcile_historical_invoice(history,'submit_legacy',document||jsonb_build_object(
     'lines',jsonb_build_array(line_a||'{"quantity":"1","gross_amount":"9"}')));
   RAISE EXCEPTION 'Historical allocations with a wrong invoice total were accepted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_invoice_historical_total' THEN RAISE; END IF; END;
 reconcile_id:=(public.reconcile_historical_invoice(history,'submit_legacy',document)->>'id')::uuid;
 BEGIN
   PERFORM public.reconcile_historical_invoice(history,'approve_legacy',jsonb_build_object('reconciliation_id',reconcile_id,'reference','SELF-HISTORY'));
   RAISE EXCEPTION 'Historical evidence maker could approve their own reconciliation';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',scoped_out::text,true);
 BEGIN
   PERFORM public.reconcile_historical_invoice(history,'approve_legacy',jsonb_build_object('reconciliation_id',reconcile_id,'reference','UNAPPOINTED-HISTORY'));
   RAISE EXCEPTION 'An unrelated operator approved receipt history';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.reconcile_historical_invoice(history,'approve_legacy',jsonb_build_object('reconciliation_id',reconcile_id,'reference','INDEPENDENT-EVIDENCE'));
 stage:=public.read_procurement_invoice_match(history);
 IF stage->>'legacy'<>'false' OR stage->'legacy_review'->>'decision'<>'approved' OR (stage->'allocations'->0->>'quantity')::numeric<>1 THEN
    RAISE EXCEPTION 'Historical receipt reconciliation was not retained'; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 PERFORM public.transition_expense_record(next_invoice,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.transition_expense_record(next_invoice,'approve',NULL);
 RESET ROLE;
 IF (SELECT approved_at FROM public.expense_records WHERE id=history) IS DISTINCT FROM approval_time
    OR EXISTS (SELECT FROM public.expense_payments WHERE expense_record_id=history)
    OR EXISTS (SELECT FROM private.financial_journal_links WHERE event_id=history)
 THEN RAISE EXCEPTION 'Reconciliation changed original approval, cash, or accounting'; END IF;
 IF (SELECT count(*) FROM private.procurement_invoice_match_evidence WHERE expense_id=expense_b)<>3
 THEN RAISE EXCEPTION 'Expected one evidence record for each settled matching stage'; END IF;
END
$matching$;

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name IN ('test_match_maker','test_match_reviewer')
  AND ((p.module='reports' AND p.action IN ('view','view_procurement'))
    OR (p.module='expenses' AND p.action IN ('pay','confirm_payment')))
ON CONFLICT DO NOTHING;

-- A separate order with budget enforcement uses the real commitment/spend/release workflow.
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
SELECT setting_key,category,label,jsonb_set(value_text::jsonb,'{procurement_control}','"required"')::text,
 value_type,CURRENT_DATE,2,'active',created_by,approved_by,clock_timestamp(),'TEST-CLOSURE-BUDGET'
FROM public.institutional_policy_settings WHERE setting_key='budget.options' AND version=1;
INSERT INTO public.chart_of_accounts(account_code,account_name,account_type,normal_balance,is_postable,is_active,created_by)
VALUES('TEST-PO-CLOSE-ACCOUNT','Synthetic purchase closure budget','expense','debit',true,true,
 'c0ffee00-2468-4000-8000-000000000001');
INSERT INTO private.budget_allocations(id,fiscal_year,account_id,currency,allocated,revision)
SELECT 'c0ffee00-2468-4000-8000-000000000010',EXTRACT(YEAR FROM CURRENT_DATE)::int,id,'IQD',200,1
FROM public.chart_of_accounts WHERE account_code='TEST-PO-CLOSE-ACCOUNT';

DO $closure$
DECLARE
 maker uuid:='c0ffee00-2468-4000-8000-000000000001';
 reviewer uuid:='c0ffee00-2468-4000-8000-000000000002';
 outsider uuid:='c0ffee00-2468-4000-8000-000000000003';
 allocation uuid:='c0ffee00-2468-4000-8000-000000000010';
 supplier uuid;
 po uuid;
 line_id uuid;
 receipt uuid;
 invoice uuid;
 incomplete_invoice uuid;
 close_id uuid;
 payment uuid;
 settled jsonb;
 close_payload jsonb:='{"reference":"TEST-CLOSE","evidence":"SYNTHETIC-CLOSE-RECONCILIATION"}';
 decision_payload jsonb;
 entry jsonb;
BEGIN
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 SELECT id INTO supplier FROM public.suppliers WHERE supplier_code='TEST-MATCH-SUPPLIER';
 INSERT INTO public.purchase_orders(po_number,supplier_id,order_date,currency_code,procurement_method,purchasing_category)
 VALUES('TEST-CLOSE-PO',supplier,CURRENT_DATE,'IQD','fixture_method','fixture_category') RETURNING id INTO po;
 PERFORM public.purchase_order_operation(po,'save_lines',jsonb_build_object('payment_terms','fixture_terms','allocation_id',allocation,
   'lines','[{"description":"Synthetic closure item","unit":"unit","quantity":"1","unit_price":"100.00"}]'::jsonb));
 PERFORM public.purchase_order_operation(po,'submit','{"reference":"CLOSE-TEST-SUBMIT"}');
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.purchase_order_operation(po,'approve','{"reference":"CLOSE-TEST-APPROVE"}');
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'request_close',close_payload);
   RAISE EXCEPTION 'Financial closure admitted incomplete receiving';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'procurement_close_receiving' THEN RAISE; END IF; END;

 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 line_id:=(public.read_purchase_order_workflow(po)->'lines'->0->>'id')::uuid;
 receipt:=public.purchase_order_operation(po,'receive',jsonb_build_object('reference','CLOSE-RECEIPT','received_on',CURRENT_DATE,
  'lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','1'))));
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'request_close',close_payload);
   RAISE EXCEPTION 'Financial closure admitted unmatched receiving';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'procurement_close_unmatched' THEN RAISE; END IF; END;
 invoice:=public.create_expense_record('TEST-CLOSE-INVOICE','supplier_invoice','fixture_category','Synthetic final variance invoice',
   CURRENT_DATE,NULL,99,'IQD',supplier,po,'TEST-CLOSE-001','TEST-VARIANCE-EVIDENCE');
 PERFORM public.mutate_procurement_invoice_match(invoice,'save_lines',jsonb_build_object('lines',jsonb_build_array(
   jsonb_build_object('supplier_line','1','receipt_id',receipt,'order_line_id',line_id,'quantity','1','gross_amount','99'))));
 PERFORM public.transition_expense_record(invoice,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.mutate_procurement_invoice_match(invoice,'authorize_variance','{"reference":"CLOSE-VARIANCE","reason":"Synthetic approved variances"}');
 PERFORM public.transition_expense_record(invoice,'approve',NULL);
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 incomplete_invoice:=public.create_expense_record('TEST-CLOSE-DRAFT','supplier_invoice','fixture_category','Synthetic unresolved draft invoice',
   CURRENT_DATE,NULL,1,'IQD',supplier,po,'TEST-CLOSE-002','TEST-EVIDENCE');
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'request_close',close_payload);
   RAISE EXCEPTION 'Financial closure admitted unresolved invoices';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'procurement_close_pending_invoices' THEN RAISE; END IF; END;
 PERFORM public.transition_expense_record(incomplete_invoice,'cancel',NULL);
 close_id:=public.purchase_order_close_operation(po,'request_close',close_payload);
 IF public.purchase_order_close_operation(po,'request_close',close_payload) IS DISTINCT FROM close_id
 THEN RAISE EXCEPTION 'Closure request was not idempotent'; END IF;
 decision_payload:=jsonb_build_object('close_id',close_id,'reference','TEST-INDEPENDENT-CLOSE');
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'approve_close',decision_payload);
   RAISE EXCEPTION 'Combined role approved own financial closure';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'procurement_independent' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'approve_close',decision_payload);
   RAISE EXCEPTION 'Unauthorized user approved financial closure';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 -- The independent reviewer must revalidate after a late draft has been created.
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 incomplete_invoice:=public.create_expense_record('TEST-CLOSE-REVALIDATE','supplier_invoice','fixture_category',
   'Synthetic draft opened during review',CURRENT_DATE,NULL,1,'IQD',supplier,po,'TEST-CLOSE-RECHECK','TEST-EVIDENCE');
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 BEGIN
   PERFORM public.purchase_order_close_operation(po,'approve_close',decision_payload);
   RAISE EXCEPTION 'Financial closure approval did not revalidate outstanding invoices';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'procurement_close_pending_invoices' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 PERFORM public.transition_expense_record(incomplete_invoice,'cancel',NULL);
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 PERFORM public.purchase_order_close_operation(po,'approve_close',decision_payload);
 IF public.purchase_order_close_operation(po,'approve_close',decision_payload) IS DISTINCT FROM close_id
 THEN RAISE EXCEPTION 'Closure decision was not idempotent'; END IF;
 entry:=public.read_purchase_order_workflow(po)->'financial_closes'->0;
 IF entry->>'decision' IS DISTINCT FROM 'approved' OR (entry->>'remaining')::numeric IS DISTINCT FROM 1
    OR entry->>'release_event_id' IS NULL THEN RAISE EXCEPTION 'Closure did not expose its traceable release'; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
   PERFORM public.create_expense_record('TEST-CLOSE-LATE','supplier_invoice','fixture_category','Synthetic late invoice',
    CURRENT_DATE,NULL,1,'IQD',supplier,po,'TEST-CLOSE-003','TEST-EVIDENCE');
   RAISE EXCEPTION 'A new invoice was admitted after financial closure';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'expense_order_financially_closed' THEN RAISE; END IF; END;
 -- Financial closure still permits settlement of an existing approved invoice.
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 payment:=public.record_expense_payment(invoice,99,'IQD',CURRENT_DATE,'cash','TEST-CLOSE-PAID',NULL);
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 PERFORM public.decide_expense_payment(invoice,payment,'confirmed','TEST-CLOSE-SETTLED');
 settled:= public.get_operational_report_page(28,jsonb_build_object('start_date',CURRENT_DATE,'end_date',CURRENT_DATE),10,0);
 IF (settled->>'count')::int IS DISTINCT FROM 1 OR settled->'rows'->0->>'po_number' IS DISTINCT FROM 'TEST-CLOSE-PO'
    OR settled->'rows'->0->>'date_basis' IS DISTINCT FROM 'accounting'
    OR (settled->'totals'->'source_by_currency'->>'IQD')::numeric IS DISTINCT FROM 99 THEN
    RAISE EXCEPTION 'Linked order settlement was not reconciled in report 28 after closure';
 END IF;
 RESET ROLE;
 IF NOT EXISTS(SELECT FROM private.budget_allocations WHERE id=allocation AND spent=99 AND committed=0 AND reserved=0)
    OR (SELECT count(*) FROM private.budget_source_events
        WHERE source_type='purchase_order' AND source_id=po AND action='release_commitment' AND amount=1)<>1
 THEN RAISE EXCEPTION 'Expected exactly one release of the remaining 1.00 and unchanged actual spend of 99.00'; END IF;
END
$closure$;
ROLLBACK;
