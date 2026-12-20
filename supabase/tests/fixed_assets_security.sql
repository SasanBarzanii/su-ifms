\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('bbbbbbbb-4000-4000-8000-000000000001','authenticated','authenticated','asset-operator@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-4000-4000-8000-000000000002','authenticated','authenticated','asset-no-access@example.invalid','','{}','{}',now(),now());
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES(
 'assets.options','Assets','Synthetic approved asset policy',
 '{"categories":[{"value":"IT equipment","label":"IT equipment"}],"currencies":[{"value":"EUR","label":"Euro"}],"useful_life_months":[10],"residual_value_max_percent":10,"require_supporting_document":true,"capitalization_thresholds":[],"depreciation_start_conventions":[]}',
 'json',DATE '2026-01-01',1,'active',
 'bbbbbbbb-4000-4000-8000-000000000001','bbbbbbbb-4000-4000-8000-000000000002',now(),'ASSET-POLICY-TEST'
);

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
 ('assets','dispose','Synthetic fixed asset test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('fixed-assets-test-role','Synthetic local fixed asset test');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fixed-assets-test-role' AND p.module='assets' AND p.action IN('view','create','edit','dispose');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-4000-4000-8000-000000000001',id FROM public.roles WHERE name='fixed-assets-test-role';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-4000-4000-8000-000000000001',true);

DO $assert_fixed_asset_workflow$
DECLARE
 v_id uuid; v_monthly text; v_accumulated text; v_book text; v_status text; v_count integer;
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

 PERFORM public.dispose_fixed_asset(v_id,'2026-03-15',50.00,'Synthetic disposal test');
 SELECT status INTO v_status FROM public.fixed_assets WHERE id=v_id;
 IF v_status<>'disposed' THEN RAISE EXCEPTION 'Asset disposal did not change status'; END IF;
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
 IF v_count<>3 THEN RAISE EXCEPTION 'Expected create, update and disposal audit events; found %',v_count; END IF;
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
