\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('abababab-7100-4000-8000-000000000001','authenticated','authenticated','synthetic-academics-operator@example.invalid','','{}','{}',now(),now()),
 ('abababab-7100-4000-8000-000000000002','authenticated','authenticated','synthetic-academics-approver@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('synthetic-academics-operator','Disposable academic-option test');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r,public.permissions p
 WHERE r.name='synthetic-academics-operator' AND ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments')) OR (p.module='tuition' AND p.action='manage_schedules'));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'abababab-7100-4000-8000-000000000001',id FROM public.roles WHERE name='synthetic-academics-operator';

INSERT INTO public.institutional_policy_settings(id,setting_key,category,label,value_text,value_type,effective_from,version,status,created_by) VALUES
 ('abababab-7100-4000-8000-000000000003','student_finance.academic_options','Student Finance','Synthetic draft',
 '{"study_levels":[{"value":"synthetic-level"}],"study_modes":[{"value":"synthetic-cohort"}]}','json',DATE '2026-01-01',1,'draft','abababab-7100-4000-8000-000000000001');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','abababab-7100-4000-8000-000000000002',true);
DO $deny$
BEGIN
 BEGIN
  PERFORM public.student_academic_options(DATE '2026-02-01');
  RAISE EXCEPTION 'Unauthorized options were exposed';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $deny$;

SELECT set_config('request.jwt.claim.sub','abababab-7100-4000-8000-000000000001',true);
DO $unconfigured$
BEGIN
 IF jsonb_array_length(public.student_academic_options(DATE '2026-02-01')->'study_modes') <> 0 THEN
  RAISE EXCEPTION 'Unapproved options were resolved';
 END IF;
 BEGIN
  PERFORM public.create_student_record('SYN-ACADEMIC-1','Synthetic academic test',NULL,NULL,NULL,NULL,DATE '2026-02-01',
   '2026-2027','Synthetic facility','Synthetic faculty','synthetic-level','synthetic-cohort',DATE '2026-02-01',true);
  RAISE EXCEPTION 'Enrollment proceeded without approved academic options';
 EXCEPTION WHEN SQLSTATE 'PA001' THEN NULL; END;
 IF EXISTS(SELECT 1 FROM public.students WHERE student_number='SYN-ACADEMIC-1') THEN
  RAISE EXCEPTION 'Rejected enrollment left a partial student record';
 END IF;
END $unconfigured$;

RESET ROLE;
DO $invalid_policy$
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
  VALUES('student_finance.academic_options','Student Finance','Synthetic duplicate',
   '{"study_levels":[{"value":"synthetic-level"},{"value":"SYNTHETIC-LEVEL"}],"study_modes":[{"value":"synthetic-cohort"}]}',
   'json',DATE '2026-01-01',3,'active','abababab-7100-4000-8000-000000000001','abababab-7100-4000-8000-000000000002',now(),'SYN-DUPLICATE');
  RAISE EXCEPTION 'Duplicate study levels activated';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END $invalid_policy$;
UPDATE public.institutional_policy_settings SET status='active',approved_by='abababab-7100-4000-8000-000000000002',approved_at=now(),
 approval_reference='SYN-ACADEMIC-1' WHERE id='abababab-7100-4000-8000-000000000003';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES ('tuition.options','Student Finance','Synthetic Tuition currency',
 '{"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"synthetic-receipt"}]}',
 'json',DATE '2026-01-01',1,'active','abababab-7100-4000-8000-000000000001','abababab-7100-4000-8000-000000000002',now(),'SYN-TUITION-1');

SET LOCAL ROLE authenticated;
DO $custom$
DECLARE v_student_id uuid; fee_schedule_id uuid; v_bad_fee numeric; v_exact_fee_id uuid;
BEGIN
 IF public.student_academic_options(DATE '2026-02-01')->'study_modes'->0->>'value' IS DISTINCT FROM 'synthetic-cohort' THEN
  RAISE EXCEPTION 'Approved custom mode not available';
 END IF;
 v_student_id:=public.create_student_record('SYN-ACADEMIC-1','Synthetic academic test',NULL,NULL,NULL,NULL,DATE '2026-02-01',
   '2026-2027','Synthetic facility','Synthetic faculty','synthetic-level','synthetic-cohort',DATE '2026-02-01',true);
 fee_schedule_id:=public.create_tuition_fee_schedule('2026-2027','Synthetic facility','Synthetic faculty','synthetic-level',
    'synthetic-cohort',100,'IQD',DATE '2026-02-01',NULL,'SYN-TUITION-FEE');
 PERFORM set_config('test.academic_fee_schedule',fee_schedule_id::text,true);
 IF has_function_privilege('authenticated','public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text)','EXECUTE')
  OR has_function_privilege('anon','public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text)','EXECUTE')
  OR has_function_privilege('anon','public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Legacy or anonymous fee-schedule RPC execution unexpectedly granted';
 END IF;
 -- Validate precision at the RPC before PostgreSQL can coerce and round the amount.
 FOREACH v_bad_fee IN ARRAY ARRAY[123.456::numeric,123.450::numeric,0::numeric,-1::numeric,
    10000000000000000::numeric,'NaN'::numeric,'Infinity'::numeric,'-Infinity'::numeric,NULL::numeric]
 LOOP
  BEGIN
   PERFORM public.create_tuition_fee_schedule('2026-2027','Synthetic facility','Precision fixture','synthetic-level',
    'synthetic-cohort',v_bad_fee,'IQD',DATE '2026-02-01',NULL,'SYN-INVALID-FEE-PRECISION');
   RAISE EXCEPTION 'Unsupported annual fee accepted: %',v_bad_fee;
  EXCEPTION WHEN invalid_parameter_value THEN
   IF SQLERRM <> 'Annual fee must be a positive amount with at most 16 integral digits and two decimal places.' THEN RAISE; END IF;
  END;
 END LOOP;
 v_exact_fee_id:=public.create_tuition_fee_schedule('2026-2027','Synthetic facility','Precision fixture','synthetic-level',
    'synthetic-cohort',9999999999999999.99::numeric,'IQD',DATE '2026-02-01',NULL,'SYN-EXACT-FEE-PRECISION');
 PERFORM set_config('test.exact_fee_schedule',v_exact_fee_id::text,true);

 IF NOT EXISTS (SELECT 1 FROM public.student_enrollments e WHERE e.student_id=v_student_id
    AND academic_policy_setting_id='abababab-7100-4000-8000-000000000003') THEN
  RAISE EXCEPTION 'Enrollment did not capture the applied policy';
 END IF;
 BEGIN
  PERFORM public.create_tuition_fee_schedule('2026-2027','Synthetic facility','Synthetic faculty','synthetic-level',
    'unauthorized-mode',100,'IQD',DATE '2026-02-01',NULL,'SYN-BLOCKED');
  RAISE EXCEPTION 'Fee schedule accepted an unapproved mode';
 EXCEPTION WHEN SQLSTATE 'PA002' THEN NULL; END;
END $custom$;
RESET ROLE;
DO $fee$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tuition_fee_schedules WHERE id=current_setting('test.academic_fee_schedule')::uuid
  AND academic_policy_setting_id='abababab-7100-4000-8000-000000000003' AND study_mode='synthetic-cohort') THEN
  RAISE EXCEPTION 'Fee schedule did not use the shared policy';
 END IF;
 IF EXISTS(SELECT 1 FROM public.tuition_fee_schedules WHERE source_reference='SYN-INVALID-FEE-PRECISION')
  OR EXISTS(SELECT 1 FROM public.audit_logs WHERE new_values->>'source_reference'='SYN-INVALID-FEE-PRECISION') THEN
  RAISE EXCEPTION 'Invalid annual fee created a financial record or audit event';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.tuition_fee_schedules WHERE id=current_setting('test.exact_fee_schedule')::uuid
    AND annual_fee::text='9999999999999999.99')
  OR NOT EXISTS(SELECT 1 FROM public.audit_logs WHERE record_id=current_setting('test.exact_fee_schedule')::uuid
    AND action='TUITION_FEE_SCHEDULE_CREATED' AND new_values->>'annual_fee'='9999999999999999.99') THEN
  RAISE EXCEPTION 'Maximum exact annual fee was changed or audit evidence disagreed';
 END IF;
END $fee$;
UPDATE public.institutional_policy_settings SET status='superseded' WHERE id='abababab-7100-4000-8000-000000000003';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES ('student_finance.academic_options','Student Finance','Synthetic later scheme',
 '{"study_levels":[{"value":"synthetic-level"}],"study_modes":[{"value":"synthetic-later"}]}',
 'json',DATE '2026-03-01',2,'active','abababab-7100-4000-8000-000000000001','abababab-7100-4000-8000-000000000002',now(),'SYN-ACADEMIC-2');
SET LOCAL ROLE authenticated;
DO $history$
DECLARE e public.student_enrollments%ROWTYPE;
BEGIN
 SELECT en.* INTO e FROM public.student_enrollments en JOIN public.students s ON s.id=en.student_id WHERE s.student_number='SYN-ACADEMIC-1';
 PERFORM public.update_student_enrollment(e.id,e.academic_year,e.faculty_name,e.department_name,e.study_level,e.study_mode,e.enrollment_start_date,DATE '2026-02-28',false);
 IF NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE id=e.id
    AND academic_policy_setting_id=e.academic_policy_setting_id AND enrollment_end_date=DATE '2026-02-28') THEN
  RAISE EXCEPTION 'Historical end-date edit lost academic provenance';
 END IF;
 IF public.student_academic_options(DATE '2026-02-01')->'study_modes'->0->>'value' IS DISTINCT FROM 'synthetic-cohort'
 OR public.student_academic_options(DATE '2026-03-01')->'study_modes'->0->>'value' IS DISTINCT FROM 'synthetic-later' THEN
  RAISE EXCEPTION 'Academic policy did not resolve by effective date';
 END IF;
END $history$;

RESET ROLE;
ROLLBACK;
