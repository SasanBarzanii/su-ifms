\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('bbbbbbbb-5000-4000-8000-000000000001','authenticated','authenticated','student-editor@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-5000-4000-8000-000000000002','authenticated','authenticated','student-viewer@example.invalid','','{}','{}',now(),now());

-- Synthetic academic options for this suite; no institutional values are seeded.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES (
 'student_finance.academic_options','Student Finance','Synthetic academic test options',
 $academic${"study_levels":[{"value":"Bachelor's"}],"study_modes":[{"value":"morning"},{"value":"parallel"}]}$academic$,
 'json',DATE '2000-01-01',1,'active','bbbbbbbb-5000-4000-8000-000000000001','bbbbbbbb-5000-4000-8000-000000000002',now(),'SYNTHETIC-ACADEMIC-OPTIONS'
);

INSERT INTO public.permissions(module,action,description) VALUES
 ('student_finance','view','synthetic student finance test'),('student_finance','create','synthetic student finance test'),
 ('student_finance','edit','synthetic student finance test'),('student_finance','archive','synthetic student finance test'),
 ('student_finance','manage_enrollments','synthetic student finance test'),('student_finance','view_audit','synthetic student finance test'),('audit','view','synthetic audit test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES('student-finance-editor-test','synthetic'),('student-finance-viewer-test','synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-finance-editor-test' AND (p.module='student_finance' OR (p.module='audit' AND p.action='view'));
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='student-finance-viewer-test' AND p.module='student_finance' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-5000-4000-8000-000000000001',id FROM public.roles WHERE name='student-finance-editor-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-5000-4000-8000-000000000002',id FROM public.roles WHERE name='student-finance-viewer-test';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-5000-4000-8000-000000000001',true);
DO $student_workflow$
DECLARE v_student uuid; v_old_enrollment uuid; v_new_enrollment uuid; v_count integer; v_rejected boolean:=false; v_audit jsonb; v_audit_next jsonb;
BEGIN
 IF NOT public.has_permission('student_finance','create') OR NOT public.has_permission('student_finance','manage_enrollments') THEN
  RAISE EXCEPTION 'Student editor permissions missing';
 END IF;
 v_student:=public.create_student_record('SU-TEST-001','Synthetic Student','خوێندکاری تاقیکردنەوە','طالب تجريبي',
  'student@example.invalid','+9647500000000',DATE '2026-09-01','2026-2027','Faculty of Science','Computer Science',
  'Bachelor''s','parallel',DATE '2026-09-15',true);
 SELECT id INTO v_old_enrollment FROM public.student_enrollments WHERE student_id=v_student AND is_current;
 IF v_old_enrollment IS NULL THEN RAISE EXCEPTION 'Initial current enrollment was not created'; END IF;
 PERFORM public.update_student_record(v_student,'SU-TEST-001','Synthetic Student Updated',NULL,NULL,NULL,NULL,DATE '2026-09-01');
 v_new_enrollment:=public.add_student_enrollment(v_student,'2027-2028','Faculty of Science','Computer Science',
  'Bachelor''s','morning',DATE '2027-09-01',NULL,true);
 SELECT count(*) INTO v_count FROM public.student_enrollments WHERE student_id=v_student AND is_current;
 IF v_count<>1 THEN RAISE EXCEPTION 'Student must have exactly one current enrollment; found %',v_count; END IF;
 PERFORM public.update_student_enrollment(v_old_enrollment,'2026-2027','Faculty of Science','Computer Science',
  'Bachelor''s','parallel',DATE '2026-09-15',DATE '2027-06-30',false);
 IF NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE id=v_old_enrollment AND NOT is_current AND enrollment_end_date=DATE '2027-06-30') THEN
  RAISE EXCEPTION 'Historical enrollment was not preserved';
 END IF;
 PERFORM public.update_student_enrollment(v_new_enrollment,'2027-2028','Faculty of Science','Computer Science',
  'Bachelor''s','morning',DATE '2027-09-01',NULL,true);
 v_rejected:=false;
 BEGIN
  INSERT INTO public.students(student_number,full_name,admission_date) VALUES('FORGED-1','Forged student',CURRENT_DATE);
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Authenticated client directly inserted a student'; END IF;
 v_rejected:=false;
 BEGIN UPDATE public.students SET full_name='Forged update' WHERE id=v_student;
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Authenticated client directly updated student identity'; END IF;
 PERFORM public.archive_student_record(v_student);
 IF NOT EXISTS(SELECT 1 FROM public.students WHERE id=v_student AND archived_at IS NOT NULL AND archived_by=auth.uid()) THEN
  RAISE EXCEPTION 'Student archive was not recorded';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE student_id=v_student) THEN
  RAISE EXCEPTION 'Archiving removed enrollment history';
 END IF;
 v_audit:=public.student_finance_audit_page(v_student,0,1);
 v_audit_next:=public.student_finance_audit_page(v_student,1,1);
 IF (v_audit->>'count')::int<5 OR (v_audit->>'count') IS DISTINCT FROM (v_audit_next->>'count')
   OR jsonb_array_length(v_audit->'rows')<>1 OR jsonb_array_length(v_audit_next->'rows')<>1
   OR jsonb_array_length(public.student_finance_audit_page(v_student,100,1)->'rows')<>0
   OR (v_audit->'rows'->0) ?| ARRAY['old_values','new_values','user_id','ip_address'] THEN
  RAISE EXCEPTION 'Student audit pagination did not preserve totals, order, or metadata-only privacy';
 END IF;
END;
$student_workflow$;
RESET ROLE;

DO $audit_assertions$
DECLARE v_student_id uuid; v_events integer;
BEGIN
 SELECT id INTO v_student_id FROM public.students WHERE student_number='SU-TEST-001';
 SELECT count(*) INTO v_events FROM public.audit_logs WHERE module='student_finance' AND record_id=v_student_id;
 IF v_events<5 THEN RAISE EXCEPTION 'Student and enrollment audit events missing: %',v_events; END IF;
 IF EXISTS(SELECT 1 FROM public.audit_logs WHERE module='student_finance' AND record_id=v_student_id
  AND coalesce(new_values::text,'')||coalesce(old_values::text,'') ILIKE ANY(ARRAY['%student@example.invalid%','%Synthetic Student%','%خوێندکاری تاقیکردنەوە%','%طالب تجريبي%'])) THEN
  RAISE EXCEPTION 'Student PII was copied into audit metadata';
 END IF;
END;
$audit_assertions$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-5000-4000-8000-000000000002',true);
DO $read_only$
DECLARE v_count integer; v_rejected boolean:=false;
BEGIN
 IF NOT public.has_permission('student_finance','view') OR public.has_permission('student_finance','create') THEN
  RAISE EXCEPTION 'Viewer permission boundary is incorrect';
 END IF;
 SELECT count(*) INTO v_count FROM public.students WHERE student_number='SU-TEST-001';
 IF v_count<>1 THEN RAISE EXCEPTION 'Authorized student viewer could not read student record'; END IF;
 BEGIN PERFORM public.archive_student_record((SELECT id FROM public.students WHERE student_number='SU-TEST-001'));
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true; END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Viewer without archive permission archived student'; END IF;
 v_rejected:=false;
 BEGIN PERFORM public.student_finance_audit_page((SELECT id FROM public.students WHERE student_number='SU-TEST-001'),0,25);
 EXCEPTION WHEN insufficient_privilege THEN v_rejected:=true;END;
 IF NOT v_rejected THEN RAISE EXCEPTION 'Ordinary student viewer could read restricted student audit metadata';END IF;
END;
$read_only$;
RESET ROLE;
ROLLBACK;
