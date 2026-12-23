\set ON_ERROR_STOP on
BEGIN;
-- Disposable synthetic fixture, never applied by the development migration.
INSERT INTO public.currencies(currency_code,currency_name) VALUES ('XTS','Synthetic test currency');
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
  OR (p.module='attendance' AND p.action IN('view','manage_modes','manage_schedules','manage_assignments','record',
    'calculate','confirm_evidence','manage_devices','manage_device_mappings','import_device_events','manage_financial_classifications','manage_financial_policies',
    'calculate_financial_impacts','aggregate_financial_impact_periods','export_financial_impacts'))
 )) OR (r.name='workforce-regression-checker' AND (
  (p.module='policy_settings' AND p.action IN('view','approve'))
  OR (p.module='hr' AND p.action IN('view','edit','manage_sensitive','view_sensitive'))
  OR (p.module='attendance' AND p.action IN('view','approve_modes','approve_schedules','approve_assignments','review',
    'approve_calculations','approve_devices','approve_device_mappings','review_device_events','approve_financial_classifications','approve_financial_policies','approve_financial_impacts',
    'approve_financial_impact_periods','acknowledge_financial_handoff'))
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
 "attendance_statuses":[{"value":"test-absence","classification":"full_day_absence","session_requirement":"forbidden"},{"value":"test-present","classification":"present","session_requirement":"required"}],
 "holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],
 "allow_overnight_shifts":true,"manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('app.test_calc_rules_id', public.policy_settings_create_draft(
 'attendance.calculation_rules','Attendance','Synthetic calculation rules',NULL,
 '{"lateness":{"enabled":false,"grace_period_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "early_departure":{"enabled":false,"threshold_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "absence":{"full_day_condition":"no_valid_sessions","partial_session_condition":"one_or_more_required_shifts_missing","missing_punch_action":"needs_review"},
 "leave":{"measurement_unit":null,"units_per_day":null,"full_day_match_method":null},
 "holiday":{"exempt_when_calendar_entry":false}}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
SELECT public.policy_settings_approve(current_setting('app.test_hr_options_id')::uuid,'SYNTHETIC-HR-APPROVAL');
SELECT public.policy_settings_approve(current_setting('app.test_attendance_options_id')::uuid,'SYNTHETIC-ATTENDANCE-APPROVAL');
SELECT public.policy_settings_approve(current_setting('app.test_calc_rules_id')::uuid,'SYNTHETIC-CALCULATION-APPROVAL');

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
 jsonb_agg(jsonb_build_object('weekday',d,'shifts',CASE WHEN d=5 THEN
   '[{"start_time":"20:00","end_time":"04:00","end_day_offset":1,"shift_type":"test-shift","break_minutes":null}]'::jsonb
   WHEN d<=4 THEN
   '[{"start_time":"08:00","end_time":"16:00","end_day_offset":0,"shift_type":"test-shift","break_minutes":null}]'::jsonb
   ELSE '[]'::jsonb END) ORDER BY d),current_setting('app.test_attendance_options_id')::uuid FROM generate_series(1,7) d;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
UPDATE public.hr_employees SET source_reference='SYNTHETIC-PROTECTED',notes='Synthetic protected note',updated_by=auth.uid()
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
UPDATE public.hr_employees SET full_name='Synthetic Worker Updated',updated_by=auth.uid()
 WHERE id='eeeeeeee-7300-4000-8000-000000000100';

INSERT INTO public.attendance_schedule_groups(id,group_code,name)
VALUES ('eeeeeeee-7300-4000-8000-000000000180','SYN-GROUP','Synthetic group');
INSERT INTO public.attendance_schedule_group_members(id,group_id,employee_id,effective_from,effective_to)
VALUES ('eeeeeeee-7300-4000-8000-000000000181','eeeeeeee-7300-4000-8000-000000000180','eeeeeeee-7300-4000-8000-000000000100','2026-09-02','2026-09-05');
INSERT INTO public.attendance_shared_schedule_assignments(id,assignment_scope,organisational_unit_id,schedule_id,effective_from)
VALUES ('eeeeeeee-7300-4000-8000-000000000182','department','eeeeeeee-7300-4000-8000-000000000102','eeeeeeee-7300-4000-8000-000000000104','2026-09-01');
INSERT INTO public.attendance_shared_schedule_assignments(id,assignment_scope,group_id,schedule_id,effective_from,effective_to)
VALUES ('eeeeeeee-7300-4000-8000-000000000183','group','eeeeeeee-7300-4000-8000-000000000180','eeeeeeee-7300-4000-8000-000000000104','2026-09-02','2026-09-05');
INSERT INTO public.attendance_schedule_assignments(id,employee_id,schedule_id,effective_from,effective_to)
VALUES('eeeeeeee-7300-4000-8000-000000000184','eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000104','2026-09-03','2026-09-04');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_shared_schedule_assignment_decisions(assignment_id,decision)
VALUES ('eeeeeeee-7300-4000-8000-000000000182','approved'),('eeeeeeee-7300-4000-8000-000000000183','approved');
DO $pending$
BEGIN
 IF public.attendance_resolved_schedule('eeeeeeee-7300-4000-8000-000000000100','2026-09-02')->>'scope' IS DISTINCT FROM 'department'
 THEN RAISE EXCEPTION 'Pending group membership displaced department'; END IF;
END $pending$;
INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision)
VALUES ('eeeeeeee-7300-4000-8000-000000000181','approved');
INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision)
VALUES ('eeeeeeee-7300-4000-8000-000000000184','approved');
DO $precedence$
DECLARE d date; expected text; result jsonb;
BEGIN
 FOR d,expected IN SELECT * FROM (VALUES ('2026-09-01'::date,'department'),('2026-09-02','group'),('2026-09-03','individual'),('2026-09-04','individual'),('2026-09-05','group'),('2026-09-06','department')) x(day,scope)
 LOOP
 result:=public.attendance_resolved_schedule('eeeeeeee-7300-4000-8000-000000000100',d);
 IF result->>'scope' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Schedule % expected % got %',d,expected,result; END IF;
 END LOOP;
END $precedence$;

SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_daily_records(id,employee_id,attendance_date,schedule_assignment_id,attendance_status,sessions,policy_setting_id)
VALUES('eeeeeeee-7300-4000-8000-000000000185','eeeeeeee-7300-4000-8000-000000000100','2026-09-02',NULL,'test-present','[{"check_in_at":"2026-09-02T08:00:00Z","check_out_at":"2026-09-02T16:00:00Z"}]',current_setting('app.test_attendance_options_id')::uuid);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_daily_record_decisions(record_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000185','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $manual_shared$
DECLARE r jsonb;
BEGIN
 r:=public.attendance_calculate_day('eeeeeeee-7300-4000-8000-000000000100','2026-09-02','manual','[{"check_in_at":"2026-09-02T08:00:00Z","check_out_at":"2026-09-02T16:00:00Z"}]','{}',true);
 IF NOT EXISTS(SELECT 1 FROM public.attendance_daily_records WHERE id='eeeeeeee-7300-4000-8000-000000000185'
  AND schedule_assignment_id IS NULL AND resolved_schedule_scope='group'
  AND resolved_schedule_id='eeeeeeee-7300-4000-8000-000000000104'
  AND resolved_assignment_id='eeeeeeee-7300-4000-8000-000000000183') THEN
  RAISE EXCEPTION 'Manual group schedule provenance was not preserved'; END IF;
 IF r->>'classification' IS DISTINCT FROM 'on_time' THEN RAISE EXCEPTION 'Expected on_time shared-schedule attendance: %', r; END IF;
END $manual_shared$;
ROLLBACK;
