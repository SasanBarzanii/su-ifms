\set ON_ERROR_STOP on
BEGIN;
-- Isolated synthetic schedule history with explicit ordinary-overlap prohibition.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('eeeeeeee-7600-4000-8000-000000000001','authenticated','authenticated','synthetic-membership-maker@example.invalid','','{}','{}',now(),now()),
 ('eeeeeeee-7600-4000-8000-000000000002','authenticated','authenticated','synthetic-membership-reviewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
 ('synthetic-membership-maker','Disposable membership end maker',false),('synthetic-membership-reviewer','Disposable membership end reviewer',false);
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='synthetic-membership-maker' AND ((p.module='hr' AND p.action IN('view','create','manage_org_structure','manage_assignments'))
  OR (p.module='attendance' AND p.action IN('view','manage_schedules','manage_assignments','approve_assignments','manage_modes'))))
 OR (r.name='synthetic-membership-reviewer' AND ((p.module='hr' AND p.action='view')
  OR (p.module='attendance' AND p.action IN('view','approve_assignments','approve_schedules','approve_modes'))));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'eeeeeeee-7600-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='synthetic-membership-maker'
 UNION ALL SELECT 'eeeeeeee-7600-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='synthetic-membership-reviewer';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference) VALUES
 ('hr.options','Human Resources','Synthetic schedule HR fixture',
 '{"employment_types":[{"value":"test-type"}],"employment_statuses":[{"value":"test-active"}],"job_titles":[{"value":"test-title"}],"contract_types":[{"value":"test-contract"}],"contract_statuses":[{"value":"test-active"}],"organisational_unit_types":[{"value":"test-unit"}],"assignment_types":[{"value":"test-assignment"}]}',
 'json',CURRENT_DATE-30,1,'active','eeeeeeee-7600-4000-8000-000000000001','eeeeeeee-7600-4000-8000-000000000002',now(),'SYN-SCHEDULE-HR'),
 ('attendance.options','Attendance','Synthetic schedule fixture',
 '{"schedule_types":[{"value":"test-schedule"}],"shift_types":[{"value":"test-shift"}],"attendance_statuses":[],"holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],"allow_overnight_shifts":false,"allow_split_shifts":false,"manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false}',
 'json',CURRENT_DATE-30,1,'active','eeeeeeee-7600-4000-8000-000000000001','eeeeeeee-7600-4000-8000-000000000002',now(),'SYN-SCHEDULE-ATTENDANCE');
SET LOCAL ROLE authenticated;
DO $membership_end$
DECLARE
 maker constant text:='eeeeeeee-7600-4000-8000-000000000001'; reviewer constant text:='eeeeeeee-7600-4000-8000-000000000002';
 employee constant uuid:='eeeeeeee-7600-4000-8000-000000000003';
 policy uuid; pattern jsonb; schedule_id uuid; group_id uuid; group_assignment uuid;
 membership uuid; rejected_end uuid; accepted_end uuid; new_member uuid; group_mode uuid; fallback_mode uuid; r jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date)
 VALUES(employee,'SYN-MEMBERSHIP-EMP','Synthetic group employee','test-title','test-type','test-active',CURRENT_DATE-20);
 policy:=(public.attendance_policy_context(CURRENT_DATE-20,NULL)->>'id')::uuid;
 SELECT jsonb_agg(jsonb_build_object('weekday',n,'shifts','[]'::jsonb) ORDER BY n) INTO pattern FROM generate_series(1,7) n;
 INSERT INTO public.attendance_work_schedules(schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
 VALUES('SYN-MEMBER-SCHED','Group schedule','test-schedule','Etc/UTC',CURRENT_DATE-20,pattern,policy) RETURNING id INTO schedule_id;
 INSERT INTO public.attendance_schedule_groups(group_code,name) VALUES('SYN-END-GRP','Synthetic group') RETURNING id INTO group_id;
 INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from)
 VALUES(group_id,employee,CURRENT_DATE-10) RETURNING id INTO membership;
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,operating_mode,effective_from)
 VALUES('university','manual',CURRENT_DATE-10) RETURNING id INTO fallback_mode;
 INSERT INTO public.attendance_operating_mode_assignments(assignment_scope,group_id,operating_mode,effective_from)
 VALUES('group',group_id,'biometric',CURRENT_DATE-10) RETURNING id INTO group_mode;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision) VALUES(schedule_id,'approved');
 INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision) VALUES(membership,'approved');
 INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES(fallback_mode,'approved'),(group_mode,'approved');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_shared_schedule_assignments(assignment_scope,group_id,schedule_id,effective_from)
 VALUES('group',group_id,schedule_id,CURRENT_DATE-10) RETURNING id INTO group_assignment;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_shared_schedule_assignment_decisions(assignment_id,decision) VALUES(group_assignment,'approved');
 r:=public.attendance_resolved_schedule(employee,CURRENT_DATE);
 IF r->>'assignment_id' IS DISTINCT FROM group_assignment::text THEN RAISE EXCEPTION 'Group schedule not resolved: %',r; END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE);
 IF r->>'assignment_id' IS DISTINCT FROM group_mode::text THEN RAISE EXCEPTION 'Group mode not resolved: %',r; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from,ends_membership_id)
 VALUES(group_id,employee,CURRENT_DATE+1,membership) RETURNING id INTO rejected_end;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision) VALUES(rejected_end,'rejected');
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from,ends_membership_id)
 VALUES(group_id,employee,CURRENT_DATE+1,membership) RETURNING id INTO accepted_end;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_group_membership_end_states(ARRAY[membership]) s
  WHERE s.end_request_id=accepted_end AND s.end_status='pending' AND s.end_date=CURRENT_DATE+1) THEN
  RAISE EXCEPTION 'Original membership did not report its pending end';
 END IF;
 r:=public.attendance_resolved_schedule(employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM group_assignment::text THEN RAISE EXCEPTION 'Pending or rejected end changed membership: %',r; END IF;
 BEGIN
  INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision) VALUES(accepted_end,'approved');
  RAISE EXCEPTION 'Expected independent membership end approval' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'The membership creator cannot approve or reject their own request.' THEN RAISE; END IF;
 END;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision) VALUES(accepted_end,'approved');
 IF NOT EXISTS(SELECT 1 FROM public.attendance_group_membership_end_states(ARRAY[membership]) s
  WHERE s.end_request_id=accepted_end AND s.end_status='approved' AND s.end_date=CURRENT_DATE+1) THEN
  RAISE EXCEPTION 'Original membership did not report its approved end';
 END IF;
 r:=public.attendance_resolved_schedule(employee,CURRENT_DATE);
 IF r->>'assignment_id' IS DISTINCT FROM group_assignment::text THEN RAISE EXCEPTION 'Historical membership changed: %',r; END IF;
 r:=public.attendance_resolved_schedule(employee,CURRENT_DATE+1);
 IF r->>'status' IS DISTINCT FROM 'not_assigned' THEN RAISE EXCEPTION 'Ended group membership still applied to schedule: %',r; END IF;
 r:=public.attendance_effective_operating_mode(employee,CURRENT_DATE+1);
 IF r->>'assignment_id' IS DISTINCT FROM fallback_mode::text THEN RAISE EXCEPTION 'Ended membership still applies group mode: %',r; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 r:=public.attendance_schedule_assignment_preview('group',group_id,CURRENT_DATE+1);
 IF (r->>'count')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'Ended membership still appears in group preview: %',r; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_members WHERE id=membership AND effective_to IS NOT NULL) THEN
  RAISE EXCEPTION 'Original group membership evidence changed';
 END IF;
 INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from)
 VALUES(group_id,employee,CURRENT_DATE+2) RETURNING id INTO new_member;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision) VALUES(new_member,'approved');
 r:=public.attendance_resolved_schedule(employee,CURRENT_DATE+2);
 IF r->>'assignment_id' IS DISTINCT FROM group_assignment::text THEN RAISE EXCEPTION 'Rejoining group after independently approved end failed: %',r; END IF;
END $membership_end$;
RESET ROLE;
ROLLBACK;
