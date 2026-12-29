\set ON_ERROR_STOP on
BEGIN;
-- Isolated, disposable synthetic fixtures. No institutional default is seeded.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('eeeeeeee-7400-4000-8000-000000000001','authenticated','authenticated','synthetic-mode-maker@example.invalid','','{}','{}',now(),now()),
 ('eeeeeeee-7400-4000-8000-000000000002','authenticated','authenticated','synthetic-mode-reviewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
 ('synthetic-mode-maker','Disposable mode transition regression',false),
 ('synthetic-mode-reviewer','Disposable mode reviewer',false);
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='synthetic-mode-maker' AND ((p.module='hr' AND p.action IN('view','create'))
   OR (p.module='attendance' AND p.action IN('view','manage_modes','approve_modes'))))
 OR (r.name='synthetic-mode-reviewer' AND ((p.module='hr' AND p.action='view')
   OR (p.module='attendance' AND p.action IN('view','approve_modes'))));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'eeeeeeee-7400-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='synthetic-mode-maker'
 UNION ALL SELECT 'eeeeeeee-7400-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='synthetic-mode-reviewer';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference) VALUES
 ('hr.options','Human Resources','Synthetic mode fixture',
  '{"employment_types":[{"value":"test-type"}],"employment_statuses":[{"value":"test-active"}],"job_titles":[{"value":"test-title"}],"contract_types":[{"value":"test-contract"}],"contract_statuses":[{"value":"test-active"}]}',
  'json',CURRENT_DATE-30,1,'active','eeeeeeee-7400-4000-8000-000000000001','eeeeeeee-7400-4000-8000-000000000002',now(),'SYNTHETIC-MODE-HR');
SET LOCAL ROLE authenticated;
DO $mode_switch$
DECLARE
 maker constant text:='eeeeeeee-7400-4000-8000-000000000001';
 reviewer constant text:='eeeeeeee-7400-4000-8000-000000000002';
 employee constant uuid:='eeeeeeee-7400-4000-8000-000000000003';
 initial uuid; automatic uuid; back_to_manual uuid; competing uuid;
 r jsonb; predecessor uuid;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date)
 VALUES(employee,'SYN-MODE-EMP','Synthetic employee','test-title','test-type','test-active',CURRENT_DATE-20);
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE);
 IF r->>'status' IS DISTINCT FROM 'not_configured' THEN RAISE EXCEPTION 'Unexpected default mode: %',r; END IF;
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,operating_mode,effective_from)
 VALUES('university','manual',CURRENT_DATE-5) RETURNING id INTO initial;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES(initial,'approved');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,operating_mode,effective_from)
 VALUES('university','biometric',CURRENT_DATE+1) RETURNING id INTO automatic;
 BEGIN
  INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES(automatic,'approved');
  RAISE EXCEPTION 'Expected creator approval to be rejected' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'The mode change creator cannot approve or reject their own change.' THEN RAISE; END IF;
 END;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM initial::text OR r->>'operating_mode' IS DISTINCT FROM 'manual' THEN
  RAISE EXCEPTION 'Pending successor altered the approved mode: %',r;
 END IF;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision)
 VALUES(automatic,'approved') RETURNING supersedes_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM initial THEN RAISE EXCEPTION 'Missing successor provenance'; END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE);
 IF r->>'assignment_id' IS DISTINCT FROM initial::text OR r->>'operating_mode' IS DISTINCT FROM 'manual' THEN
  RAISE EXCEPTION 'Approved historical manual mode changed: %',r;
 END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM automatic::text OR r->>'operating_mode' IS DISTINCT FROM 'biometric' THEN
  RAISE EXCEPTION 'Approved biometric successor not operative: %',r;
 END IF;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,operating_mode,effective_from,effective_to)
 VALUES('university','manual',CURRENT_DATE+3,CURRENT_DATE+4) RETURNING id INTO back_to_manual;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision)
 VALUES(back_to_manual,'approved') RETURNING supersedes_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM automatic THEN RAISE EXCEPTION 'Missing second successor provenance'; END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+2);
 IF r->>'assignment_id' IS DISTINCT FROM automatic::text THEN RAISE EXCEPTION 'Biometric interval truncated incorrectly: %',r; END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+3);
 IF r->>'assignment_id' IS DISTINCT FROM back_to_manual::text OR r->>'operating_mode' IS DISTINCT FROM 'manual' THEN
  RAISE EXCEPTION 'Second manual successor not operative: %',r;
 END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+5);
 IF r->>'status' IS DISTINCT FROM 'not_configured' THEN RAISE EXCEPTION 'Expired successor revived an older mode: %',r; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_operating_mode_assignments WHERE id IN(initial,automatic) AND effective_to IS NOT NULL) THEN
  RAISE EXCEPTION 'Original open-ended assignment evidence was rewritten';
 END IF;
 -- A separate overlapping finite assignment remains invalid rather than silently replacing history.
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,operating_mode,effective_from)
 VALUES('university','biometric',CURRENT_DATE+4) RETURNING id INTO competing;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 BEGIN
  INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES(competing,'approved');
  RAISE EXCEPTION 'Expected ordinary finite overlap to be rejected' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'This target already has an overlapping approved operating mode period.%' THEN RAISE; END IF;
 END;
END $mode_switch$;
RESET ROLE;
ROLLBACK;
