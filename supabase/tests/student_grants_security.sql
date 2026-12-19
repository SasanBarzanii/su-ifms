\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('bbbbbbbb-6000-4000-8000-000000000001','authenticated','authenticated','grant-manager@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000002','authenticated','authenticated','grant-viewer@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000003','authenticated','authenticated','grant-program-viewer@example.invalid','','{}','{}',now(),now());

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
 '{"grant_types":[{"value":"synthetic_grant","label_en":"Synthetic grant"}],"funding_sources":[{"value":"synthetic_funder","label_en":"Synthetic funder"}],"administration_modes":[{"value":"synthetic_admin","label_en":"Synthetic administration"}],"payment_frequencies":[{"value":"synthetic_periodic","label_en":"Synthetic periodic","requires_period":true},{"value":"synthetic_missing_period_rule","label_en":"Missing period rule"}],"currencies":[{"value":"TST","label_en":"Test currency"},{"value":"ALT","label_en":"Alternate test currency"}],"payer_types":[{"value":"synthetic_payer","label_en":"Synthetic payer"},{"value":"synthetic_other_payer","label_en":"Other synthetic payer"}],"payment_channels":[{"value":"synthetic_channel","label_en":"Synthetic channel"}],"payer_compatibility":{"synthetic_admin|synthetic_funder":["synthetic_payer"]}}',
 'json',DATE '2026-01-01',DATE '2026-12-31',1,'active',
 'bbbbbbbb-6000-4000-8000-000000000001',now(),
 'bbbbbbbb-6000-4000-8000-000000000002',now(),'SYNTHETIC-GRANT-POLICY-01'
);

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

 v_payment:=public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
  75000,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-01','Bank statement reference BANK-TEST-01');

 SELECT count(*) INTO v_count FROM public.student_grant_disbursements WHERE award_id=v_award;
 IF v_count<>1 OR v_payment IS NULL THEN RAISE EXCEPTION 'Disbursement record was not saved'; END IF;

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
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2030-01-01',DATE '2030-01-31',
   1,'TST',DATE '2030-01-31','synthetic_payer','synthetic_channel','PAYMENT-TEST-OUTSIDE-POLICY','Bank statement reference BANK-TEST-OUTSIDE-POLICY');
 EXCEPTION WHEN SQLSTATE 'P0001' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'A grant payment was accepted outside the effective policy date range'; END IF;

 v_rejected:=false;
 BEGIN
  PERFORM public.record_student_grant_disbursement(v_award,DATE '2026-09-01',DATE '2026-09-30',
   1,'TST',DATE '2026-09-30','synthetic_payer','synthetic_channel','PAYMENT-TEST-04','Bank statement reference BANK-TEST-04');
 EXCEPTION WHEN SQLSTATE '22023' THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Grant disbursement above the approved period amount was accepted'; END IF;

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
RESET ROLE;

DO $grant_audit$
DECLARE v_events integer;
BEGIN
 SELECT count(*) INTO v_events FROM public.audit_logs WHERE module='student_grants'
  AND action IN('GRANT_PROGRAM_CREATED','GRANT_PROGRAM_STATUS_CHANGED','STUDENT_GRANT_AWARDED','STUDENT_GRANT_DISBURSEMENT_RECORDED');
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

