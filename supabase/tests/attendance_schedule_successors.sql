\set ON_ERROR_STOP on
BEGIN;
-- Isolated synthetic schedule history with explicit ordinary-overlap prohibition.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('eeeeeeee-7500-4000-8000-000000000001','authenticated','authenticated','synthetic-schedule-maker@example.invalid','','{}','{}',now(),now()),
 ('eeeeeeee-7500-4000-8000-000000000002','authenticated','authenticated','synthetic-schedule-reviewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
 ('synthetic-schedule-maker','Disposable schedule successor maker',false),('synthetic-schedule-reviewer','Disposable schedule successor reviewer',false);
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='synthetic-schedule-maker' AND ((p.module='hr' AND p.action IN('view','create','manage_org_structure','manage_assignments'))
  OR (p.module='attendance' AND p.action IN('view','manage_schedules','manage_assignments','approve_assignments'))))
 OR (r.name='synthetic-schedule-reviewer' AND ((p.module='hr' AND p.action='view')
  OR (p.module='attendance' AND p.action IN('view','approve_assignments','approve_schedules'))));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'eeeeeeee-7500-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='synthetic-schedule-maker'
 UNION ALL SELECT 'eeeeeeee-7500-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='synthetic-schedule-reviewer';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference) VALUES
 ('hr.options','Human Resources','Synthetic schedule HR fixture',
 '{"employment_types":[{"value":"test-type"}],"employment_statuses":[{"value":"test-active"}],"job_titles":[{"value":"test-title"}],"contract_types":[{"value":"test-contract"}],"contract_statuses":[{"value":"test-active"}],"organisational_unit_types":[{"value":"test-unit"}],"assignment_types":[{"value":"test-assignment"}]}',
 'json',CURRENT_DATE-30,1,'active','eeeeeeee-7500-4000-8000-000000000001','eeeeeeee-7500-4000-8000-000000000002',now(),'SYN-SCHEDULE-HR'),
 ('attendance.options','Attendance','Synthetic schedule fixture',
 '{"schedule_types":[{"value":"test-schedule"}],"shift_types":[{"value":"test-shift"}],"attendance_statuses":[],"holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],"allow_overnight_shifts":false,"allow_split_shifts":false,"manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false}',
 'json',CURRENT_DATE-30,1,'active','eeeeeeee-7500-4000-8000-000000000001','eeeeeeee-7500-4000-8000-000000000002',now(),'SYN-SCHEDULE-ATTENDANCE');
SET LOCAL ROLE authenticated;
DO $schedule_switch$
DECLARE
 maker constant text:='eeeeeeee-7500-4000-8000-000000000001'; reviewer constant text:='eeeeeeee-7500-4000-8000-000000000002';
 first_employee constant uuid:='eeeeeeee-7500-4000-8000-000000000003'; second_employee constant uuid:='eeeeeeee-7500-4000-8000-000000000004';
 department constant uuid:='eeeeeeee-7500-4000-8000-000000000005';
 policy uuid; pattern jsonb; base_schedule uuid; alternative_schedule uuid;
 individual_initial uuid; individual_temp uuid; individual_permanent uuid; ordinary_overlap uuid;
 shared_initial uuid; shared_temp uuid; shared_permanent uuid; r jsonb; predecessor uuid;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date) VALUES
 (first_employee,'SYN-SCHED-1','Synthetic individual employee','test-title','test-type','test-active',CURRENT_DATE-20),
 (second_employee,'SYN-SCHED-2','Synthetic shared employee','test-title','test-type','test-active',CURRENT_DATE-20);
 INSERT INTO public.hr_organisational_units(id,unit_code,unit_type,name,effective_from)
 VALUES(department,'SYN-SCHED-DEPT','test-unit','Synthetic department',CURRENT_DATE-20);
 INSERT INTO public.hr_employee_assignments(employee_id,organisational_unit_id,assignment_type,effective_from) VALUES
 (first_employee,department,'test-assignment',CURRENT_DATE-20),(second_employee,department,'test-assignment',CURRENT_DATE-20);
 policy:=(public.attendance_policy_context(CURRENT_DATE-20,NULL)->>'id')::uuid;
 SELECT jsonb_agg(jsonb_build_object('weekday',n,'shifts','[]'::jsonb) ORDER BY n) INTO pattern FROM generate_series(1,7) n;
 INSERT INTO public.attendance_work_schedules(schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
 VALUES('SYN-SCHED-BASE','Base schedule','test-schedule','Etc/UTC',CURRENT_DATE-20,pattern,policy) RETURNING id INTO base_schedule;
 INSERT INTO public.attendance_work_schedules(schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
 VALUES('SYN-SCHED-ALT','Alternative schedule','test-schedule','Etc/UTC',CURRENT_DATE-20,pattern,policy) RETURNING id INTO alternative_schedule;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision) VALUES(base_schedule,'approved'),(alternative_schedule,'approved');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_assignments(employee_id,schedule_id,effective_from)
 VALUES(first_employee,base_schedule,CURRENT_DATE-5) RETURNING id INTO individual_initial;
 INSERT INTO public.attendance_shared_schedule_assignments(assignment_scope,organisational_unit_id,schedule_id,effective_from)
 VALUES('department',department,base_schedule,CURRENT_DATE-5) RETURNING id INTO shared_initial;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision) VALUES(individual_initial,'approved');
 INSERT INTO public.attendance_shared_schedule_assignment_decisions(assignment_id,decision) VALUES(shared_initial,'approved');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_assignments(employee_id,schedule_id,effective_from,effective_to)
 VALUES(first_employee,alternative_schedule,CURRENT_DATE+1,CURRENT_DATE+2) RETURNING id INTO ordinary_overlap;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 BEGIN
  INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision) VALUES(ordinary_overlap,'approved');
  RAISE EXCEPTION 'Expected ordinary overlap rejection' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'The employee already has an approved schedule assignment during this period.' THEN RAISE; END IF;
 END;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_assignments(employee_id,schedule_id,effective_from,effective_to,replacement_kind)
 VALUES(first_employee,alternative_schedule,CURRENT_DATE+1,CURRENT_DATE+2,'temporary') RETURNING id INTO individual_temp;
 INSERT INTO public.attendance_shared_schedule_assignments(assignment_scope,organisational_unit_id,schedule_id,effective_from,effective_to,replacement_kind)
 VALUES('department',department,alternative_schedule,CURRENT_DATE+1,CURRENT_DATE+2,'temporary') RETURNING id INTO shared_temp;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM individual_initial::text THEN RAISE EXCEPTION 'Pending change affected existing assignment: %',r; END IF;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision)
 VALUES(individual_temp,'approved') RETURNING replaces_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM individual_initial THEN RAISE EXCEPTION 'Missing individual predecessor'; END IF;
 INSERT INTO public.attendance_shared_schedule_assignment_decisions(assignment_id,decision)
 VALUES(shared_temp,'approved') RETURNING replaces_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM shared_initial THEN RAISE EXCEPTION 'Missing shared predecessor'; END IF;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE);
 IF r->>'assignment_id' IS DISTINCT FROM individual_initial::text THEN RAISE EXCEPTION 'Individual history changed: %',r; END IF;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM individual_temp::text OR r->>'scope' IS DISTINCT FROM 'individual' THEN RAISE EXCEPTION 'Individual temporary precedence failed: %',r; END IF;
 r:=public.attendance_resolved_schedule(second_employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM shared_temp::text OR r->>'scope' IS DISTINCT FROM 'department' THEN RAISE EXCEPTION 'Shared temporary precedence failed: %',r; END IF;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE+3);
 IF r->>'assignment_id' IS DISTINCT FROM individual_initial::text THEN RAISE EXCEPTION 'Temporary assignment did not restore individual predecessor: %',r; END IF;
 r:=public.attendance_resolved_schedule(second_employee,CURRENT_DATE+3);
 IF r->>'assignment_id' IS DISTINCT FROM shared_initial::text THEN RAISE EXCEPTION 'Temporary assignment did not restore shared predecessor: %',r; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_assignments(employee_id,schedule_id,effective_from,effective_to,replacement_kind)
 VALUES(first_employee,alternative_schedule,CURRENT_DATE+3,CURRENT_DATE+5,'permanent') RETURNING id INTO individual_permanent;
 INSERT INTO public.attendance_shared_schedule_assignments(assignment_scope,organisational_unit_id,schedule_id,effective_from,replacement_kind)
 VALUES('department',department,alternative_schedule,CURRENT_DATE+3,'permanent') RETURNING id INTO shared_permanent;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision)
 VALUES(individual_permanent,'approved') RETURNING replaces_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM individual_initial THEN RAISE EXCEPTION 'Missing permanent individual predecessor'; END IF;
 INSERT INTO public.attendance_shared_schedule_assignment_decisions(assignment_id,decision)
 VALUES(shared_permanent,'approved') RETURNING replaces_assignment_id INTO predecessor;
 IF predecessor IS DISTINCT FROM shared_initial THEN RAISE EXCEPTION 'Missing permanent shared predecessor'; END IF;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE+3);
 IF r->>'assignment_id' IS DISTINCT FROM individual_permanent::text THEN RAISE EXCEPTION 'Permanent individual replacement missing: %',r; END IF;
 r:=public.attendance_resolved_schedule(first_employee,CURRENT_DATE+6);
 IF r->>'assignment_id' IS DISTINCT FROM shared_permanent::text OR r->>'scope' IS DISTINCT FROM 'department' THEN
  RAISE EXCEPTION 'Permanent expired individual replacement revived original assignment: %',r;
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_assignments WHERE id=individual_initial AND effective_to IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.attendance_shared_schedule_assignments WHERE id=shared_initial AND effective_to IS NOT NULL) THEN
  RAISE EXCEPTION 'Original declared assignment evidence was rewritten';
 END IF;
END $schedule_switch$;
RESET ROLE;
ROLLBACK;
