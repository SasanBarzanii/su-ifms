\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('bbbbbbbb-4000-4000-8000-000000000001','authenticated','authenticated','asset-operator@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-4000-4000-8000-000000000002','authenticated','authenticated','asset-no-access@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-4000-4000-8000-000000000003','authenticated','authenticated','asset-reviewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES(
 'assets.options','Assets','Synthetic approved asset policy',
 '{"categories":[{"value":"IT equipment","label":"IT equipment"}],"currencies":[{"value":"EUR","label":"Euro"}],"useful_life_months":[10],"residual_value_max_percent":10,"require_supporting_document":true,"capitalization_thresholds":[],"depreciation_start_conventions":[]}',
 'json',DATE '2026-01-01',1,'active',
 'bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000002',now(),'ASSET-POLICY-TEST'
);

INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
VALUES
 ('bbbbbbbb-4000-4000-8000-000000000010','SYN-FA-ASSET','Synthetic fixed asset','asset','debit',true,true),
 ('bbbbbbbb-4000-4000-8000-000000000011','SYN-FA-CASH','Synthetic cash','asset','debit',true,true),
 ('bbbbbbbb-4000-4000-8000-000000000012','SYN-FA-DEP','Synthetic depreciation expense','expense','debit',true,true),
 ('bbbbbbbb-4000-4000-8000-000000000013','SYN-FA-ACC','Synthetic accumulated depreciation','asset','credit',true,true),
 ('bbbbbbbb-4000-4000-8000-000000000014','SYN-FA-LOSS','Synthetic gain loss','expense','debit',true,true);
INSERT INTO public.accounting_periods(period_name,financial_year,period_type,start_date,end_date,status)
VALUES('Synthetic asset period','SYNTHETIC-ASSETS','monthly','2026-01-01','2026-03-31','open');
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES
 ('assets.lifecycle','Assets','Synthetic asset lifecycle',
  '{"method":"straight_line","depreciation_fx":"historical_cost","rounding":"cumulative_2","start_convention":"entered_month",
    "disposal_month":"include","require_evidence":true,"capitalization_minimums":{"EUR":500}}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000003',now(),'SYN-ASSET-LIFECYCLE'),
 ('assets.accounting_mappings','Assets','Synthetic asset mappings',
  '{"ledger_currency":"EUR","posting_date_rule":"source_date","mappings":[
    {"event":"asset_acquisition","currency":"EUR","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000010","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000011"},
    {"event":"asset_depreciation","currency":"EUR","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000012","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000013"},
    {"event":"asset_disposal","currency":"EUR","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000011","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000010","gain_loss_account_id":"bbbbbbbb-4000-4000-8000-000000000014"}]}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000003',now(),'SYN-ASSET-ACCOUNTING');

DO $assert_invalid_asset_policy$
DECLARE v_rejected boolean:=false;
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
  VALUES('assets.options','Assets','Invalid test policy','{"categories":[],"currencies":[],"useful_life_months":[],"require_supporting_document":"yes"}','json',DATE '2026-01-01',2,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000002',now(),'INVALID-POLICY');
 EXCEPTION WHEN raise_exception THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Invalid supporting-document policy was activated'; END IF;
END;
$assert_invalid_asset_policy$;

INSERT INTO public.permissions(module,action,description)
VALUES
 ('assets','view','Synthetic fixed asset test'),
 ('assets','create','Synthetic fixed asset test'),
 ('assets','edit','Synthetic fixed asset test'),
 ('assets','dispose','Synthetic fixed asset test'),
 ('accounting','view','Synthetic asset journal test'),('accounting','create','Synthetic asset journal test'),
 ('accounting','approve','Synthetic asset journal test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('fixed-assets-test-role','Synthetic local fixed asset test');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fixed-assets-test-role' AND p.module='assets' AND p.action IN('view','create','edit','dispose');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-4000-4000-8000-000000000001',id FROM public.roles WHERE name='fixed-assets-test-role';

INSERT INTO public.roles(name,description) VALUES('fixed-assets-checker-test-role','Synthetic asset approver');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='fixed-assets-test-role' AND (p.module,p.action) IN
 (('assets','manage_lifecycle'),('assets','approve_lifecycle'),('accounting','view'),('accounting','create'),('accounting','approve'),('reports','view'),('reports','view_assets')))
 OR (r.name='fixed-assets-checker-test-role' AND (p.module,p.action) IN
 (('assets','view'),('assets','approve_lifecycle'),('accounting','view'),('accounting','approve')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-4000-4000-8000-000000000003',id FROM public.roles WHERE name='fixed-assets-checker-test-role';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-4000-4000-8000-000000000001',true);

DO $assert_fixed_asset_workflow$
DECLARE
 v_id uuid; v_monthly text; v_accumulated text; v_book text; v_status text; v_count integer;
 maker uuid:='bbbbbbbb-4000-4000-8000-000000000001';
 checker uuid:='bbbbbbbb-4000-4000-8000-000000000003';
 request_id uuid; journal uuid; source_id uuid; ledger jsonb; report jsonb; report_no integer;
 q1 jsonb:='{"start_date":"2026-01-01","end_date":"2026-03-31"}';
BEGIN
 IF NOT public.has_permission('assets','create') OR NOT public.has_permission('assets','view') THEN
  RAISE EXCEPTION 'Fixed asset test permissions are missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code='EUR' AND currency_name='Euro') THEN
  RAISE EXCEPTION 'Approved asset currency was not synchronized to the shared currency catalogue';
 END IF;

 v_count:=0;
 BEGIN
  INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code)
  VALUES('LOCAL-ASSET-NO-DOC','Synthetic no document','IT equipment','2026-01-01','2026-02-01',1000,100,10,'EUR');
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Asset without required supporting document was accepted'; END IF;
 v_count:=0;
 BEGIN
  INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code,supporting_document_reference)
  VALUES('LOCAL-ASSET-BAD-CAT','Synthetic bad category','Unapproved category','2026-01-01','2026-02-01',1000,100,60,'EUR','DOC');
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Unapproved asset category was accepted'; END IF;
 v_count:=0;
 BEGIN
  INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code,supporting_document_reference)
  VALUES('LOCAL-ASSET-BAD-LIFE','Synthetic bad life','IT equipment','2026-01-01','2026-02-01',1000,100,36,'EUR','DOC');
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Unapproved useful life was accepted'; END IF;
 v_count:=0;
 BEGIN
  INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code,supporting_document_reference)
  VALUES('LOCAL-ASSET-BAD-CURRENCY','Synthetic bad currency','IT equipment','2026-01-01','2026-02-01',1000,100,10,'IQD','DOC');
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Unapproved asset currency was accepted'; END IF;
 v_count:=0;
 BEGIN
  INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code,supporting_document_reference)
  VALUES('LOCAL-ASSET-BAD-RESIDUAL','Synthetic bad residual','IT equipment','2026-01-01','2026-02-01',1000,150,60,'EUR','DOC');
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Residual value above approved percentage was accepted'; END IF;
 INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,
  acquisition_cost,residual_value,useful_life_months,currency_code,location,custodian_name,supporting_document_reference)
 VALUES('LOCAL-ASSET-001','Synthetic computer','IT equipment','2026-01-01','2026-02-01',
  1000.00,100.00,10,'EUR','Test location','Test custodian','ASSET-DOC-001')
 RETURNING id INTO v_id;

 SELECT monthly_depreciation,accumulated_depreciation,net_book_value,status
 INTO v_monthly,v_accumulated,v_book,v_status
 FROM public.list_fixed_asset_register('2026-03-31')
 WHERE asset_tag='LOCAL-ASSET-001';
 IF v_monthly<>'90.00' OR v_accumulated<>'180.00' OR v_book<>'820.00' OR v_status<>'active' THEN
  RAISE EXCEPTION 'Unexpected depreciation estimate: %, %, %, %',v_monthly,v_accumulated,v_book,v_status;
 END IF;

 v_count:=0;
 BEGIN UPDATE public.fixed_assets SET category='Unapproved category' WHERE id=v_id;
 EXCEPTION WHEN raise_exception THEN v_count:=1; END;
 IF v_count<>1 THEN RAISE EXCEPTION 'Asset category edit bypassed the effective policy'; END IF;
 UPDATE public.fixed_assets SET location='Updated test location' WHERE id=v_id;
 IF NOT public.has_permission('assets','edit') THEN RAISE EXCEPTION 'Asset edit permission missing'; END IF;

 request_id:=public.request_asset_lifecycle(v_id,'capitalize',jsonb_build_object(
  'event_date','2026-01-01','evidence','CAP-EVIDENCE','request_id',gen_random_uuid()));
 BEGIN
  PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','SELF');
  RAISE EXCEPTION 'Requester approved own capitalization';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','CAP-APPROVAL');
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 journal:=public.generate_source_journal('asset_acquisition',v_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal;
 BEGIN
  UPDATE public.journal_entries SET status='posted' WHERE id=journal;
  RAISE EXCEPTION 'The maker also posted the source-generated journal';
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM <> 'journal_independent_poster_required' THEN RAISE; END IF;
 END;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);

 -- Old clients may send null or blank for the field left unchanged.
 request_id:=public.request_asset_lifecycle(v_id,'transfer',jsonb_build_object(
  'event_date','2026-02-01','location','New location','custodian',null,'evidence','MOVE','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','MOVE-APPROVAL');
 IF NOT EXISTS(SELECT FROM public.fixed_assets WHERE id=v_id AND location='New location' AND custodian_name='Test custodian') THEN
  RAISE EXCEPTION 'Location-only transfer changed the custodian';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 request_id:=public.request_asset_lifecycle(v_id,'transfer',jsonb_build_object(
  'event_date','2026-02-02','clear_custodian',true,'evidence','CLEAR','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','CLEAR-APPROVAL');
 IF NOT EXISTS(SELECT FROM public.fixed_assets WHERE id=v_id AND location='New location' AND custodian_name IS NULL) THEN
  RAISE EXCEPTION 'Explicit custodian clearing failed or changed the location';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);

 request_id:=public.request_asset_lifecycle(v_id,'depreciate',jsonb_build_object(
  'event_date','2026-02-28','evidence','FEB-EVIDENCE','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','FEB-APPROVAL');
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 ledger:=public.reconcile_source_journals('asset_depreciation',DATE '2026-02-01',DATE '2026-02-28');
 source_id:=(ledger->0->>'event_id')::uuid;
 journal:=public.generate_source_journal('asset_depreciation',source_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);

 report:=public.get_operational_report_page(49,q1,100,0);
 IF NOT EXISTS (SELECT FROM jsonb_array_elements(report->'rows') x WHERE x->>'asset_tag'='LOCAL-ASSET-001'
   AND x->>'location'='New location') THEN
  RAISE EXCEPTION 'The active asset location register did not show the authorized transfer';
 END IF;

 request_id:=public.request_asset_lifecycle(v_id,'dispose',jsonb_build_object(
  'event_date','2026-03-15','proceeds','50.00','reason','Synthetic sale','evidence','SALE-EVIDENCE','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.decide_asset_lifecycle(v_id,request_id,'approved','SALE-APPROVAL');
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 BEGIN
  PERFORM public.generate_source_journal('asset_disposal',v_id);
  RAISE EXCEPTION 'Disposal generated before the final depreciation journal was posted';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'source_asset_depreciation_required' THEN RAISE; END IF;
 END;
 ledger:=public.reconcile_source_journals('asset_depreciation',DATE '2026-03-01',DATE '2026-03-31');
 source_id:=(ledger->0->>'event_id')::uuid;
 journal:=public.generate_source_journal('asset_depreciation',source_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 journal:=public.generate_source_journal('asset_disposal',v_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 ledger:=public.reconcile_source_journals('asset_disposal',DATE '2026-03-01',DATE '2026-03-31');
 IF ledger->0->>'status' IS DISTINCT FROM 'posted' OR (ledger->0->>'journal_amount')::numeric<>1000
   OR NOT EXISTS(SELECT 1 FROM public.journal_entry_lines WHERE journal_entry_id=journal
    AND account_id='bbbbbbbb-4000-4000-8000-000000000014'::uuid AND debit=770) THEN
  RAISE EXCEPTION 'Disposal did not reconcile acquisition, accumulated depreciation, proceeds and loss';
 END IF;
 SELECT status INTO v_status FROM public.fixed_assets WHERE id=v_id;
 IF v_status<>'disposed' THEN RAISE EXCEPTION 'Asset disposal did not change status'; END IF;
 -- Independent asset and accounting approval does not itself grant Financial Reports access.
 BEGIN
  PERFORM public.get_operational_report_page(49,q1,100,0);
  RAISE EXCEPTION 'Asset approver without reporting capabilities opened an asset report';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 report:=public.get_operational_report_page(49,q1,100,0);
 IF (report->>'count')::integer IS DISTINCT FROM 0 THEN
  RAISE EXCEPTION 'The active asset location register included a disposed asset: %',report;
 END IF;
 FOREACH report_no IN ARRAY ARRAY[44,47] LOOP
  report:=public.get_operational_report_page(report_no,q1,100,0);
  IF NOT EXISTS (SELECT FROM jsonb_array_elements(report->'rows') x WHERE x->>'asset_tag'='LOCAL-ASSET-001'
    AND x->>'currency'='EUR' AND (x->>'acquisition_cost')::numeric=1000) THEN
   RAISE EXCEPTION 'Asset acquisition evidence did not match report %: %',report_no,report;
  END IF;
 END LOOP;
 report:=public.get_operational_report_page(45,'{"start_date":"2026-02-28","end_date":"2026-02-28"}',100,0);
 IF NOT EXISTS (SELECT FROM jsonb_array_elements(report->'rows') x WHERE x->>'asset_tag'='LOCAL-ASSET-001'
   AND (x->>'carrying_amount')::numeric=910 AND (x->>'accumulated_depreciation')::numeric=90) THEN
  RAISE EXCEPTION 'Later disposal changed the historical carrying value: %',report;
 END IF;
 report:=public.get_operational_report_page(45,q1,100,0);
 IF (report->>'count')::integer IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'Disposed assets still have carrying value: %',report; END IF;
 report:=public.get_operational_report_page(46,q1,100,0);
 IF (report->>'count')::integer IS DISTINCT FROM 2 OR (SELECT sum((x->>'amount')::numeric) FROM jsonb_array_elements(report->'rows') x) IS DISTINCT FROM 180 THEN
  RAISE EXCEPTION 'Depreciation report did not reconcile to the two effective postings: %',report;
 END IF;
 report:=public.get_operational_report_page(48,q1,100,0);
 IF (report->>'count')::integer IS DISTINCT FROM 1 OR (report->'rows'->0->>'disposal_proceeds')::numeric IS DISTINCT FROM 50 THEN
  RAISE EXCEPTION 'Disposal proceeds did not reconcile to the approved asset disposal: %',report;
 END IF;
 IF has_column_privilege('authenticated','public.fixed_assets','status','UPDATE') THEN
  RAISE EXCEPTION 'Authenticated client can directly change asset status';
 END IF;
 IF has_table_privilege('authenticated','public.fixed_assets','DELETE') THEN
  RAISE EXCEPTION 'Authenticated client can directly delete fixed assets';
 END IF;
END;
$assert_fixed_asset_workflow$;
RESET ROLE;

DO $assert_fixed_asset_audit$
DECLARE v_count integer;
BEGIN
 SELECT count(*) INTO v_count FROM public.audit_logs
 WHERE module='assets' AND table_name='fixed_assets'
  AND record_id IN (SELECT id FROM public.fixed_assets WHERE asset_tag='LOCAL-ASSET-001')
  AND action IN('CREATE','UPDATE','DISPOSE');
 IF v_count<>5 OR (SELECT count(DISTINCT action) FROM public.audit_logs
   WHERE module='assets' AND table_name='fixed_assets' AND action IN('CREATE','UPDATE','DISPOSE')
   AND record_id IN (SELECT id FROM public.fixed_assets WHERE asset_tag='LOCAL-ASSET-001'))<>3 THEN
   RAISE EXCEPTION 'Expected create, three updates and disposal audit events; found %',v_count;
 END IF;
 IF NOT EXISTS (SELECT FROM public.audit_logs
   WHERE module='assets' AND action='transfer_approved'
     AND record_id IN (SELECT id FROM public.fixed_assets WHERE asset_tag='LOCAL-ASSET-001')
     AND old_values->>'custodian'='Test custodian' AND new_values->>'location'='New location'
     AND new_values->'custodian'='null'::jsonb) THEN
   RAISE EXCEPTION 'Explicit clearance was not recorded in transfer decision audit';
 END IF;
 IF EXISTS(SELECT 1 FROM public.audit_logs WHERE module='assets' AND record_id IN (SELECT id FROM public.fixed_assets WHERE asset_tag='LOCAL-ASSET-001')
  AND coalesce(new_values::text,'') ILIKE '%ASSET-DOC-001%') THEN
  RAISE EXCEPTION 'Supporting document reference leaked into audit metadata';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.audit_logs WHERE module='assets' AND table_name='fixed_assets'
  AND record_id IN (SELECT id FROM public.fixed_assets WHERE asset_tag='LOCAL-ASSET-001')
  AND new_values->>'has_supporting_document'='true') THEN
  RAISE EXCEPTION 'Supporting document presence flag missing from audit metadata';
 END IF;
END;
$assert_fixed_asset_audit$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-4000-4000-8000-000000000002',true);
DO $assert_fixed_asset_access_denied$
DECLARE v_rejected boolean:=false; v_count integer;
BEGIN
 SELECT count(*) INTO v_count FROM public.fixed_assets;
 IF v_count<>0 THEN RAISE EXCEPTION 'User without assets.view saw fixed asset records'; END IF;
 BEGIN PERFORM * FROM public.list_fixed_asset_register('2026-03-31');
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true;
 END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Fixed asset register function did not reject user without assets.view'; END IF;
END;
$assert_fixed_asset_access_denied$;
RESET ROLE;

ROLLBACK;
