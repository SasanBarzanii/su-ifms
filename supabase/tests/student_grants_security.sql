\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('bbbbbbbb-6000-4000-8000-000000000001','authenticated','authenticated','grant-manager@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000002','authenticated','authenticated','grant-viewer@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000003','authenticated','authenticated','grant-program-viewer@example.invalid','','{}','{}',now(),now());

-- Synthetic academic options for this suite; no institutional values are seeded.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES (
 'student_finance.academic_options','Student Finance','Synthetic academic test options',
 $academic${"study_levels":[{"value":"Bachelor's"}],"study_modes":[{"value":"morning"}]}$academic$,
 'json',DATE '2000-01-01',1,'active','bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-ACADEMIC-OPTIONS'
);


INSERT INTO public.permissions(module,action,description) VALUES
 ('student_finance','view','synthetic grant test'),('student_finance','create','synthetic grant test'),
 ('student_finance','manage_enrollments','synthetic grant test'),
 ('student_grants','view','synthetic grant test'),('student_grants','manage_programs','synthetic grant test'),
 ('student_grants','award','synthetic grant test'),('student_grants','record_disbursements','synthetic grant test')
ON CONFLICT(module,action) DO NOTHING;

INSERT INTO public.roles(name,description) VALUES
 ('student-grants-manager-test','synthetic'),('student-grants-viewer-test','synthetic'),('student-grants-program-viewer-test','synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-grants-manager-test' AND
 ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments')) OR p.module='student_grants');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-grants-viewer-test' AND
 ((p.module='student_finance' AND p.action='view') OR (p.module='student_grants' AND p.action='view'));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000001',id FROM public.roles WHERE name='student-grants-manager-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000002',id FROM public.roles WHERE name='student-grants-viewer-test';
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-grants-program-viewer-test' AND p.module='student_grants' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000003',id FROM public.roles WHERE name='student-grants-program-viewer-test';

-- Synthetic test-only policy values prove the module consumes institution-defined options.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,description,value_text,value_type,effective_from,effective_to,version,status,
 created_by,created_at,approved_by,approved_at,approval_reference
) VALUES (
 'student_grants.options','Student Grants','Synthetic grant options','Test-only configuration; no institutional values are seeded.',
 '{"allow_third_party_record_void":true,"grant_types":[{"value":"synthetic_grant","label_en":"Synthetic grant"}],"funding_sources":[{"value":"synthetic_funder","label_en":"Synthetic funder"}],"administration_modes":[{"value":"synthetic_admin","label_en":"Synthetic administration"}],"payment_frequencies":[{"value":"synthetic_periodic","label_en":"Synthetic periodic","requires_period":true,"entitlement_periods":[{"start_date":"2026-09-01","end_date":"2026-09-30"},{"start_date":"2026-10-01","end_date":"2026-10-31"}]},{"value":"synthetic_missing_period_rule","label_en":"Missing period rule"}],"currencies":[{"value":"TST","label_en":"Test currency"},{"value":"ALT","label_en":"Alternate test currency"}],"payer_types":[{"value":"synthetic_treasury","label_en":"Synthetic treasury payer","funding_responsibility":"university_funds"},{"value":"synthetic_payer","label_en":"Synthetic payer","funding_responsibility":"third_party_funds"},{"value":"synthetic_other_payer","label_en":"Other synthetic payer","funding_responsibility":"third_party_funds"},{"value":"synthetic_unclear","label_en":"Unconfigured payer"}],"payment_channels":[{"value":"synthetic_channel","label_en":"Synthetic channel"}],"payer_compatibility":{"synthetic_admin|synthetic_funder":["synthetic_payer","synthetic_treasury","synthetic_unclear"]}}',
 'json',DATE '2026-01-01',DATE '2026-12-31',1,'active',
 'bbbbbbbb-6000-4000-8000-000000000001',now(),
 'bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-GRANT-POLICY-01'
);

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('bbbbbbbb-6000-4000-8000-00000000000'||i)::uuid,'authenticated','authenticated',
 'synthetic-grant-recoveries-'||i||'@example.invalid','','{}','{}',now(),now() FROM generate_series(4,5) i;
INSERT INTO public.user_roles(user_id,role_id)
SELECT u.id,r.id FROM auth.users u CROSS JOIN public.roles r
WHERE r.name='student-grants-manager-test' AND u.email LIKE 'synthetic-grant-recoveries-%@example.invalid';
INSERT INTO public.permissions(module,action,description)
VALUES ('accounting','view','Synthetic grant test'),('accounting','create','Synthetic grant test'),('accounting','approve','Synthetic grant test')
ON CONFLICT (module,action) DO NOTHING;
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-grants-manager-test' AND p.module='accounting' AND p.action IN ('view','create','approve');
INSERT INTO public.currencies(currency_code,currency_name)
VALUES ('TST','Synthetic grant ledger currency') ON CONFLICT DO NOTHING;
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('bbbbbbbb-6000-4000-8000-000000000010','TST-GRANT-EXP','Synthetic grant expense','expense','debit',true,true),
 ('bbbbbbbb-6000-4000-8000-000000000011','TST-GRANT-CASH','Synthetic grant cash','asset','debit',true,true);
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
VALUES ('bbbbbbbb-6000-4000-8000-000000000012','Synthetic October grant accounting','2026','monthly',DATE '2026-10-01',DATE '2026-10-31','open');
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference) VALUES
 ('student_grants.accounting_mappings','Student Grants','Synthetic accounting grant options',
  '{"ledger_currency":"TST","posting_date_rule":"source_date","recovery_cash_account_id":"bbbbbbbb-6000-4000-8000-000000000011","mappings":[{"event":"grant_disbursement","currency":"TST","debit_account_id":"bbbbbbbb-6000-4000-8000-000000000010","credit_account_id":"bbbbbbbb-6000-4000-8000-000000000011"}]}',
  'json',DATE '2026-01-01',1,'active','bbbbbbbb-6000-4000-8000-000000000001','bbbbbbbb-6000-4000-8000-000000000004',now(),'SYNTHETIC-GRANT-ACCOUNTING');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);

DO $grant_workflow$
DECLARE v_student uuid; v_enrollment uuid; v_program uuid; v_award uuid; v_payment uuid; v_rejected boolean:=false; v_count integer;
BEGIN
 IF NOT public.has_permission('student_grants','manage_programs')
  OR NOT public.has_permission('student_grants','award')
  OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant manager permissions missing';
 END IF;
 IF public.student_grant_policy_options()->'grant_types'->0->>'value' <> 'synthetic_grant'
  OR public.student_grant_policy_options(DATE '2026-09-01')->'grant_types'->0->>'value' <> 'synthetic_grant' THEN
  RAISE EXCEPTION 'Student Grants did not load the institution-configured option list for the requested effective date';
 END IF;
 IF public.student_grant_policy_options(DATE '2030-01-01') <> '{}'::jsonb THEN
  RAISE EXCEPTION 'Student Grants returned policy options outside their effective date range';
 END IF;

 v_student:=public.create_student_record('SU-GRANT-TEST-001','Synthetic Grant Student',NULL,NULL,NULL,NULL,
  DATE '2026-09-01','2026-2027','Faculty of Science','Computer Science','Bachelor''s','morning',DATE '2026-09-15',true);

 v_rejected:=false;
 BEGIN
  PERFORM public.create_student_grant_program('TEST-BAD-OPTION','Unsupported option',NULL,NULL,'not_configured','synthetic_funder',
   'Synthetic funder','synthetic_admin','2026-2027','synthetic_periodic',NULL,'TST',DATE '2026-09-01',NULL,'Synthetic reference');
 EXCEPTION WHEN SQLSTATE 'P0001' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A grant programme accepted an option absent from institutional configuration'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.create_student_grant_program('TEST-MISSING-FREQUENCY-RULE','Missing frequency rule',NULL,NULL,'synthetic_grant','synthetic_funder',
   'Synthetic funder','synthetic_admin','2026-2027','synthetic_missing_period_rule',NULL,'TST',DATE '2026-09-01',NULL,'Synthetic reference');
 EXCEPTION WHEN SQLSTATE 'P0001' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A grant programme accepted a payment frequency without requires_period'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.create_student_grant_program('TEST-UNCONFIGURED-DATE','Outside policy dates',NULL,NULL,'synthetic_grant','synthetic_funder',
   'Synthetic funder','synthetic_admin','2026-2027','synthetic_periodic',NULL,'TST',DATE '2030-01-01',NULL,'Synthetic reference');
 EXCEPTION WHEN SQLSTATE 'P0001' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A grant programme was accepted outside the effective configuration period'; END IF;

 SELECT id INTO v_enrollment FROM public.student_enrollments WHERE student_id=v_student AND is_current;

 v_program:=public.create_student_grant_program(
  'TEST-DARMALLA-01','Synthetic Government Student Grant',NULL,NULL,'synthetic_grant','synthetic_funder',
  'Synthetic public funder','synthetic_admin','2026-2027','synthetic_periodic',NULL,'TST',
  DATE '2026-09-01',DATE '2027-06-30','Synthetic policy reference GRANT-TEST-01'
 );
 PERFORM public.set_student_grant_program_status(v_program,'active');

 v_award:=public.create_student_grant_award(v_program,v_student,v_enrollment,75000,'TST',
  DATE '2026-09-01',DATE '2027-06-30','Residence tier A','Eligibility file reference ELIG-TEST-01',
  'Approval reference APPROVAL-TEST-01');

 IF (SELECT status FROM public.student_grant_awards WHERE id=v_award)<>'pending' THEN
  RAISE EXCEPTION 'Submitting an award did not require independent review';
 END IF;
 IF public.create_student_grant_award(v_program,v_student,v_enrollment,75000,'TST',
  DATE '2026-09-01',DATE '2027-06-30','Residence tier A','Eligibility file reference ELIG-TEST-01',
  'Approval reference APPROVAL-TEST-01')<>v_award THEN
  RAISE EXCEPTION 'Exact award request retry was not idempotent';
 END IF;
 BEGIN
  PERFORM public.create_student_grant_award(v_program,v_student,v_enrollment,55000,'TST',
   DATE '2026-09-01',DATE '2027-06-30','Residence tier A','Eligibility file reference ELIG-TEST-01',
   'Approval reference APPROVAL-TEST-01');
  RAISE EXCEPTION 'Conflicting award evidence replay was accepted';
 EXCEPTION WHEN unique_violation THEN IF SQLERRM<>'GRANT_AWARD_REFERENCE_CONFLICT' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.create_student_grant_award(v_program,v_student,v_enrollment,75000,'TST',
   DATE '2026-10-01',DATE '2027-06-30','Residence tier A','Eligibility file reference ELIG-TEST-01',
   'Synthetic alternative external reference');
  RAISE EXCEPTION 'Overlapping programme entitlement was accepted';
 EXCEPTION WHEN unique_violation THEN IF SQLERRM<>'GRANT_AWARD_OVERLAPPING_ENTITLEMENT' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
    1,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','SYNTHETIC-PREVIOUSLY-PENDING','No cash evidence');
  RAISE EXCEPTION 'A pending award accepted a payment';
 EXCEPTION WHEN no_data_found THEN NULL; END;
 BEGIN
  PERFORM public.decide_student_grant_award(v_award,'approved','Synthetic maker cannot approve');
  RAISE EXCEPTION 'Maker could approve their own grant award';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000004',true);
 IF public.decide_student_grant_award(v_award,'approved','Synthetic independent decision')<>v_award THEN
  RAISE EXCEPTION 'Independent award review returned the wrong award';
 END IF;
 IF public.decide_student_grant_award(v_award,'approved','Synthetic independent decision')<>v_award THEN
  RAISE EXCEPTION 'Independent award decision retry not idempotent';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.student_grant_awards WHERE id=v_award AND status='approved' AND approval_policy_id IS NOT NULL) THEN
  RAISE EXCEPTION 'Approved award did not retain its controlling policy';
 END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
    1,'TST',DATE '2026-09-30','synthetic_unclear','synthetic_channel','SYNTHETIC-PAYER-UNRESOLVED','No funding responsibility');
  RAISE EXCEPTION 'Payment processed without explicitly configured funding responsibility';
 EXCEPTION WHEN SQLSTATE 'P0001' THEN IF SQLERRM<>'GRANT_PAYER_FUNDING_REQUIRED' THEN RAISE; END IF; END;

 v_payment:=public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
  75000,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-01','Bank statement reference BANK-TEST-01');

 SELECT count(*) INTO v_count FROM public.student_grant_disbursements WHERE award_id=v_award;
 IF v_count<>1 OR v_payment IS NULL THEN RAISE EXCEPTION 'Disbursement record was not saved'; END IF;

 -- Retrying the actual evidence after the approved period is completely used
 -- must still return the same payment, not a generic cap error or another row.
 IF public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
   75000,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel',' payment-test-01 ','Bank statement reference BANK-TEST-01')<>v_payment THEN
  RAISE EXCEPTION 'A full-period exact payment retry did not return its original id.';
 END IF;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
   74999,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-01','Bank statement reference BANK-TEST-01');
  RAISE EXCEPTION 'A conflicting payment reference silently reused financial evidence.';
 EXCEPTION WHEN unique_violation THEN IF SQLERRM<>'GRANT_PAYMENT_REFERENCE_CONFLICT' THEN RAISE; END IF; END;

 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-10-01',DATE '2026-10-31',
   1,'TST',(now() AT TIME ZONE 'UTC')::date+1,'synthetic_treasury','synthetic_channel','FUTURE-PAYMENT-TEST','Future evidence');
  RAISE EXCEPTION 'Future-dated factual payment evidence was accepted.';
 EXCEPTION WHEN SQLSTATE '22023' THEN IF SQLERRM<>'GRANT_PAYMENT_FUTURE_DATE' THEN RAISE; END IF; END;

 DECLARE invalid_amount numeric;
 BEGIN
  FOREACH invalid_amount IN ARRAY ARRAY[10.005::numeric,'NaN'::numeric,'Infinity'::numeric,10000000000000000::numeric] LOOP
   BEGIN
    PERFORM public.create_student_grant_program('TEST-PROGRAM-PRECISION','Synthetic invalid default amount',NULL,NULL,
      'synthetic_grant','synthetic_funder','Synthetic funder','synthetic_admin',NULL,'synthetic_periodic',
      invalid_amount,'TST',DATE '2026-09-01',NULL,'Synthetic source reference');
    RAISE EXCEPTION 'Invalid programme default amount was accepted: %',invalid_amount;
   EXCEPTION WHEN SQLSTATE '22023' THEN NULL; END;
  END LOOP;
 END;


 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-10-01',DATE '2026-10-31',
   75000,'ALT',DATE '2026-10-31','synthetic_payer','synthetic_channel','PAYMENT-TEST-02','Bank statement reference BANK-TEST-02');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Disbursement with mismatched currency was accepted'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,NULL,NULL,75000,'TST',DATE '2026-10-31',
   'synthetic_payer','synthetic_channel','PAYMENT-TEST-03','Bank statement reference BANK-TEST-03');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Recurring grant disbursement without a covered period was accepted'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-10-01',DATE '2026-10-31',
   1,'TST',DATE '2026-10-31','synthetic_other_payer','synthetic_channel','PAYMENT-TEST-PAYER','Bank statement reference BANK-TEST-PAYER');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A payer excluded by the configured programme compatibility rule was accepted'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2025-12-01',DATE '2025-12-31',
   1,'TST',DATE '2025-12-31','synthetic_payer','synthetic_channel','PAYMENT-TEST-OUTSIDE-POLICY','Bank statement reference BANK-TEST-OUTSIDE-POLICY');
 EXCEPTION WHEN SQLSTATE 'P0001' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A grant payment was accepted outside the effective policy date range'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
   1,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-04','Bank statement reference BANK-TEST-04');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Grant disbursement above the approved period amount was accepted'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.student_grant_disbursements WHERE id=v_payment AND entitlement_period_id IS NOT NULL) THEN
  RAISE EXCEPTION 'The grant disbursement did not preserve its approved entitlement association';
 END IF;
 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-02',DATE '2026-09-30',
   75000,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-OVERLAP','Bank statement reference BANK-TEST-OVERLAP');
 EXCEPTION WHEN SQLSTATE '22023' THEN
  IF SQLERRM <> 'GRANT_ENTITLEMENT_PERIOD_NOT_APPROVED' THEN RAISE; END IF;
  v_rejected:=true;
 END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'An overlap outside the approved entitlement was accepted'; END IF;
 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-10-01',DATE '2026-10-31',
   1.005,'TST',DATE '2026-10-31','synthetic_payer','synthetic_channel','PAYMENT-TEST-PRECISION','Synthetic precision check');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Unsupported grant payment precision was accepted'; END IF;


 v_rejected:=false;
 BEGIN
  INSERT INTO public.student_grant_disbursements(award_id,amount,currency,payment_date,payer_type,payment_channel,payment_reference,source_reference)
  VALUES(v_award,1,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','FORGED-PAYMENT','Forged direct insert');
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Authenticated client directly inserted a disbursement'; END IF;

 v_rejected:=false;
 BEGIN
  UPDATE public.student_grant_awards SET award_amount=1 WHERE id=v_award;
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Authenticated client directly updated an award'; END IF;
END;
$grant_workflow$;

DO $grant_recoveries$
DECLARE
 award_id uuid; payment_id uuid; original uuid; recovery uuid; correction uuid;
 maker text:='bbbbbbbb-6000-4000-8000-000000000001';
 checker text:='bbbbbbbb-6000-4000-8000-000000000004';
 verifier text:='bbbbbbbb-6000-4000-8000-000000000005';
BEGIN
 SELECT id INTO award_id FROM public.student_grant_awards WHERE approval_reference='Approval decision reference AWARD-TEST-01';
 IF award_id IS NULL THEN SELECT id INTO STRICT award_id FROM public.student_grant_awards; END IF;
 payment_id:=public.record_student_grant_disbursement(award_id,DATE '2026-10-01',DATE '2026-10-31',50,'TST',DATE '2026-10-31',
   'synthetic_treasury','synthetic_channel','SYNTHETIC-UNIVERSITY-ORIGINAL','SYNTHETIC-PAYMENT-EVIDENCE');
 original:=public.generate_source_journal('grant_disbursement',payment_id,DATE '2026-10-31');
 UPDATE public.journal_entries SET status='submitted' WHERE id=original;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=original;
 PERFORM set_config('request.jwt.claim.sub',maker,true);

 recovery:=public.transition_student_grant_recovery('request',payment_id,30,'Synthetic recovery reason','RECOVERY-REQUEST');
 IF public.transition_student_grant_recovery('request',payment_id,30,'Synthetic recovery reason','RECOVERY-REQUEST')<>recovery THEN
  RAISE EXCEPTION 'Recovery creation retry was not idempotent.';
 END IF;
 BEGIN
  PERFORM public.transition_student_grant_recovery('request',payment_id,21,'Another recovery','OVER-CAP');
  RAISE EXCEPTION 'Recovery request exceeded the original recorded disbursement.';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
  PERFORM public.transition_student_grant_recovery('approve',recovery,NULL,NULL,'FORGED-DECISION');
  RAISE EXCEPTION 'Recovery requester approved their own request.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;

 PERFORM set_config('request.jwt.claim.sub',checker,true);
 PERFORM public.transition_student_grant_recovery('approve',recovery,NULL,NULL,'SYNTHETIC-INDEPENDENT-DECISION');
 BEGIN
  PERFORM public.transition_student_grant_recovery('confirm',recovery,NULL,NULL,'FORGED-CASH',DATE '2026-10-31');
  RAISE EXCEPTION 'Recovery approver confirmed their own decision.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',verifier,true);
 PERFORM public.transition_student_grant_recovery('confirm',recovery,NULL,NULL,'SYNTHETIC-RECOVERY-CASH',DATE '2026-10-31');
 IF public.transition_student_grant_recovery('confirm',recovery,NULL,NULL,'SYNTHETIC-RECOVERY-CASH',DATE '2026-10-31')<>recovery THEN
  RAISE EXCEPTION 'Recovery confirmation retry was not idempotent.';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 correction:=public.generate_student_grant_recovery_journal(recovery,DATE '2026-10-31');
 IF public.generate_student_grant_recovery_journal(recovery,DATE '2026-10-31')<>correction OR NOT EXISTS(
  SELECT 1 FROM public.journal_entries WHERE id=correction AND status='draft') THEN
  RAISE EXCEPTION 'Recovery did not generate one independently postable journal draft.';
 END IF;
 IF (SELECT amount FROM public.student_grant_disbursements WHERE id=payment_id)<>50 THEN
  RAISE EXCEPTION 'Recovery edited the original payment.';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.list_student_grant_recoveries(50,0)) r
  WHERE (r->>'id')::uuid=recovery AND r->>'journal_status'='draft' AND r->'amount'=to_jsonb('30.00'::text)) THEN
  RAISE EXCEPTION 'Recovery is missing from the authorized reconciliation register.';
 END IF;
 DECLARE external_payment uuid; void_request uuid;
 BEGIN
  SELECT id INTO STRICT external_payment FROM public.student_grant_disbursements WHERE payment_reference='PAYMENT-TEST-01';
  BEGIN
   PERFORM public.transition_student_grant_correction('request',payment_id,5,'Synthetic wrong-funding type',
    'SYNTHETIC-VOID-OWN-FUNDS',NULL,'record_void');
   RAISE EXCEPTION 'University funds were accepted into external record-only void';
  EXCEPTION WHEN check_violation THEN IF SQLERRM<>'GRANT_RECORD_VOID_NOT_AUTHORIZED' THEN RAISE; END IF; END;
  void_request:=public.transition_student_grant_correction('request',external_payment,200,'Synthetic erroneous third-party record',
   'SYNTHETIC-EXTERNAL-VOID',NULL,'record_void');
  PERFORM set_config('request.jwt.claim.sub',checker,true);
  PERFORM public.transition_student_grant_correction('approve',void_request,NULL,NULL,'SYNTHETIC-VOID-APPROVAL');
  PERFORM set_config('request.jwt.claim.sub',verifier,true);
  PERFORM public.transition_student_grant_correction('confirm',void_request,NULL,NULL,'SYNTHETIC-VOID-EVIDENCE',DATE '2026-10-31');
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.list_student_grant_recoveries(50,0)) r
     WHERE r->>'id'=void_request::text AND r->>'mode'='record_void' AND r->>'status'='confirmed'
     AND r->>'void_effective_policy_id' IS NOT NULL AND r->>'journal_id' IS NULL) THEN
   RAISE EXCEPTION 'Third-party no-cash correction did not preserve type, policy and no journal';
  END IF;
  BEGIN
   PERFORM public.generate_student_grant_recovery_journal(void_request,DATE '2026-10-31');
   RAISE EXCEPTION 'Record-only corrections could generate university accounting';
  EXCEPTION WHEN check_violation THEN IF SQLERRM<>'Record-only corrections cannot create a cash journal.' THEN RAISE; END IF; END;
  IF (SELECT amount FROM public.student_grant_disbursements WHERE id=external_payment)<>75000 THEN
   RAISE EXCEPTION 'Record-only correction altered the original payment';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',maker,true);
 END;

 PERFORM set_config('test.grant_recovery_id',recovery::text,true);
 PERFORM set_config('test.grant_recovery_original',original::text,true);
END;
$grant_recoveries$;
RESET ROLE;

DO $grant_recovery_journal$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.operational_report_rows(18,DATE '2026-09-01',DATE '2026-10-31',2026,NULL) result
   WHERE result.data->>'payment_reference'='SYNTHETIC-UNIVERSITY-ORIGINAL')
  OR EXISTS(SELECT 1 FROM private.operational_report_rows(18,DATE '2026-09-01',DATE '2026-10-31',2026,NULL) result
   WHERE result.data->>'payment_reference'='PAYMENT-TEST-01') THEN
   RAISE EXCEPTION 'Report 18 did not follow actual configured university funding responsibility';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM private.financial_journal_links j
  JOIN public.journal_entry_lines d ON d.journal_entry_id=j.journal_id AND d.debit=30
  JOIN public.journal_entry_lines c ON c.journal_entry_id=j.journal_id AND c.credit=30
  WHERE j.kind='grant_recovery' AND j.event_id=current_setting('test.grant_recovery_id')::uuid
  AND j.receipt_journal_id=current_setting('test.grant_recovery_original')::uuid
  AND d.account_id='bbbbbbbb-6000-4000-8000-000000000011'
  AND c.account_id='bbbbbbbb-6000-4000-8000-000000000010') THEN
  RAISE EXCEPTION 'The recovery journal did not debit approved recovery cash and credit the original account.';
 END IF;
 IF (SELECT count(*) FROM public.audit_logs WHERE record_id=current_setting('test.grant_recovery_id')::uuid
    AND action IN ('grant_recovery_request','grant_recovery_approve','grant_recovery_confirm'))<>3 THEN
  RAISE EXCEPTION 'Recovery stages were missing or duplicated in the audit trail.';
 END IF;
END;
$grant_recovery_journal$;

-- A pre-remediation premature payment date is not erased or allowed to become
-- factual automatically just because its future date has now passed. Generate a
-- synthetic normal draft first, then back-date recorded_at as a legacy fixture.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
DO $grant_old_evidence_fixture$
DECLARE award_id uuid; payment_id uuid; journal_id uuid;
BEGIN
 SELECT id INTO STRICT award_id FROM public.student_grant_awards WHERE approval_reference='Approval reference APPROVAL-TEST-01';
 payment_id:=public.record_student_grant_disbursement(award_id,DATE '2026-10-01',DATE '2026-10-31',11.23,'TST',
  DATE '2026-10-31','synthetic_treasury','synthetic_channel','LEGACY-PRE-RECORDED','Synthetic bank reference');
 journal_id:=public.generate_source_journal('grant_disbursement',payment_id,DATE '2026-10-31');
 UPDATE public.journal_entries SET status='submitted' WHERE id=journal_id;
 PERFORM set_config('test.grant_legacy_payment',payment_id::text,true);
 PERFORM set_config('test.grant_legacy_journal',journal_id::text,true);
END;
$grant_old_evidence_fixture$;
RESET ROLE;
UPDATE public.student_grant_disbursements SET recorded_at='2026-10-30 12:00:00+00'
 WHERE id=current_setting('test.grant_legacy_payment')::uuid;

DO $grant_held_report$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.student_grant_disbursements WHERE id=current_setting('test.grant_legacy_payment')::uuid
     AND recorded_before_payment_date AND evidence_reviewed_at IS NULL AND amount=11.23 AND payment_date=DATE '2026-10-31')
  OR EXISTS(SELECT 1 FROM private.grant_journal_events WHERE event_id=current_setting('test.grant_legacy_payment')::uuid)
  OR EXISTS(SELECT 1 FROM private.operational_report_rows(18,DATE '2026-10-01',DATE '2026-10-31',2026,NULL) r
    WHERE r.data->>'payment_reference'='LEGACY-PRE-RECORDED') THEN
  RAISE EXCEPTION 'Premature historical grant evidence leaked into actual accounting/disbursement reporting or was lost.';
 END IF;
END;
$grant_held_report$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
DO $grant_review_and_source$
DECLARE held uuid:=current_setting('test.grant_legacy_payment')::uuid;
 journal uuid:=current_setting('test.grant_legacy_journal')::uuid;
 aid uuid; checker text:='bbbbbbbb-6000-4000-8000-000000000004';
BEGIN
 SELECT award_id INTO aid FROM public.student_grant_disbursements WHERE id=held;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.reconcile_source_journals('grant_disbursement',
    DATE '2026-10-01',DATE '2026-10-31',0)) r WHERE r->>'event_id'=held::text
    AND r->>'status'='evidence_review' AND r->>'journal_id'=journal::text) THEN
  RAISE EXCEPTION 'Held historical source with its existing journal is missing from reconciliation.';
 END IF;
 BEGIN
  PERFORM public.generate_source_journal('grant_disbursement',held,DATE '2026-10-31');
  RAISE EXCEPTION 'A held historical source could regenerate or replay its accounting journal.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'source_evidence_review_required' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.record_student_grant_disbursement(aid,DATE '2026-10-01',DATE '2026-10-31',
   1,'TST',DATE '2026-10-31','synthetic_treasury','synthetic_channel','HELD-FOLLOWUP','Synthetic evidence');
  RAISE EXCEPTION 'A held historical payment did not block further award payments.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.transition_student_grant_recovery('request',held,1,'Synthetic premature cash recovery','HELD-RECOVERY');
  RAISE EXCEPTION 'A held original payment was used for cash recovery.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.approve_student_grant_payment_evidence(held,'Self-verification must fail.');
  RAISE EXCEPTION 'Original payment recorder verified own evidence.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
 BEGIN
  PERFORM public.approve_student_grant_payment_evidence(held,'Unprivileged verification must fail.');
  RAISE EXCEPTION 'A viewer verified payment evidence without the explicit permission.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',checker,true);
 BEGIN
  UPDATE public.journal_entries SET status='posted' WHERE id=journal;
  RAISE EXCEPTION 'A historical held draft was posted before independent evidence review.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED' THEN RAISE; END IF; END;
 IF public.approve_student_grant_payment_evidence(held,'Synthetic independent actual bank evidence')<>held
    OR public.approve_student_grant_payment_evidence(held,'Synthetic independent actual bank evidence')<>held THEN
  RAISE EXCEPTION 'Evidence verification and exact retry must return one original ID.';
 END IF;
 BEGIN
  PERFORM public.approve_student_grant_payment_evidence(held,'Conflicting second decision');
  RAISE EXCEPTION 'Approved payment evidence was overwritten.';
 EXCEPTION WHEN check_violation THEN NULL; END;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.reconcile_source_journals('grant_disbursement',
    DATE '2026-10-01',DATE '2026-10-31',0)) r WHERE r->>'event_id'=held::text
    AND r->>'status'='submitted' AND r->>'journal_id'=journal::text) THEN
  RAISE EXCEPTION 'Verified historical source did not reconcile to its existing submitted journal.';
 END IF;
 UPDATE public.journal_entries SET status='posted' WHERE id=journal;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000001',true);
 IF public.generate_source_journal('grant_disbursement',held,DATE '2026-10-31')<>journal THEN
  RAISE EXCEPTION 'Independent review led to a duplicate journal.';
 END IF;
 PERFORM public.record_student_grant_disbursement(aid,DATE '2026-10-01',DATE '2026-10-31',
  1,'TST',DATE '2026-10-31','synthetic_treasury','synthetic_channel','HELD-FOLLOWUP','Synthetic evidence');
END;
$grant_review_and_source$;
RESET ROLE;
DO $grant_verified_report$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.student_grant_disbursements d WHERE id=current_setting('test.grant_legacy_payment')::uuid
    AND amount=11.23 AND payment_date=DATE '2026-10-31' AND recorded_before_payment_date
    AND evidence_review_reference='Synthetic independent actual bank evidence')
  OR NOT EXISTS(SELECT 1 FROM private.grant_journal_events WHERE event_id=current_setting('test.grant_legacy_payment')::uuid)
  OR NOT EXISTS(SELECT 1 FROM private.operational_report_rows(18,DATE '2026-10-01',DATE '2026-10-31',2026,NULL) r
    WHERE r.data->>'payment_reference'='LEGACY-PRE-RECORDED' AND r.data->>'amount'='11.23')
  OR (SELECT count(*) FROM public.audit_logs WHERE action='GRANT_PAYMENT_EVIDENCE_APPROVED'
     AND record_id=current_setting('test.grant_legacy_payment')::uuid)<>1 THEN
  RAISE EXCEPTION 'Verified legacy payment was not included exactly once, or original evidence changed.';
 END IF;
END;
$grant_verified_report$;

-- If a legacy date is still in the future, even the authorized independent
-- reviewer cannot certify it early or put it into an actual funding report.
WITH inserted AS (
 INSERT INTO public.student_grant_disbursements(award_id,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by,entitlement_period_id,disbursement_policy_id,funding_responsibility)
 SELECT award_id,period_start,period_end,1,currency,(now() AT TIME ZONE 'UTC')::date+1,payer_type,
  payment_channel,'LEGACY-STILL-FUTURE','Synthetic unresolved future evidence',recorded_by,entitlement_period_id,
  disbursement_policy_id,funding_responsibility FROM public.student_grant_disbursements
 WHERE id=current_setting('test.grant_legacy_payment')::uuid RETURNING id
) SELECT set_config('test.grant_future_legacy_payment',id::text,true) FROM inserted;
DO $grant_future_legacy_report$
BEGIN
 IF EXISTS(SELECT 1 FROM private.grant_journal_events WHERE event_id=current_setting('test.grant_future_legacy_payment')::uuid)
  OR EXISTS(SELECT 1 FROM private.operational_report_rows(18,(now() AT TIME ZONE 'UTC')::date+1,
         (now() AT TIME ZONE 'UTC')::date+1,2026,NULL) r WHERE r.data->>'payment_reference'='LEGACY-STILL-FUTURE') THEN
  RAISE EXCEPTION 'A still-future historical date appeared as an actual financial source.';
 END IF;
END;
$grant_future_legacy_report$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000004',true);
DO $grant_future_legacy_review$
DECLARE held uuid:=current_setting('test.grant_future_legacy_payment')::uuid;
BEGIN
 BEGIN
  PERFORM public.approve_student_grant_payment_evidence(held,'Synthetic evidence before date must fail');
  RAISE EXCEPTION 'Future original evidence was verified before the payment date.';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'GRANT_PAYMENT_FUTURE_DATE' THEN RAISE; END IF; END;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.reconcile_source_journals('grant_disbursement',
   (now() AT TIME ZONE 'UTC')::date+1,(now() AT TIME ZONE 'UTC')::date+1,0)) r
   WHERE r->>'event_id'=held::text AND r->>'status'='evidence_review' AND r->>'journal_id' IS NULL) THEN
  RAISE EXCEPTION 'Unlinked future evidence was omitted from the reconciliation queue.';
 END IF;
END;
$grant_future_legacy_review$;
RESET ROLE;

DO $grant_audit$
DECLARE v_events integer;
BEGIN
 SELECT count(*) INTO v_events FROM public.audit_logs WHERE module='student_grants'
  AND action IN('GRANT_PROGRAM_CREATED','GRANT_PROGRAM_STATUS_CHANGED','STUDENT_GRANT_AWARD_SUBMITTED','STUDENT_GRANT_DISBURSEMENT_RECORDED');
 IF v_events<4 THEN RAISE EXCEPTION 'Expected grant audit events were not recorded: %',v_events; END IF;
 IF EXISTS(SELECT 1 FROM public.audit_logs WHERE module='student_grants'
  AND coalesce(new_values::text,'')||coalesce(old_values::text,'') ILIKE '%Synthetic Grant Student%') THEN
  RAISE EXCEPTION 'Student personal data was copied into grant audit metadata';
 END IF;
END;
$grant_audit$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000002',true);
DO $grant_viewer$
DECLARE v_count integer; v_rejected boolean:=false;
BEGIN
 IF NOT public.has_permission('student_grants','view') OR public.has_permission('student_grants','manage_programs') THEN
  RAISE EXCEPTION 'Grant viewer permission boundary is incorrect';
 END IF;
 SELECT count(*) INTO v_count FROM public.student_grant_programs WHERE program_code='TEST-DARMALLA-01';
 IF v_count<>1 THEN RAISE EXCEPTION 'Authorized grant viewer could not read programme'; END IF;
 BEGIN
  PERFORM public.create_student_grant_program('FORGED','Forged',NULL,NULL,'other','other','Other',
   'record_only',NULL,'custom',NULL,'IQD',DATE '2026-09-01',NULL,'Forged source reference');
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Viewer without programme management permission created a programme'; END IF;
END;
$grant_viewer$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000003',true);
DO $grant_program_only$
DECLARE v_programs integer; v_awards integer;
BEGIN
 SELECT count(*) INTO v_programs FROM public.student_grant_programs WHERE program_code='TEST-DARMALLA-01';
 SELECT count(*) INTO v_awards FROM public.student_grant_awards;
 IF v_programs<>1 THEN RAISE EXCEPTION 'Grant-only viewer should be able to view programme metadata'; END IF;
 IF v_awards<>0 THEN RAISE EXCEPTION 'Grant-only viewer without student_finance.view read student award records'; END IF;
END;
$grant_program_only$;
RESET ROLE;
ROLLBACK;

