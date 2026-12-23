BEGIN;
INSERT INTO auth.users(id,aud,role,email) VALUES
 ('bc000000-0000-4000-8000-000000000001','authenticated','authenticated','statement-draft@example.invalid'),
 ('bc000000-0000-4000-8000-000000000002','authenticated','authenticated','statement-review@example.invalid'),
 ('bc000000-0000-4000-8000-000000000003','authenticated','authenticated','statement-read@example.invalid'),
 ('bc000000-0000-4000-8000-000000000004','authenticated','authenticated','statement-outside@example.invalid');
INSERT INTO public.permissions(module,action,description) VALUES ('accounting','view','Synthetic statement ledger read'),
 ('accounting','create','Synthetic journal creation'),('accounting','edit','Synthetic journal editing'),('accounting','approve','Synthetic journal approvals')
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) SELECT 'statement-'||x,'Synthetic report test role' FROM unnest(ARRAY['draft','review','reader','outside']) x;
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE
  (r.name IN ('statement-draft','statement-review','statement-reader') AND (p.module,p.action) IN (('reports','view'),('reports','view_accounting'),('accounting','view')))
 OR (r.name='statement-draft' AND (p.module,p.action) IN (('policy_settings','manage'),('policy_settings','approve'),('accounting','create'),('accounting','edit')))
 OR (r.name='statement-review' AND (p.module,p.action) IN (('policy_settings','approve'),('accounting','approve'),('reports','export_accounting')))
 OR (r.name='statement-outside' AND (p.module,p.action) IN (('policy_settings','approve'),('policy_settings','manage'),('reports','view')));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT ('bc000000-0000-4000-8000-00000000000'||CASE r.name WHEN 'statement-draft' THEN '1' WHEN 'statement-review' THEN '2'
  WHEN 'statement-reader' THEN '3' ELSE '4' END)::uuid,r.id FROM public.roles r WHERE r.name LIKE 'statement-%';
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
 VALUES ('bc000000-0000-4000-8000-000000000011','Statement test period','SYN-STAT','monthly','2025-02-01','2025-02-28','open');
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('bc000000-0000-4000-8000-000000000021','SYN-STAT-A','Synthetic cash','asset','debit',true,true),
 ('bc000000-0000-4000-8000-000000000022','SYN-STAT-R','Synthetic revenue','revenue','credit',true,true),
 ('bc000000-0000-4000-8000-000000000023','SYN-STAT-E','Synthetic expense','expense','debit',true,true),
 ('bc000000-0000-4000-8000-000000000024','SYN-STAT-Q','Synthetic net assets','equity','credit',true,true);
INSERT INTO public.organizational_unit_types(id,type_code,display_name)
 VALUES ('bc000000-0000-4000-8000-000000000031','synthetic_dept','Synthetic department type');
INSERT INTO public.organizational_units(id) VALUES ('bc000000-0000-4000-8000-000000000032');
INSERT INTO public.organizational_unit_versions(id,organizational_unit_id,organizational_unit_type_id,unit_code,unit_name)
 VALUES ('bc000000-0000-4000-8000-000000000033','bc000000-0000-4000-8000-000000000032','bc000000-0000-4000-8000-000000000031','SYN-D','Synthetic department');

-- No institutional currency exists on the clean disposable database until
-- this fixture explicitly establishes one.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bc000000-0000-4000-8000-000000000001',true);
DO $$
BEGIN
 BEGIN
  PERFORM public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-MISSING-LEDGER',
    '{"ledger_currency":"IQD","certified_complete":true}');
  RAISE EXCEPTION 'Statement draft used an assumed ledger currency.';
 EXCEPTION WHEN check_violation THEN
  IF SQLERRM<>'statement_ledger_currency_missing' THEN RAISE; END IF;
 END;
END $$;
RESET ROLE;
INSERT INTO private.financial_journal_currency(currency) VALUES ('IQD');

SET LOCAL ROLE authenticated;
DO $$
DECLARE
 maker uuid:='bc000000-0000-4000-8000-000000000001'; reviewer uuid:='bc000000-0000-4000-8000-000000000002';
 reader uuid:='bc000000-0000-4000-8000-000000000003'; outsider uuid:='bc000000-0000-4000-8000-000000000004';
 pp uuid:='bc000000-0000-4000-8000-000000000011'; cash uuid:='bc000000-0000-4000-8000-000000000021';
 rev uuid:='bc000000-0000-4000-8000-000000000022'; exp uuid:='bc000000-0000-4000-8000-000000000023';
 unit_version uuid:='bc000000-0000-4000-8000-000000000033';
 j1 uuid;j2 uuid;j3 uuid; n1 text;n2 text;l1 text;l2 text; i2 uuid;i3 uuid;i60 uuid;i62 uuid;i63 uuid;replacement uuid; rejected uuid; second_balance uuid; indirect uuid;
 period jsonb:='{"start_date":"2025-02-01","end_date":"2025-02-28"}';
 snap jsonb:='{"start_date":"2025-02-28","end_date":"2025-02-28"}';
 b jsonb:='{"opening_date":"2025-01-31","opening_basis":"external_closing_snapshot","ledger_currency":"IQD","certified_complete":true,
  "mappings":[{"account_code":"SYN-STAT-A","section":"assets","line":"Cash","opening_balance":"100.00"},
  {"account_code":"SYN-STAT-Q","section":"net_assets","line":"Fund","opening_balance":"-100.00"},
  {"account_code":"SYN-STAT-R","section":"unclosed_result","line":"Current result","opening_balance":"0"},
  {"account_code":"SYN-STAT-E","section":"unclosed_result","line":"Current result","opening_balance":"0"}]}';
 s jsonb; cf jsonb; d jsonb;
 o jsonb:='{"certified_complete":true,"scope_reference":"SYN-RECON",
  "obligations":[{"obligation_id":"SYN-1","category":"Synthetic documented claim","currency":"XYZ","evidence":"SYN-V1","gross":"20.01","settled_or_released":"3.00"}],
  "control_totals":[{"currency":"XYZ","outstanding":"17.01"}]}';
 k jsonb:='{"certified_complete":true,"assessment_reference":"SYN-ASSESS",
  "indicators":[{"code":"SYN-R","indicator":"Synthetic ratio","unit":"Synthetic unit","owner_reference":"Synthetic owner","response":"Synthetic response",
  "evidence":"SYN-M","observed":"0.00000002","threshold":"0.00000001","comparison":"gt"}]}';
BEGIN
 IF has_table_privilege('authenticated','private.financial_statement_packages','SELECT') OR
  has_function_privilege('anon','public.get_approved_statement_page(integer,jsonb,integer,integer,text)','EXECUTE') OR
  has_function_privilege('authenticated','private.statement_balance_rows(jsonb,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Report workflow must not grant direct evidence access';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
  PERFORM public.get_approved_statement_page(2,snap,100,0,'view'); RAISE EXCEPTION 'Unconfigured report should not return zero balances.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_approved_package_required' THEN RAISE; END IF; END;
 j1:=(public.create_journal_entry('2025-02-10','Synthetic statement receipt','SYN-STAT-R1',pp,
   jsonb_build_array(jsonb_build_object('account_id',cash,'debit','1000.15'),jsonb_build_object('account_id',rev,'credit','1000.15')),gen_random_uuid())->>'journal_entry_id')::uuid;
 j2:=(public.create_journal_entry('2025-02-11','Synthetic statement expenditure','SYN-STAT-E1',pp,
   jsonb_build_array(jsonb_build_object('account_id',exp,'debit','0.07'),jsonb_build_object('account_id',cash,'credit','0.07')),gen_random_uuid())->>'journal_entry_id')::uuid;
 j3:=(public.create_journal_entry('2025-02-12','Synthetic pending receipt','SYN-STAT-R2',pp,
   jsonb_build_array(jsonb_build_object('account_id',cash,'debit','2.00'),jsonb_build_object('account_id',rev,'credit','2.00')),gen_random_uuid())->>'journal_entry_id')::uuid;
 UPDATE public.journal_entries SET status='submitted' WHERE id IN (j1,j2,j3);
 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id IN (j1,j2);
 SELECT entry_number INTO n1 FROM public.journal_entries WHERE id=j1;
 SELECT entry_number INTO n2 FROM public.journal_entries WHERE id=j2;
 SELECT line_number::text INTO l1 FROM public.journal_entry_lines WHERE journal_entry_id=j1 AND account_id=rev;
 SELECT line_number::text INTO l2 FROM public.journal_entry_lines WHERE journal_entry_id=j2 AND account_id=exp;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
  PERFORM public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-NOT-BALANCED',jsonb_set(b,'{mappings,0,opening_balance}','"101"')); RAISE EXCEPTION 'Unbalanced opening got into workflow';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_opening_unbalanced' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-NOT-MAPPED',b #- '{mappings,3}'); RAISE EXCEPTION 'Unmapped ledger movement got into workflow';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_unmapped_posted_accounts' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-WRONG-CURRENCY',jsonb_set(b,'{ledger_currency}','"USD"'));
  RAISE EXCEPTION 'Balance sheet draft accepted conflicting currency.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_ledger_currency_mismatch' THEN RAISE; END IF; END;
 i2:=public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-BALANCED',b);
 second_balance:=public.financial_statement_create(2,'2025-02-28','2025-02-28','SYN-NEW-DRAFT',b);
 BEGIN
  PERFORM public.financial_statement_decide(i2,true,'SYN-SELF'); RAISE EXCEPTION 'Creator approved own draft.';
 EXCEPTION WHEN insufficient_privilege THEN IF SQLERRM<>'statement_independent_reviewer_required' THEN RAISE; END IF; END;
 cf:=jsonb_build_object('method','direct','certified_complete',true,'ledger_currency','IQD','opening_cash','100','closing_cash','1100.08',
  'cash_accounts',jsonb_build_array('SYN-STAT-A'),'movements',jsonb_build_array(
  jsonb_build_object('journal_number',n1,'activity','Synthetic receipts','amount','1000.15','evidence','SYN-CASH-R1'),
  jsonb_build_object('journal_number',n2,'activity','Synthetic payments','amount','-0.07','evidence','SYN-CASH-E1')));
 BEGIN
  PERFORM public.financial_statement_create(3,'2025-02-01','2025-02-28','SYN-CASH-UNMATCHED',jsonb_set(cf,'{closing_cash}','"1100.09"')); RAISE EXCEPTION 'Nonreconciling cash snapshot accepted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_cash_not_reconciled' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.financial_statement_create(3,'2025-02-01','2025-02-28','SYN-WRONG-CURRENCY',jsonb_set(cf,'{ledger_currency}','"USD"'));
  RAISE EXCEPTION 'Cash flow draft accepted conflicting currency.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_ledger_currency_mismatch' THEN RAISE; END IF; END;
 i3:=public.financial_statement_create(3,'2025-02-01','2025-02-28','SYN-CASH-RECON',cf);
 indirect:=public.financial_statement_create(3,'2025-02-01','2025-02-28','SYN-CASH-INDIRECT',
   cf||'{"method":"indirect","operating_activities":["Synthetic receipts","Synthetic payments"],"operating_adjustments":[]}');
 BEGIN
  PERFORM public.financial_statement_create(3,'2025-02-01','2025-02-28','SYN-CASH-INDIRECT-BAD',
   cf||'{"method":"indirect","operating_activities":["Synthetic receipts"],"operating_adjustments":[]}');
  RAISE EXCEPTION 'Nonreconciling indirect method accepted.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_cash_indirect_not_reconciled' THEN RAISE; END IF; END;
 d:=jsonb_build_object('certified_complete',true,'ledger_currency','IQD','department_type','synthetic_dept','attribution',jsonb_build_array(
   jsonb_build_object('journal_number',n1,'line_number',l1,'unit_version_id',unit_version,'amount','1000.15'),
   jsonb_build_object('journal_number',n2,'line_number',l2,'unit_version_id',unit_version,'amount','-0.07')));
 BEGIN
  PERFORM public.financial_statement_create(60,'2025-02-01','2025-02-28','SYN-DEPT-UNMATCHED',jsonb_set(d,'{attribution,0,amount}','"1000.09"')); RAISE EXCEPTION 'Invalid department allocation accepted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_department_attribution_mismatch' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.financial_statement_create(60,'2025-02-01','2025-02-28','SYN-WRONG-CURRENCY',jsonb_set(d,'{ledger_currency}','"USD"'));
  RAISE EXCEPTION 'Department result draft accepted conflicting currency.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_ledger_currency_mismatch' THEN RAISE; END IF; END;
 i60:=public.financial_statement_create(60,'2025-02-01','2025-02-28','SYN-DEPARTMENT',d);
 BEGIN
  PERFORM public.financial_statement_create(62,'2025-02-28','2025-02-28','SYN-DOUBLE',jsonb_set(o,'{obligations}',(o->'obligations')||(o->'obligations')));
  RAISE EXCEPTION 'Duplicate obligation accepted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_obligations_not_reconciled' THEN RAISE; END IF; END;
 i62:=public.financial_statement_create(62,'2025-02-28','2025-02-28','SYN-OBLIGATIONS',o);
 BEGIN
  PERFORM public.financial_statement_create(63,'2025-02-28','2025-02-28','SYN-LOSSY',jsonb_set(k,'{indicators,0,threshold}','0.00000001'));
  RAISE EXCEPTION 'A potentially lossy JSON number was accepted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_invalid_decimal' THEN RAISE; END IF; END;
 i63:=public.financial_statement_create(63,'2025-02-28','2025-02-28','SYN-RISK',k);
 rejected:=public.financial_statement_create(63,'2025-02-28','2025-02-28','SYN-RISK-REJECT',k);
 replacement:=public.financial_statement_create(63,'2025-02-28','2025-02-28','SYN-RISK-REVISION',jsonb_set(k,'{indicators,0,threshold}','"0.00000003"'));
 BEGIN
  PERFORM public.get_approved_statement_page(2,snap,100,0,'view'); RAISE EXCEPTION 'Draft visible in reporting.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_approved_package_required' THEN RAISE; END IF; END;

 PERFORM set_config('request.jwt.claim.sub',reviewer::text,true);
 s:=public.financial_statement_detail(i2);
 IF jsonb_array_length(s->'result_rows')<>6 THEN RAISE EXCEPTION 'Reviewer did not receive the draft preview'; END IF;
 PERFORM public.financial_statement_decide(i2,true,'SYN-APPROVAL');
 PERFORM public.financial_statement_decide(i3,true,'SYN-APPROVAL');
 PERFORM public.financial_statement_decide(indirect,true,'SYN-APPROVAL-INDIRECT');
 PERFORM public.financial_statement_decide(i60,true,'SYN-APPROVAL');
 PERFORM public.financial_statement_decide(i62,true,'SYN-APPROVAL');
 PERFORM public.financial_statement_decide(i63,true,'SYN-APPROVAL');
 PERFORM public.financial_statement_decide(rejected,false,'SYN-REJECTION');
 PERFORM public.financial_statement_decide(replacement,true,'SYN-REPLACEMENT');
 s:=public.get_approved_statement_page(2,snap,100,0,'view');
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(s->'rows') x WHERE x->>'section'='assets' AND (x->>'amount')::numeric=1100.08)
  OR NOT EXISTS(SELECT FROM jsonb_array_elements(s->'rows') x WHERE x->>'section'='unclosed_result' AND (x->>'amount')::numeric=1000.08)
  THEN RAISE EXCEPTION 'Balance sheet values do not reconcile: %',s; END IF;
 s:=public.get_approved_statement_page(3,period,100,0,'view');
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(s->'rows') x WHERE x->>'section'='closing_cash' AND (x->>'amount')::numeric=1100.08)
  THEN RAISE EXCEPTION 'Cash flow close did not reconcile: %',s; END IF;
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(s->'rows') x WHERE x->>'section'='net_operating_cash' AND (x->>'amount')::numeric=1000.08) THEN RAISE EXCEPTION 'Indirect operating cash did not reconcile'; END IF;
 s:=public.get_approved_statement_page(60,period,100,0,'view');
 IF (s->'rows'->0->>'net_result')::numeric IS DISTINCT FROM 1000.08 THEN RAISE EXCEPTION 'Department net result is wrong: %',s; END IF;
 s:=public.get_approved_statement_page(62,snap,100,0,'view');
 IF (s->'rows'->0->>'outstanding_amount')::numeric IS DISTINCT FROM 17.01 THEN RAISE EXCEPTION 'Obligation amount is wrong: %',s; END IF;
 s:=public.get_approved_statement_page(63,snap,100,0,'view');
 IF (s->>'version')::integer IS DISTINCT FROM 3 OR s->'rows'->0->>'threshold_breached' IS DISTINCT FROM 'false'
  THEN RAISE EXCEPTION 'New risk revision not selected correctly: %',s; END IF;
 s:=public.get_approved_statement_page(63,snap||'{"statement_version":1}',100,0,'csv');
 IF s->'rows'->0->>'threshold_breached' IS DISTINCT FROM 'true'
  OR NOT EXISTS(SELECT FROM public.financial_report_run_requests x WHERE x.user_id=reviewer AND x.output_format='csv'
     AND x.filters->>'statement_version'='1' AND x.report_id='financial-63-approved-statement')
   THEN RAISE EXCEPTION 'A historical export was changed or was not version-audited: %',s; END IF;
 UPDATE public.journal_entries SET status='posted' WHERE id=j3;
 BEGIN
  PERFORM public.financial_statement_decide(second_balance,true,'SYN-STALE-LEDGER');
  RAISE EXCEPTION 'Stale draft approved after underlying journal changed.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_changed_since_draft' THEN RAISE; END IF; END;
 s:=public.get_approved_statement_page(2,snap,100,0,'view');
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(s->'rows') x WHERE x->>'section'='assets' AND (x->>'amount')::numeric=1100.08)
   THEN RAISE EXCEPTION 'Approved statement silently changed after ledger posting'; END IF;
 PERFORM set_config('request.jwt.claim.sub',reader::text,true);
 PERFORM public.get_approved_statement_page(2,snap,100,0,'view');
 BEGIN
  PERFORM public.get_approved_statement_page(2,snap,100,0,'csv'); RAISE EXCEPTION 'Viewer exported.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.financial_statement_detail(i2); RAISE EXCEPTION 'Viewer saw raw imported financial evidence.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
 BEGIN
  PERFORM public.get_approved_statement_page(2,snap,100,0,'view'); RAISE EXCEPTION 'Non-accounting operator viewed confidential financial data.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
-- Synthetic old packages, created before the ledger-currency rule: reject
-- approval and normal publication, but preserve their original audit evidence.
INSERT INTO private.financial_statement_packages
 (report_number,period_start,period_end,version,source_reference,payload,preview_rows,created_by,status,
  decided_by,decided_at,decision_reference,result_rows)
VALUES
 (2,'2025-02-28','2025-02-28',99,'SYN-OLD-APPROVED','{"ledger_currency":"USD","certified_complete":true}','[]',
  'bc000000-0000-4000-8000-000000000001','approved','bc000000-0000-4000-8000-000000000002',now(),'SYN-OLD-DECISION','[]'),
 (2,'2025-02-28','2025-02-28',100,'SYN-OLD-DRAFT','{"ledger_currency":"USD","certified_complete":true}','[]',
  'bc000000-0000-4000-8000-000000000001','draft',NULL,NULL,NULL,NULL);
SELECT set_config('test.old_bad_statement_id',(SELECT id::text FROM private.financial_statement_packages
 WHERE report_number=2 AND period_start='2025-02-28' AND period_end='2025-02-28' AND version=100),true);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bc000000-0000-4000-8000-000000000002',true);
DO $$
DECLARE bad_id uuid:=current_setting('test.old_bad_statement_id')::uuid;
BEGIN
 BEGIN
  PERFORM public.financial_statement_decide(bad_id,true,'SYN-CHECK-CURRENCY-AGAIN');
  RAISE EXCEPTION 'Previously drafted conflicting currency was approved.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_ledger_currency_mismatch' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.get_approved_statement_page(2,'{"start_date":"2025-02-28","end_date":"2025-02-28","statement_version":99}',100,0,'view');
  RAISE EXCEPTION 'Historically mislabelled statement was published.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'statement_ledger_currency_mismatch' THEN RAISE; END IF; END;
 IF public.financial_statement_detail(bad_id)->'payload'->>'ledger_currency' IS DISTINCT FROM 'USD' THEN
  RAISE EXCEPTION 'Historical mislabelled package evidence was lost.';
 END IF;
END $$;
RESET ROLE;
ROLLBACK;
