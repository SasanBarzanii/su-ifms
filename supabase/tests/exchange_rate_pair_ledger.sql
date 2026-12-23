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

INSERT INTO public.exchange_rates(id,currency_code,rate_to_iqd,rate_type,source,effective_date,created_by)
VALUES('bbbbbbbb-4000-4000-8000-000000000081','EUR',1600,'synthetic','legacy synthetic IQD quote',
  DATE '2026-01-01','bbbbbbbb-4000-4000-8000-000000000001');
INSERT INTO public.exchange_rates(id,currency_code,target_currency_code,conversion_rate,rate_type,source,effective_date,created_by)
VALUES('bbbbbbbb-4000-4000-8000-000000000082','EUR','USD',1.250000000000,'synthetic','explicit synthetic USD quote',
  DATE '2026-01-01','bbbbbbbb-4000-4000-8000-000000000001');

DO $validate_pair$
DECLARE mapping jsonb:=jsonb_build_object('event','asset_acquisition','currency','EUR',
 'debit_account_id','bbbbbbbb-4000-4000-8000-000000000010','credit_account_id','bbbbbbbb-4000-4000-8000-000000000011',
 'exchange_rate_id','bbbbbbbb-4000-4000-8000-000000000081','rounding','exact');
 config jsonb:=jsonb_build_object('ledger_currency','USD','posting_date_rule','source_date','mappings',jsonb_build_array(mapping));
BEGIN
 IF NOT EXISTS(SELECT FROM public.exchange_rates WHERE id='bbbbbbbb-4000-4000-8000-000000000081'
   AND rate_to_iqd=1600 AND conversion_rate IS NULL AND target_currency_code='IQD') THEN
    RAISE EXCEPTION 'Legacy rate lost its explicit original basis';
 END IF;
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
    created_by,approved_by,approved_at,approval_reference)
  VALUES('assets.accounting_mappings','Assets','Synthetic wrong rate',config::text,
   'json',DATE '2026-01-01',1,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000003',now(),'SYN-WRONG-PAIR');
  RAISE EXCEPTION 'EUR to IQD quote was accepted for a USD asset ledger';
 EXCEPTION WHEN check_violation THEN
   IF SQLERRM<>'Foreign currency mappings require an approved rate and rounding rule.' THEN RAISE; END IF;
 END;
END;
$validate_pair$;

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES
 ('assets.lifecycle','Assets','Synthetic asset lifecycle',
  '{"method":"straight_line","depreciation_fx":"historical_cost","rounding":"cumulative_2","start_convention":"entered_month",
    "disposal_month":"include","require_evidence":true,"capitalization_minimums":{"EUR":500}}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000003',now(),'SYN-ASSET-LIFECYCLE'),
 ('assets.accounting_mappings','Assets','Synthetic asset mappings',
  '{"ledger_currency":"USD","posting_date_rule":"source_date","mappings":[
    {"event":"asset_acquisition","currency":"EUR","exchange_rate_id":"bbbbbbbb-4000-4000-8000-000000000082","rounding":"exact","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000010","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000011"},
    {"event":"asset_depreciation","currency":"EUR","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000012","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000013"},
    {"event":"asset_disposal","currency":"EUR","exchange_rate_id":"bbbbbbbb-4000-4000-8000-000000000082","rounding":"exact","debit_account_id":"bbbbbbbb-4000-4000-8000-000000000011","credit_account_id":"bbbbbbbb-4000-4000-8000-000000000010","gain_loss_account_id":"bbbbbbbb-4000-4000-8000-000000000014"}]}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000003',now(),'SYN-ASSET-ACCOUNTING');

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
 (('assets','manage_lifecycle'),('assets','approve_lifecycle'),('accounting','view'),('accounting','create'),('accounting','approve')))
 OR (r.name='fixed-assets-checker-test-role' AND (p.module,p.action) IN
 (('assets','view'),('assets','approve_lifecycle'),('accounting','view'),('accounting','approve')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-4000-4000-8000-000000000003',id FROM public.roles WHERE name='fixed-assets-checker-test-role';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-4000-4000-8000-000000000001',true);


DO $asset_fx$
DECLARE
 maker text:='bbbbbbbb-4000-4000-8000-000000000001';
 checker text:='bbbbbbbb-4000-4000-8000-000000000003';
 rate_id uuid:='bbbbbbbb-4000-4000-8000-000000000082';
 asset_id uuid; request_id uuid; journal_id uuid; source_id uuid; month date;
BEGIN
 INSERT INTO public.fixed_assets(asset_tag,asset_name,category,acquisition_date,depreciation_start_date,acquisition_cost,
  residual_value,useful_life_months,currency_code,supporting_document_reference)
 VALUES('SYN-USD-FA','Synthetic EUR asset for USD ledger','IT equipment','2026-01-01','2026-02-01',
   1000,100,10,'EUR','SYNTHETIC') RETURNING id INTO asset_id;
 request_id:=public.request_asset_lifecycle(asset_id,'capitalize',jsonb_build_object(
  'event_date','2026-01-01','evidence','FX-CAP','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.decide_asset_lifecycle(asset_id,request_id,'approved','FX-CAP-APPROVE');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 journal_id:=public.generate_source_journal('asset_acquisition',asset_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal_id;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal_id;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 request_id:=public.request_asset_lifecycle(asset_id,'depreciate',jsonb_build_object(
  'event_date','2026-02-28','evidence','FX-DEP','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.decide_asset_lifecycle(asset_id,request_id,'approved','FX-DEP-APPROVE');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 request_id:=public.request_asset_lifecycle(asset_id,'dispose',jsonb_build_object(
  'event_date','2026-03-15','proceeds','50.00','reason','Synthetic FX fixture','evidence','FX-DISP','request_id',gen_random_uuid()));
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.decide_asset_lifecycle(asset_id,request_id,'approved','FX-DISP-APPROVE');
 FOREACH month IN ARRAY ARRAY[DATE '2026-02-01',DATE '2026-03-01']
 LOOP
   PERFORM set_config('request.jwt.claim.sub',maker,true);
   source_id:=(public.reconcile_source_journals('asset_depreciation',month,(month+interval '1 month - 1 day')::date)->0->>'event_id')::uuid;
   journal_id:=public.generate_source_journal('asset_depreciation',source_id);
   UPDATE public.journal_entries SET status='submitted' WHERE id=journal_id;
   PERFORM set_config('request.jwt.claim.sub',checker,true);
   UPDATE public.journal_entries SET status='posted' WHERE id=journal_id;
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 journal_id:=public.generate_source_journal('asset_disposal',asset_id);
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal_id;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=journal_id;
 RESET ROLE;
 IF NOT EXISTS (SELECT FROM private.financial_journal_links l WHERE l.event_id=asset_id AND l.kind='asset_acquisition'
     AND l.source_currency='EUR' AND l.journal_currency='USD' AND l.source_amount=1000 AND l.journal_amount=1250 AND l.exchange_rate_id=rate_id)
    OR (SELECT count(*) FROM private.financial_journal_links l WHERE l.kind='asset_depreciation'
     AND l.journal_currency='USD' AND l.journal_amount=112.50 AND l.exchange_rate_id=rate_id)<>2
    OR NOT EXISTS (SELECT FROM private.financial_journal_links l JOIN public.journal_entry_lines j ON j.journal_entry_id=l.journal_id
       WHERE l.event_id=asset_id AND l.kind='asset_disposal' AND l.exchange_rate_id=rate_id AND l.journal_amount=1250
         AND j.account_id='bbbbbbbb-4000-4000-8000-000000000011' AND j.debit=62.50) THEN
   RAISE EXCEPTION 'EUR asset cost, historic depreciation or disposal did not reconcile with the approved exact EUR to USD quote';
 END IF;
END;
$asset_fx$;
ROLLBACK;
