\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('abababab-7200-4000-8000-000000000001','authenticated','authenticated','pagination-hr-viewer@example.invalid','','{}','{}',now(),now()),
 ('abababab-7200-4000-8000-000000000002','authenticated','authenticated','pagination-hr-other@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('hr-pagination-viewer','Synthetic register reviewer');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r,public.permissions p
 WHERE r.name='hr-pagination-viewer' AND p.module='hr' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'abababab-7200-4000-8000-000000000001',id FROM public.roles WHERE name='hr-pagination-viewer';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES ('hr.options','HR','Synthetic employee register options',
   '{"employment_types":[{"value":"synthetic-employee-type"}],"employment_statuses":[{"value":"synthetic-status"}],"job_titles":[{"value":"synthetic-title"}],"contract_types":[{"value":"synthetic-contract"}],"contract_statuses":[{"value":"synthetic-status"}],"organisational_unit_types":[{"value":"synthetic-unit"}],"assignment_types":[{"value":"synthetic-assignment"}]}',
   'json',DATE '2000-01-01',1,'active','abababab-7200-4000-8000-000000000001','abababab-7200-4000-8000-000000000002',now(),'SYN-HR-REGISTER');
SELECT set_config('request.jwt.claim.sub','abababab-7200-4000-8000-000000000001',true);
INSERT INTO public.hr_employees(id,employee_number,full_name,full_name_ku,full_name_ar,job_title,employment_type,employment_status,appointment_date,created_at)
SELECT ('abababab-7299-4000-8000-'||lpad(i::text,12,'0'))::uuid,'SYN-REGISTER-'||i,'Synthetic Register '||i,
 CASE WHEN i=1 THEN 'کارمەندی کۆن' END,CASE WHEN i=2 THEN 'موظف تجريبي' END,
 'synthetic-title','synthetic-employee-type','synthetic-status',DATE '2026-01-01',
 CASE WHEN i=1 THEN TIMESTAMPTZ '2001-01-01 00:00Z' ELSE TIMESTAMPTZ '2002-01-01 00:00Z' END
FROM generate_series(1,1010) i;

SET LOCAL ROLE authenticated;
DO $register$
DECLARE first_page jsonb; second_page jsonb; last_page jsonb; localized jsonb;
BEGIN
 first_page:=public.hr_page_employees('syn-register-',0,50);
 second_page:=public.hr_page_employees('SYN-REGISTER-',50,50);
 last_page:=public.hr_page_employees(' syn-register- ',1000,50);
 IF jsonb_array_length(first_page->'employees')<>50 OR (first_page->>'total')::integer<>1010
 OR jsonb_array_length(last_page->'employees')<>10 OR last_page->'employees'->9->>'employee_number' IS DISTINCT FROM 'SYN-REGISTER-1' THEN
  RAISE EXCEPTION 'Employee register pagination cannot reach its oldest records';
 END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(first_page->'employees') a JOIN jsonb_array_elements(second_page->'employees') b ON a->>'id'=b->>'id') THEN
  RAISE EXCEPTION 'Employee register pages overlap';
 END IF;
 localized:=public.hr_page_employees('کارمەندی',0,10);
 IF (localized->>'total')::integer<>1 OR localized->'employees'->0->>'employee_number' IS DISTINCT FROM 'SYN-REGISTER-1'
 OR localized->'employees'->0 ? 'source_reference' OR localized->'employees'->0 ? 'notes'
 OR (localized->'stats'->>'total')::integer < 1010 THEN
  RAISE EXCEPTION 'Localized employee search, register totals or restricted-field protection incorrect';
 END IF;
 IF (public.hr_page_employees('موظف',0,10)->>'total')::integer<>1 THEN
  RAISE EXCEPTION 'Arabic employee search failed';
 END IF;
 localized:=public.workforce_employee_picker('کارمەندی',0,40,NULL,false,false,NULL);
 IF localized->'employees'->0->>'employee_number' IS DISTINCT FROM 'SYN-REGISTER-1'
  OR localized->'employees'->0 ? 'work_email' OR localized->'employees'->0 ? 'notes'
  OR jsonb_array_length(public.workforce_employee_picker('syn-register-',1000,40,NULL,false,false,NULL)->'employees')<>10 THEN
  RAISE EXCEPTION 'Workforce picker did not reach older employees or exposed unnecessary data';
 END IF;
END $register$;

SELECT set_config('request.jwt.claim.sub','abababab-7200-4000-8000-000000000002',true);
DO $deny$
BEGIN
 BEGIN
  PERFORM public.hr_page_employees('',0,10);
  RAISE EXCEPTION 'Unauthorized employee register read';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.workforce_employee_picker('',0,40,NULL,false,false,NULL);
  RAISE EXCEPTION 'Unauthorized employee picker read';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $deny$;
RESET ROLE;
ROLLBACK;
