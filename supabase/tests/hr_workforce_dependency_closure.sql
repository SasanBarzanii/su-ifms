\set ON_ERROR_STOP on
BEGIN;
-- Disposable synthetic fixture, never applied by the development migration.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('eeeeeeee-7300-4000-8000-000000000001','authenticated','authenticated','workforce-maker@example.invalid','','{}','{}',now(),now()),
('eeeeeeee-7300-4000-8000-000000000002','authenticated','authenticated','workforce-checker@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
('workforce-regression-maker','synthetic HR and Attendance maker',false),
('workforce-regression-checker','synthetic independent checker',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='workforce-regression-maker' AND (
  (p.module='policy_settings' AND p.action IN('view','manage'))
  OR (p.module='hr' AND p.action IN('view','create','edit','manage_employment','manage_org_structure','manage_assignments'))
  OR (p.module='attendance' AND p.action IN('view','manage_modes','manage_schedules','manage_assignments','record'))
 )) OR (r.name='workforce-regression-checker' AND (
  (p.module='policy_settings' AND p.action IN('view','approve'))
  OR (p.module='hr' AND p.action IN('view','edit','manage_sensitive','view_sensitive'))
  OR (p.module='attendance' AND p.action IN('view','approve_modes','approve_schedules','approve_assignments','review'))
 ));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'eeeeeeee-7300-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='workforce-regression-maker'
 UNION ALL
 SELECT 'eeeeeeee-7300-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='workforce-regression-checker';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
SELECT set_config('app.test_hr_options_id', public.policy_settings_create_draft(
 'hr.options','Human Resources','Synthetic HR options',NULL,
 '{"employment_types":[{"value":"test-type"}],"employment_statuses":[{"value":"test-active"}],"job_titles":[{"value":"test-title"}],
 "contract_types":[{"value":"test-contract"}],"contract_statuses":[{"value":"test-active"}],"organisational_unit_types":[{"value":"test-unit"}],
 "assignment_types":[{"value":"test-assignment"}]}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('app.test_attendance_options_id', public.policy_settings_create_draft(
 'attendance.options','Attendance','Synthetic Attendance options',NULL,
 '{"schedule_types":[{"value":"test-schedule"}],"shift_types":[{"value":"test-shift"}],
 "attendance_statuses":[{"value":"test-absence","classification":"full_day_absence","session_requirement":"forbidden"}],
 "holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],
 "manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
SELECT public.policy_settings_approve(current_setting('app.test_hr_options_id')::uuid,'SYNTHETIC-HR-APPROVAL');
SELECT public.policy_settings_approve(current_setting('app.test_attendance_options_id')::uuid,'SYNTHETIC-ATTENDANCE-APPROVAL');

SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date)
 VALUES ('eeeeeeee-7300-4000-8000-000000000100','SYN-WORKER','Synthetic Worker','test-title','test-type','test-active','2026-09-01');
INSERT INTO public.hr_employment_contracts(id,employee_id,contract_type,contract_reference,start_date,contract_status)
 VALUES ('eeeeeeee-7300-4000-8000-000000000101','eeeeeeee-7300-4000-8000-000000000100','test-contract','SYN-CONTRACT','2026-09-01','test-active');
INSERT INTO public.hr_organisational_units(id,unit_code,unit_type,name,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000102','SYN-UNIT','test-unit','Synthetic Unit','2026-09-01');
INSERT INTO public.hr_employee_assignments(employee_id,organisational_unit_id,assignment_type,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000102','test-assignment','2026-09-01');
DO $workforce_constraints$
BEGIN
 BEGIN
  UPDATE public.hr_employees SET job_title='unconfigured-title' WHERE id='eeeeeeee-7300-4000-8000-000000000100';
  RAISE EXCEPTION 'Unconfigured title was accepted.' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'Job title must match approved HR policy%' THEN RAISE; END IF;
 END;
 BEGIN
  UPDATE public.hr_employees SET separation_date='2026-09-02' WHERE id='eeeeeeee-7300-4000-8000-000000000100';
  RAISE EXCEPTION 'Separation was accepted without independent approval.' USING ERRCODE='22023';
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM NOT LIKE 'Employee separation dates may only%' THEN RAISE; END IF;
 END;
 BEGIN
  UPDATE public.hr_employees SET notes='Restricted test note' WHERE id='eeeeeeee-7300-4000-8000-000000000100';
  RAISE EXCEPTION 'Sensitive metadata write was accepted without permission.' USING ERRCODE='22023';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 BEGIN
  PERFORM public.hr_employee_restricted_metadata(ARRAY['eeeeeeee-7300-4000-8000-000000000100'::uuid]);
  RAISE EXCEPTION 'Sensitive metadata read was accepted without permission.' USING ERRCODE='22023';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 IF has_column_privilege('authenticated','public.hr_employees','notes','SELECT')
  OR has_column_privilege('authenticated','public.hr_employment_contracts','supporting_document_reference','SELECT') THEN
  RAISE EXCEPTION 'Restricted HR fields must not be exposed in direct register reads.';
 END IF;
 IF NOT public.attendance_employee_options() @> '[{"employee_number":"SYN-WORKER","full_name":"Synthetic Worker"}]'::jsonb THEN
  RAISE EXCEPTION 'The registered employee is unavailable for Attendance assignment.';
 END IF;
END $workforce_constraints$;

INSERT INTO public.attendance_operating_mode_assignments(id,assignment_scope,operating_mode,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000103','university','manual','2026-09-01');
INSERT INTO public.attendance_work_schedules(id,schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
 SELECT 'eeeeeeee-7300-4000-8000-000000000104','SYN-SCHEDULE','Synthetic schedule','test-schedule','Etc/UTC','2026-09-01',
 jsonb_agg(jsonb_build_object('weekday',d,'shifts',CASE WHEN d<=5 THEN
   '[{"start_time":"08:00","end_time":"16:00","end_day_offset":0,"shift_type":"test-shift","break_minutes":null}]'::jsonb
   ELSE '[]'::jsonb END) ORDER BY d),current_setting('app.test_attendance_options_id')::uuid FROM generate_series(1,7) d;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
UPDATE public.hr_employees SET source_reference='SYNTHETIC-PROTECTED',notes='Synthetic protected note'
 WHERE id='eeeeeeee-7300-4000-8000-000000000100';
INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000103','approved');
INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000104','approved');
DO $sensitive$
BEGIN
 IF NOT EXISTS(
  SELECT 1 FROM public.hr_employee_restricted_metadata(ARRAY['eeeeeeee-7300-4000-8000-000000000100'::uuid])
  WHERE source_reference='SYNTHETIC-PROTECTED' AND notes='Synthetic protected note'
 ) THEN RAISE EXCEPTION 'Authorized HR metadata did not round trip.'; END IF;
END $sensitive$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
UPDATE public.hr_employees SET full_name='Synthetic Worker Updated'
 WHERE id='eeeeeeee-7300-4000-8000-000000000100';
INSERT INTO public.attendance_schedule_assignments(id,employee_id,schedule_id,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000105','eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000104','2026-09-01');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000105','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_daily_records(id,employee_id,attendance_date,schedule_assignment_id,attendance_status,sessions,policy_setting_id)
 VALUES ('eeeeeeee-7300-4000-8000-000000000106','eeeeeeee-7300-4000-8000-000000000100','2026-09-01','eeeeeeee-7300-4000-8000-000000000105',
  'test-absence','[]',current_setting('app.test_attendance_options_id')::uuid);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_daily_record_decisions(record_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000106','approved');
DO $attendance_round_trip$
DECLARE employee uuid:='eeeeeeee-7300-4000-8000-000000000100';
BEGIN
 IF public.attendance_effective_operating_mode(employee,'2026-09-01')->>'operating_mode' IS DISTINCT FROM 'manual'
  OR public.attendance_resolved_schedule(employee,'2026-09-01')->>'scope' IS DISTINCT FROM 'individual'
  OR NOT EXISTS(SELECT 1 FROM public.attendance_effective_daily_records WHERE employee_id=employee
   AND attendance_date='2026-09-01' AND attendance_status='test-absence') THEN
  RAISE EXCEPTION 'Approved manual Attendance must work for an individually scheduled employee without a device.';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.hr_employee_restricted_metadata(ARRAY[employee]) WHERE notes='Synthetic protected note') THEN
  RAISE EXCEPTION 'Ordinary employee edits must preserve restricted fields.';
 END IF;
END $attendance_round_trip$;
ROLLBACK;
