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
  OR (p.module='hr' AND p.action IN('view','create','edit','manage_employment','manage_org_structure','manage_assignments','view_leave_requests','manage_leave_requests','view_leave_balances','manage_leave_balances'))
  OR (p.module='attendance' AND p.action IN('view','manage_modes','manage_schedules','manage_assignments','manage_calendars','manage_calendar_assignments','record',
    'calculate','confirm_evidence','manage_devices','manage_device_mappings','import_device_events','manage_financial_classifications','manage_financial_policies',
    'calculate_financial_impacts','aggregate_financial_impact_periods','export_financial_impacts'))
 )) OR (r.name='workforce-regression-checker' AND (
  (p.module='policy_settings' AND p.action IN('view','approve'))
  OR (p.module='hr' AND p.action IN('view','edit','manage_sensitive','view_sensitive','view_leave_requests','approve_leave_requests','view_leave_balances','approve_leave_balance_adjustments'))
  OR (p.module='attendance' AND p.action IN('view','approve_modes','approve_schedules','approve_assignments','approve_calendars','approve_calendar_assignments','review',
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
 "assignment_types":[{"value":"test-assignment"}],"leave_types":[{"value":"test-leave"}],"leave_measurement_units":[{"value":"test-day"}],"leave_entitlement_rules":[{"value":"test-leave-rule","leave_type":"test-leave","measurement_unit":"test-day","allow_manual_adjustments":true,"allow_leave_deduction":true,"allow_negative_balance":false}]}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('app.test_attendance_options_id', public.policy_settings_create_draft(
 'attendance.options','Attendance','Synthetic Attendance options',NULL,
 '{"schedule_types":[{"value":"test-schedule"}],"shift_types":[{"value":"test-shift"}],
 "attendance_statuses":[{"value":"test-absence","classification":"full_day_absence","session_requirement":"forbidden"}],
 "holiday_types":[{"value":"test-holiday"}],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],
 "allow_overnight_shifts":true,"manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false,"allow_overlapping_holidays":false,"allow_overlapping_calendar_assignments":false}','json','2026-09-01',NULL
)::text,true);
SELECT set_config('app.test_calc_rules_id', public.policy_settings_create_draft(
 'attendance.calculation_rules','Attendance','Synthetic calculation rules',NULL,
 '{"lateness":{"enabled":false,"grace_period_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "early_departure":{"enabled":false,"threshold_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "absence":{"full_day_condition":"no_valid_sessions","partial_session_condition":"one_or_more_required_shifts_missing","missing_punch_action":"needs_review"},
 "leave":{"measurement_unit":"test-day","units_per_day":1,"full_day_match_method":"equal_units_per_calendar_day"},
 "holiday":{"exempt_when_calendar_entry":true}}','json','2026-09-01',NULL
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
INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000103','approved');
INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000104','approved');

SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_schedule_assignments(id,employee_id,schedule_id,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000105','eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000104','2026-09-01');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000105','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);

INSERT INTO public.attendance_holiday_calendars(id,calendar_code,version,name,effective_from,policy_setting_id)
VALUES ('eeeeeeee-7300-4000-8000-000000000190','SYN-HOLIDAY',1,'Synthetic calendar','2026-09-01',current_setting('app.test_attendance_options_id')::uuid);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_holiday_calendar_decisions(calendar_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000190','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_holiday_entries(id,calendar_id,holiday_type,name,date_start,date_end)
VALUES('eeeeeeee-7300-4000-8000-000000000191','eeeeeeee-7300-4000-8000-000000000190','test-holiday','Synthetic holiday','2026-09-01','2026-09-01');
INSERT INTO public.attendance_calendar_assignments(id,employee_id,calendar_id,effective_from)
VALUES('eeeeeeee-7300-4000-8000-000000000192','eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000190','2026-09-01');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_holiday_entry_decisions(holiday_entry_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000191','approved');
INSERT INTO public.attendance_calendar_assignment_decisions(assignment_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000192','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);

INSERT INTO public.hr_leave_balance_adjustments(id,employee_id,leave_type,measurement_unit,adjustment_type,units,effective_date,reason)
VALUES('eeeeeeee-7300-4000-8000-000000000194','eeeeeeee-7300-4000-8000-000000000100','test-leave','test-day','manual_credit',2,'2026-09-01','Synthetic leave credit');
INSERT INTO public.hr_leave_requests(id,employee_id,leave_type,start_date,end_date,requested_units,measurement_unit)
VALUES('eeeeeeee-7300-4000-8000-000000000195','eeeeeeee-7300-4000-8000-000000000100','test-leave','2026-09-01','2026-09-01',1,'test-day'),
('eeeeeeee-7300-4000-8000-000000000196','eeeeeeee-7300-4000-8000-000000000100','test-leave','2026-09-03','2026-09-03',1,'test-day');
INSERT INTO public.attendance_daily_records(id,employee_id,attendance_date,schedule_assignment_id,attendance_status,sessions,policy_setting_id)
VALUES('eeeeeeee-7300-4000-8000-000000000193','eeeeeeee-7300-4000-8000-000000000100','2026-09-01','eeeeeeee-7300-4000-8000-000000000105','test-absence','[]',current_setting('app.test_attendance_options_id')::uuid),
('eeeeeeee-7300-4000-8000-000000000197','eeeeeeee-7300-4000-8000-000000000100','2026-09-02','eeeeeeee-7300-4000-8000-000000000105','test-absence','[]',current_setting('app.test_attendance_options_id')::uuid),
('eeeeeeee-7300-4000-8000-000000000198','eeeeeeee-7300-4000-8000-000000000100','2026-09-03','eeeeeeee-7300-4000-8000-000000000105','test-absence','[]',current_setting('app.test_attendance_options_id')::uuid);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.hr_leave_balance_adjustment_decisions(adjustment_id,decision) VALUES ('eeeeeeee-7300-4000-8000-000000000194','approved');
INSERT INTO public.hr_leave_decisions(leave_request_id,decision)
VALUES('eeeeeeee-7300-4000-8000-000000000195','approved'),('eeeeeeee-7300-4000-8000-000000000196','approved');
INSERT INTO public.attendance_daily_record_decisions(record_id,decision)
VALUES('eeeeeeee-7300-4000-8000-000000000193','approved'),('eeeeeeee-7300-4000-8000-000000000197','approved'),('eeeeeeee-7300-4000-8000-000000000198','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $holiday_probe$
DECLARE result jsonb; d date; expected text;
BEGIN
 -- A holiday takes precedence over approved leave; a calendar without a
 -- holiday on the selected date falls back to the ordinary attendance/leave rules.
 FOR d,expected IN SELECT * FROM (VALUES ('2026-09-01'::date,'holiday_exempt'),('2026-09-02'::date,'full_day_absence'),('2026-09-03'::date,'approved_leave_exempt')) x(day,classification)
 LOOP
  result:=public.attendance_calculate_day('eeeeeeee-7300-4000-8000-000000000100',d,'manual','[]','{}',true);
  IF result->>'classification' IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Expected % on %, got %',expected,d,result; END IF;
 END LOOP;
END $holiday_probe$;

-- The finance selector is a separate approved workflow, not the first page
-- of all calculations plus the first page of decisions.
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_calculation_decisions(calculation_run_id,decision)
SELECT r.id,'approved' FROM public.attendance_calculation_runs r WHERE r.employee_id='eeeeeeee-7300-4000-8000-000000000100'
 AND r.attendance_date IN ('2026-09-01','2026-09-02');
DO $denied$
BEGIN
 BEGIN
  PERFORM public.attendance_approved_calculation_picker('',0,40,NULL,NULL);
  RAISE EXCEPTION 'Reviewer without financial action permission accessed the approved-calculation picker.';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $denied$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_work_schedules(schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
SELECT 'PICKER-'||lpad(d::text,3,'0'),'Synthetic approved schedule option '||d,w.schedule_type,w.time_zone,w.effective_from,w.weekly_pattern,w.policy_setting_id
FROM public.attendance_work_schedules w CROSS JOIN generate_series(1,45) d WHERE w.id='eeeeeeee-7300-4000-8000-000000000104';
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision)
SELECT id,'approved' FROM public.attendance_work_schedules WHERE schedule_code LIKE 'PICKER-%' AND schedule_code<>'PICKER-045';
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $pickers$
DECLARE result jsonb; old_run uuid; pending_run uuid; selected_schedule uuid; pending_schedule uuid;
BEGIN
 SELECT id INTO old_run FROM public.attendance_calculation_runs WHERE attendance_date='2026-09-01' AND employee_id='eeeeeeee-7300-4000-8000-000000000100';
 SELECT id INTO pending_run FROM public.attendance_calculation_runs WHERE attendance_date='2026-09-03' AND employee_id='eeeeeeee-7300-4000-8000-000000000100';
 result:=public.attendance_approved_calculation_picker('SYN-WORKER',0,1,NULL,old_run);
 IF result->'has_more' IS DISTINCT FROM 'true'::jsonb OR jsonb_array_length(result->'rows')<>1
 OR result->'rows'->0->>'attendance_date' IS DISTINCT FROM '2026-09-02' OR result->'selected'->>'id' IS DISTINCT FROM old_run::text THEN
  RAISE EXCEPTION 'Approved calculation page or out-of-page selector failed: %',result;
 END IF;
 result:=public.attendance_approved_calculation_picker('SYN-WORKER',1,1,NULL,pending_run);
 IF result->'has_more' IS DISTINCT FROM 'false'::jsonb OR result->'rows'->0->>'id' IS DISTINCT FROM old_run::text OR result->'selected' IS DISTINCT FROM 'null'::jsonb THEN
  RAISE EXCEPTION 'Unapproved calculation should not appear in picker: %',result;
 END IF;
 SELECT id INTO selected_schedule FROM public.attendance_work_schedules WHERE schedule_code='PICKER-044';
 SELECT id INTO pending_schedule FROM public.attendance_work_schedules WHERE schedule_code='PICKER-045';
 result:=public.attendance_approved_schedule_picker('PICKER-',0,40,'2026-09-02',NULL,selected_schedule);
 IF result->'has_more' IS DISTINCT FROM 'true'::jsonb OR jsonb_array_length(result->'rows')<>40 OR result->'selected'->>'id' IS DISTINCT FROM selected_schedule::text THEN
  RAISE EXCEPTION 'Approved schedule paging or out-of-page selection failed: %',result;
 END IF;
 result:=public.attendance_approved_schedule_picker('PICKER-',40,40,'2026-09-02',NULL,pending_schedule);
 IF result->'has_more' IS DISTINCT FROM 'false'::jsonb OR jsonb_array_length(result->'rows')<>4 OR result->'selected' IS DISTINCT FROM 'null'::jsonb THEN
  RAISE EXCEPTION 'Pending schedule must not appear in approved selection: %',result;
 END IF;
END $pickers$;
ROLLBACK;
