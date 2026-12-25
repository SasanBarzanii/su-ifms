\set ON_ERROR_STOP on
BEGIN;
DO $assert_legacy_plan_creation_closed$
BEGIN
  IF to_regprocedure('public.create_tuition_installment_plan(text,text,text,jsonb)') IS NOT NULL
     AND has_function_privilege('authenticated','public.create_tuition_installment_plan(text,text,text,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'Legacy Tuition plan creation RPC bypasses required effective-dated versioning.';
  END IF;
END;
$assert_legacy_plan_creation_closed$;

DO $assert_legacy_adjustment_endpoints_closed$
DECLARE
  v_function regprocedure;
BEGIN
  FOREACH v_function IN ARRAY ARRAY[
    to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text)'),
    to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text)'),
    to_regprocedure('public.approve_tuition_adjustment(uuid,text)'),
    to_regprocedure('public.reject_tuition_adjustment(uuid,text,text)')
  ]::regprocedure[]
  LOOP
    IF v_function IS NOT NULL AND has_function_privilege('authenticated',v_function,'EXECUTE') THEN
      RAISE EXCEPTION 'Legacy direct Tuition adjustment mutation endpoint % remains executable.',v_function;
    END IF;
  END LOOP;
END;
$assert_legacy_adjustment_endpoints_closed$;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
('bbbbbbbb-6000-4000-8000-000000000001','authenticated','authenticated','tuition-admin@example.invalid','','{}','{}',now(),now()),
('bbbbbbbb-6000-4000-8000-000000000002','authenticated','authenticated','tuition-approver@example.invalid','','{}','{}',now(),now()),
('bbbbbbbb-6000-4000-8000-000000000003','authenticated','authenticated','tuition-viewer@example.invalid','','{}','{}',now(),now());

-- Synthetic academic options for this suite; no institutional values are seeded.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES (
 'student_finance.academic_options','Student Finance','Synthetic academic test options',
 $academic${"study_levels":[{"value":"Bachelor"}],"study_modes":[{"value":"morning"}]}$academic$,
 'json',DATE '2000-01-01',1,'active','bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-ACADEMIC-OPTIONS'
);


INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES (
 'tuition.options','Student Finance','Synthetic Tuition options',
 '{"currencies":[{"value":"IQD","label_en":"Iraqi dinar"},{"value":"USD","label_en":"US dollar"}],"payment_methods":[{"value":"cash","label_en":"Cash"},{"value":"bank_transfer","label_en":"Bank transfer"},{"value":"pos","label_en":"POS"},{"value":"other","label_en":"Other"}]}',
 'json',DATE '2026-01-01',NULL,9001,'active',
 'bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-TUITION-OPTIONS'
);
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES (
 'tuition.adjustments','Student Finance','Synthetic Tuition adjustment options',
 '{"adjustment_types":["discount","waiver","increase"],"calculation_types":["percentage","fixed"],"require_policy_reference":true}',
 'json',DATE '2026-01-01',NULL,9002,'active',
 'bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-TUITION-ADJUSTMENTS'
);

DO $assert_tuition_adjustment_policy_activation$
DECLARE
 v_bad_values jsonb[] := ARRAY[
  '{"adjustment_types":[],"calculation_types":["percentage"],"require_policy_reference":true}'::jsonb,
  '{"adjustment_types":["discount"],"calculation_types":[],"require_policy_reference":true}'::jsonb,
  '{"adjustment_types":["discount"],"calculation_types":["percentage"],"require_policy_reference":null}'::jsonb,
  '{"adjustment_types":["unsupported"],"calculation_types":["percentage"],"require_policy_reference":true}'::jsonb,
  '{"adjustment_types":["discount","discount"],"calculation_types":["percentage"],"require_policy_reference":true}'::jsonb
 ];
 v_bad jsonb; v_index integer:=0; v_rejected boolean;
BEGIN
 FOREACH v_bad IN ARRAY v_bad_values LOOP
  v_index:=v_index+1; v_rejected:=false;
  BEGIN
   INSERT INTO public.institutional_policy_settings(
    setting_key,category,label,value_text,value_type,effective_from,version,status,
    created_by,approved_by,approved_at,approval_reference
   ) VALUES (
    'tuition.adjustments','Student Finance','Invalid synthetic adjustment policy',
    v_bad::text,'json',DATE '2028-01-01',9200+v_index,'active',
    'bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',
    now(),'SYNTHETIC-INVALID-ADJUSTMENT-POLICY'
   );
  EXCEPTION WHEN check_violation THEN v_rejected:=true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Malformed Tuition adjustment policy % was activated.',v_index; END IF;
 END LOOP;
END;
$assert_tuition_adjustment_policy_activation$;


DO $assert_tuition_policy_activation_validation$
DECLARE
  v_bad_values jsonb[] := ARRAY[
    '{"currencies":[],"payment_methods":[{"value":"cash"}]}'::jsonb,
    '{"currencies":[{"value":"iqd"}],"payment_methods":[{"value":"cash"}]}'::jsonb,
    '{"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"Cash"}]}'::jsonb,
    '{"currencies":[{"value":"IQD"},{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}'::jsonb
  ];
  v_bad jsonb;
  v_index integer := 0;
  v_rejected boolean;
BEGIN
  FOREACH v_bad IN ARRAY v_bad_values LOOP
    v_index := v_index + 1;
    v_rejected := false;
    BEGIN
      INSERT INTO public.institutional_policy_settings(
        setting_key,category,label,value_text,value_type,effective_from,version,status,
        created_by,approved_by,approved_at,approval_reference
      ) VALUES (
        'tuition.options','Student Finance','Malformed Tuition options',
        v_bad::text,'json',DATE '2027-01-01',9100+v_index,'active',
        'bbbbbbbb-6000-4000-8000-000000000001',
        'bbbbbbbb-6000-4000-8000-000000000002',
        now(),'SYNTHETIC-INVALID-TUITION-OPTIONS'
      );
    EXCEPTION WHEN check_violation THEN
      v_rejected := true;
    END;
    IF NOT v_rejected THEN
      RAISE EXCEPTION 'Malformed Tuition policy % was activated.',v_index;
    END IF;
  END LOOP;
END;
$assert_tuition_policy_activation_validation$;
INSERT INTO public.permissions(module,action,description) VALUES
('tuition','view','test'),('tuition','manage_schedules','test'),('tuition','approve_schedules','test'),('tuition','create_accounts','test'),('tuition','adjust','test'),('tuition','record_payments','test'),
('student_finance','view','test'),('student_finance','create','test'),('student_finance','manage_enrollments','test'),
('reports','view','test'),('reports','view_student_finance','test'),('audit','view','test') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('tuition-admin-test','synthetic test');
INSERT INTO public.role_permissions(role_id,permission_id) SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='tuition-admin-test' AND (p.module='tuition' OR (p.module='student_finance' AND p.action IN('view','create','manage_enrollments')) OR (p.module='reports' AND p.action IN('view','view_student_finance')) OR (p.module='audit' AND p.action='view'));
INSERT INTO public.user_roles(user_id,role_id)
SELECT u.user_id,r.id FROM public.roles r CROSS JOIN (VALUES
 ('bbbbbbbb-6000-4000-8000-000000000001'::uuid),
 ('bbbbbbbb-6000-4000-8000-000000000002'::uuid)
) AS u(user_id) WHERE r.name='tuition-admin-test';
INSERT INTO public.roles(name,description) VALUES('tuition-adjustment-viewer-test','synthetic viewer without adjustment approval');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='tuition-adjustment-viewer-test'
  AND ((p.module='tuition' AND p.action='view') OR (p.module='student_finance' AND p.action='view'));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000003',id FROM public.roles WHERE name='tuition-adjustment-viewer-test';
UPDATE public.institutional_policy_settings SET status='superseded'
WHERE setting_key='tuition.adjustments' AND version=9002;
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES (
 'tuition.adjustments','Student Finance','Next synthetic Tuition adjustment options',
 '{"adjustment_types":["discount","waiver","increase"],"calculation_types":["percentage","fixed"],"require_policy_reference":true}',
 'json',DATE '2027-01-01',NULL,9003,'active',
 'bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-TUITION-ADJUSTMENTS-2'
);

SELECT set_config('test.tuition_policy_setting_id',(SELECT id::text FROM public.institutional_policy_settings WHERE setting_key='tuition.options' AND version=9001),true);
SELECT set_config('test.tuition_adjustment_policy_setting_id',(SELECT id::text FROM public.institutional_policy_settings WHERE setting_key='tuition.adjustments' AND version=9002),true);
SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
DO $workflow$
DECLARE sid uuid;sid2 uuid;sch uuid;sch2 uuid;pl uuid;pl2 uuid;acc uuid;acc2 uuid;inst uuid;inst2 uuid;pay uuid;target_enrollment uuid;dates_error boolean;report_number integer;expiring_increase uuid;expiring_discount uuid;generated_increase uuid;payment_key uuid:=gen_random_uuid();req uuid;req2 uuid;req3 uuid;receipt jsonb;rep jsonb;register jsonb;policy_options jsonb;rejected boolean;
BEGIN
 sid:=public.create_student_record('TUITION-TEST-1','Tuition Test Student',NULL,NULL,NULL,NULL,DATE '2026-09-01','2026-2027','Faculty of Science','Computer Science','Bachelor','morning',DATE '2026-09-15',true);
 sch:=public.create_tuition_fee_schedule('2026-2027','Faculty of Science','Computer Science','Bachelor','morning',1000000,'IQD',DATE '2026-09-01',NULL,'Synthetic test schedule');
 rejected:=false;BEGIN PERFORM public.activate_tuition_fee_schedule(sch,'SELF-APPROVAL');EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Fee schedule creator approved their own schedule';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.activate_tuition_fee_schedule(sch,'TEST-APPROVAL-001');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 pl:=public.create_tuition_installment_plan_version('Flexible two-part','2026-2027',NULL,'[{"percentage":60,"due_date":"2026-09-01","label":"First installment"},{"percentage":40,"due_date":"2027-01-01","label":"Second installment"}]'::jsonb,DATE '2026-09-01',NULL,NULL);
 rejected:=false;BEGIN PERFORM public.activate_tuition_installment_plan(pl,'SELF-PLAN-APPROVAL');EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Installment plan creator approved their own plan';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.activate_tuition_installment_plan(pl,'TEST-PLAN-APPROVAL-001');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 acc:=public.assess_student_tuition(sid,sch,pl);
 policy_options:=public.tuition_policy_options(DATE '2026-09-01');
 IF policy_options->>'adjustment_policy_setting_id'<>current_setting('test.tuition_adjustment_policy_setting_id')
   OR policy_options->'adjustment_types' IS DISTINCT FROM '["discount","waiver","increase"]'::jsonb
   OR policy_options->'calculation_types' IS DISTINCT FROM '["percentage","fixed"]'::jsonb
   OR policy_options->>'require_policy_reference'<>'true' THEN
  RAISE EXCEPTION 'Effective Tuition adjustment options were not returned to the UI';
 END IF;
 SELECT id INTO inst FROM public.tuition_installments WHERE account_id=acc AND sequence_no=1;
 rejected:=false;
 BEGIN
  IF to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text)') IS NOT NULL THEN
   EXECUTE 'SELECT public.add_tuition_adjustment($1::uuid,$2::uuid,$3::text,$4::text,$5::numeric,$6::date,$7::date,$8::text,$9::text,$10::text)'
    USING acc,inst,'discount','percentage',10,DATE '2026-09-01',NULL,'Legacy direct adjustment','POLICY-TEST','BYPASS';
  ELSIF to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text)') IS NOT NULL THEN
   EXECUTE 'SELECT public.add_tuition_adjustment($1::uuid,$2::uuid,$3::text,$4::text,$5::numeric,$6::date,$7::date,$8::text,$9::text)'
    USING acc,inst,'discount','percentage',10,DATE '2026-09-01',NULL,'Legacy direct adjustment','POLICY-TEST';
  ELSE
   rejected:=true;
  END IF;
 EXCEPTION WHEN insufficient_privilege THEN rejected:=true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'Legacy one-step adjustment RPC bypassed independent approval';END IF;
 req:=public.request_tuition_adjustment(acc,inst,'discount','percentage',10,DATE '2026-08-01',NULL,'Approved early payment discount','POLICY-TEST');

 IF NOT EXISTS(SELECT 1 FROM public.tuition_adjustment_requests WHERE id=req
   AND adjustment_policy_setting_id=current_setting('test.tuition_adjustment_policy_setting_id')::uuid
   AND currency_policy_setting_id=current_setting('test.tuition_policy_setting_id')::uuid
   AND amount=60000 AND currency='IQD') THEN
  RAISE EXCEPTION 'Adjustment request did not retain its exact amount, currency and policy-version provenance';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000003',true);
 register:=public.get_tuition_adjustment_requests('pending');
 IF jsonb_array_length(register)<>0 OR (SELECT count(*) FROM public.tuition_adjustment_requests)<>0 THEN
  RAISE EXCEPTION 'A non-approver with view permission can see another user adjustment request';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 rejected:=false;BEGIN PERFORM public.request_tuition_adjustment(acc,inst,'discount','percentage',1,DATE '2026-09-01',NULL,'Missing policy reference',NULL);EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Adjustment request without required policy reference was accepted';END IF;
 IF EXISTS(SELECT 1 FROM public.tuition_adjustments WHERE request_id=req)
    OR EXISTS(SELECT 1 FROM public.tuition_installments WHERE account_id=acc AND installment_type='discount') THEN
  RAISE EXCEPTION 'Adjustment request was applied before independent approval';
 END IF;
 rejected:=false;BEGIN PERFORM public.approve_tuition_adjustment_request(req,'SELF-APPROVAL');EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Adjustment requester approved their own request';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 rejected:=false;BEGIN PERFORM public.approve_tuition_adjustment_request(req,NULL);EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Adjustment approval without reference was accepted';END IF;
 PERFORM public.approve_tuition_adjustment_request(req,'APPROVAL-TEST');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 IF NOT EXISTS(SELECT 1 FROM public.tuition_adjustments WHERE request_id=req AND amount=60000
   AND created_by='bbbbbbbb-6000-4000-8000-000000000001'
   AND approved_by='bbbbbbbb-6000-4000-8000-000000000002' AND approved_at IS NOT NULL
   AND approval_reference='APPROVAL-TEST'
   AND adjustment_policy_setting_id=current_setting('test.tuition_adjustment_policy_setting_id')::uuid
   AND currency_policy_setting_id=current_setting('test.tuition_policy_setting_id')::uuid) THEN
  RAISE EXCEPTION 'Adjustment approval evidence was not retained';
 END IF;
 req2:=public.request_tuition_adjustment(acc,inst,'discount','percentage',95,DATE '2026-09-01',NULL,'Excess cumulative discount','POLICY-TEST');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 rejected:=false;BEGIN PERFORM public.approve_tuition_adjustment_request(req2,'APPROVAL-EXCESS');EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Cumulative discounts exceeded installment value';END IF;
 PERFORM public.reject_tuition_adjustment_request(req2,'Combined discounts would exceed the installment amount');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 IF NOT EXISTS(SELECT 1 FROM public.tuition_adjustment_requests WHERE id=req2 AND status='rejected'
   AND reviewed_by='bbbbbbbb-6000-4000-8000-000000000002' AND rejection_reason IS NOT NULL) THEN
  RAISE EXCEPTION 'Rejected adjustment request did not retain reviewer evidence';
 END IF;
 req3:=public.request_tuition_adjustment(acc,inst,'increase','percentage',5,DATE '2026-09-01',NULL,'Requester cancellation test','POLICY-TEST');
 register:=public.get_tuition_adjustment_requests('pending');
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(register) AS request_row(item)
   WHERE item->>'id'=req3::text AND (item->>'can_cancel')::boolean) THEN
  RAISE EXCEPTION 'Adjustment request register did not expose requester cancellation eligibility';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 rejected:=false;BEGIN PERFORM public.cancel_tuition_adjustment_request(req3);EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'A different user cancelled another requester''s Tuition adjustment';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 PERFORM public.cancel_tuition_adjustment_request(req3);
 IF NOT EXISTS(SELECT 1 FROM public.tuition_adjustment_requests WHERE id=req3 AND status='cancelled') THEN
  RAISE EXCEPTION 'Requester could not cancel a pending Tuition adjustment request';
 END IF;
 register:=public.get_tuition_adjustment_requests('pending');
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(register) AS request_row(item) WHERE item->>'id'=req3::text) THEN
  RAISE EXCEPTION 'Cancelled Tuition adjustment remained in the pending request register';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.tuition_installments WHERE account_id=acc AND installment_type='discount' AND original_amount=-60000 AND due_date=DATE '2026-09-01') THEN RAISE EXCEPTION 'Approved adjustment did not retain the original installment due date'; END IF;
 SELECT id INTO inst2 FROM public.tuition_installments WHERE account_id=acc AND sequence_no=2;
 rejected:=false;BEGIN PERFORM public.request_tuition_adjustment(acc,inst2,'increase','percentage',5,DATE '2027-02-01',NULL,'Out of period increase test','POLICY-TEST');EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Tuition increase outside its effective month was accepted';END IF;
 rejected:=false;BEGIN PERFORM public.record_tuition_payment(inst,1,DATE '2026-10-05','unconfigured_method',NULL,gen_random_uuid());EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Payment method outside the approved Tuition policy was accepted';END IF;
 rejected:=false;BEGIN PERFORM public.record_tuition_payment(inst,10.005,DATE '2026-10-05','cash',NULL,gen_random_uuid());EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Unsupported payment precision was accepted';END IF;
 IF public.get_tuition_payment_request(inst,payment_key)->'receipt' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'Unknown request unexpectedly has receipt';END IF;
 pay:=public.record_tuition_payment(inst,540000,DATE '2026-10-05','cash','CASH-001',payment_key);
 receipt:=public.get_tuition_payment_request(inst,payment_key)->'receipt';
 IF receipt->>'id' IS DISTINCT FROM pay::text OR (receipt->>'amount')::numeric<>540000 OR receipt->>'reference_number'<>'CASH-001' THEN RAISE EXCEPTION 'Recorded receipt recovery lost evidence';END IF;
 rejected:=false;BEGIN PERFORM public.get_tuition_payment_request(inst2,payment_key);EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Recovery exposed the receipt on another installment';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000003',true);
 rejected:=false;BEGIN PERFORM public.get_tuition_payment_request(inst,payment_key);EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Unauthorized viewer recovered a cashier request';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 IF public.record_tuition_payment(inst,540000,DATE '2026-10-05','cash',' CASH-001 ',payment_key) IS DISTINCT FROM pay
   OR (SELECT count(*) FROM public.tuition_payments WHERE payment_request_id=payment_key)<>1 THEN
   RAISE EXCEPTION 'A retried payment did not return the single original receipt';
 END IF;
 rejected:=false;BEGIN PERFORM public.record_tuition_payment(inst,1,DATE '2026-10-05','cash','CASH-001',payment_key);EXCEPTION WHEN unique_violation THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'A changed payload was accepted under the same payment key';END IF;
 PERFORM set_config('test.tuition_payment_id',pay::text,true);
 receipt:=public.get_tuition_receipt_for_print(pay);
 IF receipt->>'receipt_number' IS NULL OR receipt->>'student_number'<>'TUITION-TEST-1' OR receipt->>'amount'<>'540000.00' THEN RAISE EXCEPTION 'Receipt incomplete: %',receipt; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.tuition_payments WHERE id=pay
  AND payment_method_policy_setting_id=current_setting('test.tuition_policy_setting_id')::uuid
  AND currency_policy_setting_id=(SELECT currency_policy_setting_id FROM public.student_tuition_accounts WHERE id=acc)) THEN
  RAISE EXCEPTION 'Tuition payment did not retain exact policy-version provenance';
 END IF;
 rep:=public.get_tuition_receipt_register('TUITION-TEST-1','2026-2027',DATE '2026-09-01',DATE '2027-06-30');
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rep->'rows') x WHERE x->>'receipt_number'=receipt->>'receipt_number' AND x->>'amount'='540000.00') THEN RAISE EXCEPTION 'Receipt register report omitted the issued receipt';END IF;
 IF (rep->>'count')::int<>1 OR rep->'rows'->0->>'receipt_number'<>receipt->>'receipt_number' THEN RAISE EXCEPTION 'Receipt register did not return the issued receipt'; END IF;
 rejected:=false;BEGIN PERFORM public.record_tuition_payment(inst,1,DATE '2026-09-20','cash',NULL,gen_random_uuid());EXCEPTION WHEN invalid_parameter_value THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Overpayment accepted';END IF;
 register:=public.get_tuition_register(NULL,'2026-2027',NULL,NULL,NULL,NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(register->'rows') x WHERE x->>'installment_id'=inst::text AND x->>'outstanding_amount'='0.00' AND x->>'installment_status'='paid') THEN RAISE EXCEPTION 'Discount was not reflected in installment balance';END IF;
 sch2:=public.create_tuition_fee_schedule('2026-2027','Faculty of Science','Computer Science','Bachelor','morning',1100000,'USD',DATE '2026-09-01',NULL,'Second version test');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.activate_tuition_fee_schedule(sch2,'TEST-APPROVAL-002');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 sid2:=public.create_student_record('TUITION-TEST-2','Tuition Rounding Student',NULL,NULL,NULL,NULL,DATE '2026-09-01','2026-2027','Faculty of Science','Computer Science','Bachelor','morning',DATE '2026-09-15',true);
 pl2:=public.create_tuition_installment_plan_version('Three-part exact allocation','2026-2027',NULL,'[{"percentage":33.3333,"due_date":"2026-09-01","label":"Third 1"},{"percentage":33.3333,"due_date":"2027-01-01","label":"Third 2"},{"percentage":33.3334,"due_date":"2027-05-01","label":"Third 3"}]'::jsonb,DATE '2026-09-01',NULL,NULL);
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.activate_tuition_installment_plan(pl2,'TEST-PLAN-APPROVAL-002');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 acc2:=public.assess_student_tuition(sid2,sch2,pl2);
 IF (SELECT sum(original_amount) FROM public.tuition_installments WHERE account_id=acc2)<>(SELECT annual_fee FROM public.student_tuition_accounts WHERE id=acc2) THEN RAISE EXCEPTION 'Installment rounding does not reconcile to annual tuition';END IF;
 rep:=public.get_tuition_financial_report_page(15,NULL,NULL,'2026-2027',1,0);
 IF rep->'totals'->>'assessed' IS NOT NULL OR jsonb_array_length(rep->'totals'->'by_currency')<>2
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rep->'totals'->'by_currency') c WHERE c->>'currency'='USD' AND (c->>'assessed')::numeric=1100000)
   OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rep->'totals'->'by_currency') c WHERE c->>'currency'='IQD') THEN
  RAISE EXCEPTION 'Different currencies were combined or omitted from full report totals: %',rep;
 END IF;
 -- Both balances and accounting use the same inclusive end date.
 SELECT id INTO inst2 FROM public.tuition_installments WHERE account_id=acc2 AND sequence_no=1;
 expiring_discount:=public.request_tuition_adjustment(acc2,inst2,'discount','fixed',1,DATE '2026-09-01',DATE '2026-09-01','Temporary discount test','POLICY-TEST');
 expiring_increase:=public.request_tuition_adjustment(acc2,inst2,'increase','fixed',2,DATE '2026-09-01',DATE '2026-09-01','Temporary increase test','POLICY-TEST');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.approve_tuition_adjustment_request(expiring_discount,'SYNTHETIC-EXPIRY-DISCOUNT');
 PERFORM public.approve_tuition_adjustment_request(expiring_increase,'SYNTHETIC-EXPIRY-INCREASE');
 SELECT i.id INTO generated_increase FROM public.tuition_installments i
   JOIN public.tuition_adjustments a ON a.id=i.source_adjustment_id WHERE a.request_id=expiring_increase;
 IF private.tuition_effective_reductions(inst2,DATE '2026-08-31')<>0
   OR private.tuition_effective_reductions(inst2,DATE '2026-09-01')<>1
   OR private.tuition_effective_reductions(inst2,DATE '2026-09-02')<>0
   OR private.tuition_effective_installment_amount(generated_increase,DATE '2026-09-01') IS DISTINCT FROM 2
   OR private.tuition_effective_installment_amount(generated_increase,DATE '2026-09-02') IS DISTINCT FROM 0 THEN
  RAISE EXCEPTION 'Balances did not recognize and expire approved tuition adjustments on their effective dates';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 rejected:=false;BEGIN PERFORM public.assess_student_tuition(sid,sch2,pl);EXCEPTION WHEN unique_violation THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Student received a second active tuition assessment';END IF;
 rep:=public.get_tuition_financial_report_page(17,DATE '2026-09-01',DATE '2027-06-30','2026-2027',100,0);
 IF (rep->>'count')::int<1 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rep->'rows') x WHERE x->>'period'='2026-10' AND x->>'receipt_number' IS NOT NULL) THEN RAISE EXCEPTION 'Monthly collections report must group by actual payment date';END IF;
 rejected:=false;BEGIN INSERT INTO public.tuition_payments(receipt_number,installment_id,amount,currency,payment_date,payment_method,received_by) VALUES('FORGED-RECEIPT',inst,1,'IQD',CURRENT_DATE,'cash',auth.uid());EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Direct payment insert allowed';END IF;
 rejected:=false;BEGIN UPDATE public.tuition_payments SET amount=1 WHERE id=pay;EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Authenticated client updated an issued receipt';END IF;
 rejected:=false;BEGIN DELETE FROM public.tuition_payments WHERE id=pay;EXCEPTION WHEN insufficient_privilege THEN rejected:=true;END;
 IF NOT rejected THEN RAISE EXCEPTION 'Authenticated client deleted an issued receipt';END IF;

 -- An actual dated receipt cannot be created for a day that hasn't occurred.
 dates_error:=false;
 BEGIN
  PERFORM public.record_tuition_payment(inst2,100,CURRENT_DATE+1,'cash','SYNTHETIC-FUTURE-RECEIPT',gen_random_uuid());
 EXCEPTION WHEN SQLSTATE 'PA003' THEN dates_error:=true;END;
 IF NOT dates_error THEN RAISE EXCEPTION 'Accepted an actual cash receipt dated tomorrow';END IF;

 -- Effective choices must be resolved across the approved history, independent of management page.
 rep:=public.get_tuition_assessment_choices(sid2,0,1);
 IF rep->'schedule'->>'id' IS DISTINCT FROM sch2::text OR (rep->>'plan_count')::int<2
    OR jsonb_array_length(rep->'plans')<>1 THEN
  RAISE EXCEPTION 'Student selection did not resolve the effective schedule and independently paginate choices: %',rep;
 END IF;
 IF (public.get_tuition_assessment_choices(sid2,1,1)->'plans'->0->>'id') IS NULL THEN
  RAISE EXCEPTION 'An eligible plan was unavailable on the next page';END IF;

 -- Editing an enrollment must not recast its already assessed department in the
 -- receipt, operational register or any Tuition financial report.
 SELECT enrollment_id INTO target_enrollment FROM public.student_tuition_accounts WHERE id=acc;
 PERFORM public.update_student_enrollment(target_enrollment,'2026-2027','Faculty of Science','Revised Student Directory Department',
    'Bachelor','morning',DATE '2026-09-15',NULL,true);
 IF public.get_tuition_receipt(pay)->>'department_name' IS DISTINCT FROM 'Computer Science' THEN
  RAISE EXCEPTION 'Issued receipt changed department after a Student Finance enrollment edit';END IF;
 rep:=public.get_tuition_receipt_register_page('CASH-DOES-NOT-MATCH','2026-2027',NULL,NULL,0,1);
 IF (rep->>'count')::int<>0 THEN RAISE EXCEPTION 'Receipt register search did not filter';END IF;
 rep:=public.get_tuition_receipt_register_page(receipt->>'receipt_number','2026-2027',NULL,NULL,0,1);
 IF (rep->>'count')::int<>1 OR rep->'rows'->0->>'department_name' IS DISTINCT FROM 'Computer Science' THEN
  RAISE EXCEPTION 'Paged receipt did not preserve the assessed department';END IF;
 rep:=public.get_tuition_receipt_register_page(NULL,'2026-2027',NULL,NULL,1,1);
 IF (rep->>'count')::int<>1 OR jsonb_array_length(rep->'rows')<>0 THEN
  RAISE EXCEPTION 'Receipt page did not expose a stable total';END IF;
 rep:=public.get_tuition_register_page('TUITION-TEST-1','2026-2027',NULL,NULL,NULL,NULL,0,1);
 IF (rep->>'count')::int<2 OR jsonb_array_length(rep->'rows')<>1 OR rep->'rows'->0->>'department_name' IS DISTINCT FROM 'Computer Science' THEN
  RAISE EXCEPTION 'Paged installments did not preserve the assessed department or stable total';END IF;
 IF public.get_tuition_register_page('TUITION-TEST-1','2026-2027',NULL,NULL,NULL,NULL,1,1)->'rows'->0->>'installment_id'
  IS NOT DISTINCT FROM rep->'rows'->0->>'installment_id' THEN
  RAISE EXCEPTION 'Next installments page repeated the first row';END IF;
 FOR report_number IN 15..23 LOOP
  rep:=public.get_tuition_financial_report_page(report_number,NULL,NULL,'2026-2027',1,0);
  IF (rep->>'count')::int<1 OR jsonb_array_length(rep->'rows')<>1
    OR jsonb_typeof(rep->'totals'->'by_currency')<>'array'
    OR rep->'rows'->0->>'department_name' IS DISTINCT FROM 'Computer Science' THEN
   RAISE EXCEPTION 'Tuition report % used an unpinned classification or missing complete totals: %',report_number,rep;
  END IF;
 END LOOP;
 PERFORM set_config('test.future_tuition_installment',inst2::text,true);

END;$workflow$;
RESET ROLE;
-- Simulate a receipt imported by the old implementation without modifying it.
INSERT INTO public.tuition_payments(receipt_number,installment_id,amount,currency,payment_date,payment_method,received_by)
SELECT 'SYNTHETIC-LEGACY-FUTURE-TUITION',i.id,100,i.currency,CURRENT_DATE+1,'cash','bbbbbbbb-6000-4000-8000-000000000001'
FROM public.tuition_installments i WHERE i.id=current_setting('test.future_tuition_installment')::uuid;
SET LOCAL ROLE authenticated;
DO $future_legacy$
DECLARE p uuid:=current_setting('test.future_tuition_installment')::uuid; result jsonb; entry jsonb; blocked boolean:=false; pay uuid;
BEGIN
 result:=public.get_tuition_register_page(NULL,'2026-2027',NULL,NULL,NULL,NULL,0,25);
 SELECT x INTO entry FROM jsonb_array_elements(result->'rows') x WHERE x->>'installment_id'=p::text;
 IF entry IS NULL OR (entry->>'paid_amount')::numeric IS DISTINCT FROM 0 OR entry->>'future_receipt_needs_review' IS DISTINCT FROM 'true' THEN
  RAISE EXCEPTION 'Legacy future receipt changed current paid amount or was not flagged';END IF;
 result:=public.get_tuition_receipt_register_page('SYNTHETIC-LEGACY-FUTURE-TUITION',NULL,NULL,NULL,0,5);
 IF result->'rows'->0->>'receipt_status' IS DISTINCT FROM 'future_dated' THEN
  RAISE EXCEPTION 'Historical receipt was removed or not labeled';END IF;
 pay:=(result->'rows'->0->>'receipt_id')::uuid;
 result:=public.get_tuition_receipt(pay);
 IF result->>'receipt_status' IS DISTINCT FROM 'future_dated' OR result->>'net_amount' IS NOT NULL THEN
  RAISE EXCEPTION 'Held receipt detail misrepresented evidence: %',result;END IF;
 result:=public.get_tuition_receipt_register('SYNTHETIC-LEGACY-FUTURE-TUITION',NULL,NULL,NULL);
 IF result->'rows'->0->>'receipt_status' IS DISTINCT FROM 'future_dated' THEN RAISE EXCEPTION 'Legacy register hid hold';END IF;
 result:=public.get_operational_report_page(15,jsonb_build_object('start_date',CURRENT_DATE+1,'end_date',CURRENT_DATE+1),100,0);
 IF (result->>'count')::int<>0 THEN RAISE EXCEPTION 'Generic report recognized held receipt: %',result;END IF;
 result:=public.get_tuition_financial_report_page(23,CURRENT_DATE+1,CURRENT_DATE+1,NULL,10,0);
 IF result->'rows'->0->>'receipt_status' IS DISTINCT FROM 'future_dated' OR (result->'rows'->0->>'installment_amount')::numeric IS DISTINCT FROM 100
 OR result->'rows'->0->>'paid_amount' IS NOT NULL OR result->'totals'->>'collected' IS NOT NULL OR result->>'reconciliation_required' IS DISTINCT FROM 'true' THEN
  RAISE EXCEPTION 'Dedicated receipt report misrepresented held evidence: %',result;END IF;
 result:=public.get_tuition_financial_report_page(17,CURRENT_DATE+1,CURRENT_DATE+1,NULL,10,0);
 IF (result->>'count')::int<>0 THEN RAISE EXCEPTION 'Future receipt was treated as cash already collected';END IF;
 BEGIN
  PERFORM public.record_tuition_payment(p,10,CURRENT_DATE,'cash','SYNTHETIC-UNRESOLVED-LEGACY-RECEIPT',gen_random_uuid());
 EXCEPTION WHEN SQLSTATE 'PA004' THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unresolved legacy receipt allowed additional collection';END IF;
END;
$future_legacy$;
RESET ROLE;
INSERT INTO public.tuition_payments(receipt_number,installment_id,amount,currency,payment_date,payment_method,received_by,created_at)
SELECT r.number,i.id,r.amount,i.currency,(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date-1,'cash','bbbbbbbb-6000-4000-8000-000000000001',CURRENT_TIMESTAMP-interval '3 days'
FROM public.tuition_installments i CROSS JOIN (VALUES ('SYNTHETIC-PAST-HELD',1::numeric),('SYNTHETIC-PAST-EXCESS',99999999::numeric)) r(number,amount)
WHERE i.id=current_setting('test.future_tuition_installment')::uuid;
DO $held_source$ BEGIN
 IF (SELECT count(*) FROM private.tuition_held_journal_events WHERE event_id IN (SELECT id FROM public.tuition_payments WHERE receipt_number LIKE 'SYNTHETIC-PAST-%'))<>2
 OR EXISTS(SELECT 1 FROM private.tuition_journal_events WHERE event_id IN (SELECT id FROM public.tuition_payments WHERE receipt_number LIKE 'SYNTHETIC-PAST-%')) THEN
 RAISE EXCEPTION 'Legacy evidence leaked into recognized source events';END IF;
END $held_source$;
SET LOCAL ROLE authenticated;
DO $review$
DECLARE pay uuid; excess uuid; review_id uuid; excess_review uuid; result jsonb; blocked boolean;
BEGIN
 SELECT id INTO pay FROM public.tuition_payments WHERE receipt_number='SYNTHETIC-PAST-HELD';
 SELECT id INTO excess FROM public.tuition_payments WHERE receipt_number='SYNTHETIC-PAST-EXCESS';
 IF public.get_tuition_receipt(pay)->>'receipt_status' IS DISTINCT FROM 'future_dated' THEN RAISE EXCEPTION 'Aged legacy evidence self-released';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000003',true);
 blocked:=false;BEGIN PERFORM public.request_tuition_receipt_evidence_review(pay,'SYNTHETIC-DOCUMENT','Verify recorded receipt');EXCEPTION WHEN insufficient_privilege THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Viewer requested review';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 review_id:=public.request_tuition_receipt_evidence_review(pay,'SYNTHETIC-DOCUMENT','Verify recorded receipt');
 excess_review:=public.request_tuition_receipt_evidence_review(excess,'SYNTHETIC-EXCESS','Verify excess receipt');
 blocked:=false;BEGIN PERFORM public.decide_tuition_receipt_evidence_review(review_id,'approved','SYNTHETIC-CHECK');EXCEPTION WHEN insufficient_privilege THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Requester self-approved review';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 PERFORM public.decide_tuition_receipt_evidence_review(review_id,'approved','SYNTHETIC-CHECK');
 result:=public.get_tuition_receipt(pay);
 IF result->>'evidence_review_status' IS DISTINCT FROM 'approved' OR result->>'receipt_status' IS DISTINCT FROM 'valid'
 OR (result->>'net_amount')::numeric IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'Verified evidence not recognized: %',result;END IF;
 blocked:=false;BEGIN PERFORM public.decide_tuition_receipt_evidence_review(excess_review,'approved','SYNTHETIC-EXCESS-CHECK');EXCEPTION WHEN SQLSTATE 'PA005' THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Overpayment verification improperly approved';END IF;
 PERFORM public.decide_tuition_receipt_evidence_review(excess_review,'rejected','SYNTHETIC-EXCESS-REJECT');
 IF public.get_tuition_receipt(excess)->>'receipt_status' IS DISTINCT FROM 'future_dated' THEN RAISE EXCEPTION 'Rejected evidence self-released';END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000004',true);
 blocked:=false;BEGIN PERFORM private.tuition_payment_net_paid_for_installment(current_setting('test.future_tuition_installment')::uuid);EXCEPTION WHEN insufficient_privilege THEN blocked:=true;END;
 IF NOT blocked THEN RAISE EXCEPTION 'Unauthorized net paid helper access';END IF;
END $review$;
RESET ROLE;
DO $audit$
DECLARE pay uuid:=current_setting('test.tuition_payment_id')::uuid;
BEGIN
 IF (SELECT count(*) FROM public.audit_logs WHERE record_id=pay AND action='TUITION_PAYMENT_RECEIVED')<>1
   OR NOT EXISTS (SELECT 1 FROM public.audit_logs a JOIN public.tuition_payments p ON p.id=a.record_id
     WHERE a.action='TUITION_PAYMENT_RECEIVED' AND a.record_id=pay AND a.new_values->>'amount'=p.amount::text) THEN
  RAISE EXCEPTION 'A single payment audit must record its exact persisted amount';
 END IF;
END;
$audit$;
DO $receipt_print$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.audit_logs WHERE record_id=current_setting('test.tuition_payment_id')::uuid AND action='TUITION_RECEIPT_PRINT_REQUESTED' AND user_id='bbbbbbbb-6000-4000-8000-000000000001'::uuid) THEN RAISE EXCEPTION 'Receipt print request was not audited';END IF;END $receipt_print$;
ROLLBACK;
