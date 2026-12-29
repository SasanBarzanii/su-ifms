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
 "attendance_statuses":[{"value":"test-absence","classification":"full_day_absence","session_requirement":"forbidden"}],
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
DO $$ DECLARE picker jsonb; BEGIN
 picker:=public.attendance_calendar_group_picker('department','SYN-UNIT',0,40,'2026-09-01',NULL,'eeeeeeee-7300-4000-8000-000000000102');
 IF picker->'selected'->>'id' IS DISTINCT FROM 'eeeeeeee-7300-4000-8000-000000000102' OR jsonb_array_length(picker->'rows')<>1 THEN RAISE EXCEPTION 'Active department missing from picker: %',picker; END IF;
 picker:=public.attendance_calendar_group_picker('department','SYN-UNIT',0,40,'2026-08-31',NULL,'eeeeeeee-7300-4000-8000-000000000102');
 IF picker->'selected'<>'null'::jsonb OR jsonb_array_length(picker->'rows')<>0 THEN RAISE EXCEPTION 'Future department incorrectly selectable: %',picker; END IF;
END $$;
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
 IF public.attendance_daily_register_page(0,1,employee,'2026-09-01')->'records'->0->'decision'->>'decision'
 IS DISTINCT FROM 'approved' THEN RAISE EXCEPTION 'Paged Attendance register lost the matching approval.'; END IF;
END $attendance_round_trip$;

-- Continue from the approved manual evidence through an independently approved period
-- and the existing Payroll export contract, without creating an actual Payroll run.
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
SELECT set_config('app.test_attendance_run',public.attendance_calculate_day(
 'eeeeeeee-7300-4000-8000-000000000100','2026-09-01','manual','[]','{}',true
)::text,true);
INSERT INTO public.attendance_financial_classification_values(id,classification_type,classification_code,label)
 VALUES ('eeeeeeee-7300-4000-8000-000000000107','synthetic','synthetic','Synthetic financial category');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_calculation_decisions(calculation_run_id,decision)
 VALUES ((current_setting('app.test_attendance_run')::jsonb->>'id')::uuid,'approved');
INSERT INTO public.attendance_financial_classification_value_decisions(classification_value_id,decision)
 VALUES ('eeeeeeee-7300-4000-8000-000000000107','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $$ DECLARE picker jsonb; BEGIN
 picker:=public.attendance_financial_device_picker('classification','Synthetic financial',0,40,'eeeeeeee-7300-4000-8000-000000000107');
 IF picker->'selected'->>'id' IS DISTINCT FROM 'eeeeeeee-7300-4000-8000-000000000107' OR jsonb_array_length(picker->'rows')<>1 THEN RAISE EXCEPTION 'Approved financial classification missing from picker: %',picker; END IF;
END $$;
INSERT INTO public.attendance_employee_financial_classifications(id,employee_id,classification_value_id,effective_from)
 VALUES ('eeeeeeee-7300-4000-8000-000000000108','eeeeeeee-7300-4000-8000-000000000100','eeeeeeee-7300-4000-8000-000000000107','2026-09-01');
INSERT INTO public.attendance_financial_policy_versions(id,policy_code,classification_value_id,name,effective_from,rules)
 SELECT 'eeeeeeee-7300-4000-8000-000000000109','SYN-FIN-POLICY','eeeeeeee-7300-4000-8000-000000000107',
 'Synthetic financial policy','2026-09-01',jsonb_build_object(
  'full_day_absence',blank||'{"method":"fixed_amount","fixed_amount":2.345,"currency_code":"XTS","rate_unit":"day","rounding_scale":2,"rounding_method":"half_up"}',
  'partial_absence',blank,'lateness',blank,'early_departure',blank,'other_events','[]'::jsonb
 ) FROM (SELECT '{"method":null,"fixed_amount":null,"currency_code":null,"percentage":null,"base_reference":null,
 "rate":null,"rate_unit":null,"formula":null,"rounding_scale":null,"rounding_method":null}'::jsonb AS blank) b;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_employee_financial_classification_decisions(assignment_id,decision)
 VALUES ('eeeeeeee-7300-4000-8000-000000000108','approved');
INSERT INTO public.attendance_financial_policy_decisions(policy_version_id,decision)
 VALUES ('eeeeeeee-7300-4000-8000-000000000109','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
SELECT set_config('app.test_attendance_impact',
 public.attendance_calculate_financial_impacts((current_setting('app.test_attendance_run')::jsonb->>'id')::uuid)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_financial_impact_decisions(impact_id,decision)
 VALUES ((current_setting('app.test_attendance_impact')::jsonb->0->>'id')::uuid,'approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
SELECT set_config('app.test_attendance_period',public.attendance_aggregate_financial_impact_period(
 'eeeeeeee-7300-4000-8000-000000000100','2026-09-01','2026-09-01'
)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_financial_impact_period_decisions(period_id,decision)
 VALUES ((current_setting('app.test_attendance_period')::jsonb->>'id')::uuid,'approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.attendance_handoff_eligible_page(0,51) q WHERE q->>'id'=current_setting('app.test_attendance_period')::jsonb->>'id') THEN
  RAISE EXCEPTION 'Approved eligible period must appear in authoritative handoff page.';
 END IF;
END $$;
SELECT set_config('app.test_attendance_handoff',public.attendance_prepare_payroll_handoff(
 ARRAY[(current_setting('app.test_attendance_period')::jsonb->>'id')::uuid],'eeeeeeee-7300-4000-8000-000000000110'
)::text,true);
DO $handoff_round_trip$
DECLARE
 period uuid:=(current_setting('app.test_attendance_period')::jsonb->>'id')::uuid;
 batch uuid:=(current_setting('app.test_attendance_handoff')::jsonb->>'batch_id')::uuid;
BEGIN
 IF EXISTS(SELECT 1 FROM public.attendance_handoff_eligible_page(0,51) q WHERE q->>'id'=period::text) THEN
  RAISE EXCEPTION 'Exported period must disappear from authoritative handoff page.';
 END IF;
 IF (current_setting('app.test_attendance_impact')::jsonb->0->>'amount')::numeric IS DISTINCT FROM 2.35::numeric THEN
  RAISE EXCEPTION 'Calculation response must return the persisted rounded amount.';
 END IF;
 IF public.attendance_prepare_payroll_handoff(ARRAY[period],'eeeeeeee-7300-4000-8000-000000000110')->>'reused' IS DISTINCT FROM 'true' THEN
  RAISE EXCEPTION 'The same export request must reuse its canonical handoff batch.';
 END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.attendance_payroll_handoff_items i
  JOIN public.attendance_payroll_handoff_periods p ON p.batch_id=i.batch_id AND p.period_id=i.period_id
  WHERE i.batch_id=batch AND i.employee_id='eeeeeeee-7300-4000-8000-000000000100' AND i.source_mode='manual'
   AND i.source_record_id='eeeeeeee-7300-4000-8000-000000000106'
   AND i.proposed_amount=2.35 AND i.currency_code='XTS' AND p.total_amount=2.35 AND p.impact_count=1
 ) THEN
  RAISE EXCEPTION 'The handoff must preserve approved evidence, exact decimal total, and employee identity.';
 END IF;
END $handoff_round_trip$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
SELECT public.attendance_acknowledge_payroll_handoff(
 (current_setting('app.test_attendance_handoff')::jsonb->>'batch_id')::uuid,'accepted','SYNTHETIC-NOT-PAYROLL','{}'
);
DO $acknowledgement_round_trip$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_acknowledgements
  WHERE batch_id=(current_setting('app.test_attendance_handoff')::jsonb->>'batch_id')::uuid AND outcome='accepted') THEN
  RAISE EXCEPTION 'Independent handoff acknowledgement was not recorded.';
 END IF;
END $acknowledgement_round_trip$;

SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
INSERT INTO public.attendance_operating_mode_assignments(id,assignment_scope,employee_id,operating_mode,effective_from)
 VALUES('eeeeeeee-7300-4000-8000-000000000121','employee','eeeeeeee-7300-4000-8000-000000000100','biometric','2026-09-02');
INSERT INTO public.attendance_biometric_devices(id,device_code,display_name,adapter_key,connection_type,timezone_name)
 VALUES('eeeeeeee-7300-4000-8000-000000000122','SYN-BIO','Synthetic device','file_import','file','Etc/UTC');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_operating_mode_decisions(assignment_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000121','approved');
INSERT INTO public.attendance_biometric_device_decisions(device_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000122','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $$ DECLARE picker jsonb; BEGIN
 picker:=public.attendance_financial_device_picker('device','SYN-BIO',0,40,'eeeeeeee-7300-4000-8000-000000000122');
 IF picker->'selected'->>'adapter_key' IS DISTINCT FROM 'file_import' OR jsonb_array_length(picker->'rows')<>1 THEN RAISE EXCEPTION 'Approved biometric device missing from picker: %',picker; END IF;
END $$;
INSERT INTO public.attendance_biometric_employee_mappings(id,device_id,device_user_key,employee_id,effective_from)
 VALUES('eeeeeeee-7300-4000-8000-000000000123','eeeeeeee-7300-4000-8000-000000000122','SYN-STAFF','eeeeeeee-7300-4000-8000-000000000100','2026-09-02');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_biometric_mapping_decisions(mapping_id,decision) VALUES('eeeeeeee-7300-4000-8000-000000000123','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $ingest$
DECLARE payload_ jsonb;
  device uuid:='eeeeeeee-7300-4000-8000-000000000122';
  result jsonb;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('source_event_key',encode(sha256(convert_to(description,'UTF8')),'hex'),
  'device_user_key',person,'occurred_at',occurred_at,'event_kind',kind))
 INTO payload_
 FROM (VALUES ('SYN-ENTRY','SYN-STAFF','2026-09-02T08:00:00Z','entry'),('SYN-EXIT','SYN-STAFF','2026-09-02T16:00:00Z','exit'),
   ('SYN-UNKNOWN','SYN-UNMAPPED','2026-09-02T08:00:00Z','entry'),('SYN-ENTRY-MISSING-EXIT','SYN-STAFF','2026-09-03T08:00:00Z','entry'),
   ('SYN-NIGHT-ENTRY','SYN-STAFF','2026-09-04T20:00:00Z','entry'),('SYN-NIGHT-EXIT','SYN-STAFF','2026-09-05T04:00:00Z','exit'),
   ('SYN-UNRELATED-NEXT-DAY','SYN-STAFF','2026-09-05T12:00:00Z','entry')) q(description,person,occurred_at,kind);
 result:=public.attendance_ingest_biometric_batch(device,'file_import',now(),now(),payload_);
 IF (result->>'stored_count')::int IS DISTINCT FROM 7 OR (result->>'duplicate_count')::int IS DISTINCT FROM 0 THEN
  RAISE EXCEPTION 'Synthetic biometric import failed %',result;
 END IF;
 result:=public.attendance_ingest_biometric_batch(device,'file_import',now(),now(),payload_);
 IF (result->>'stored_count')::int IS DISTINCT FROM 0 OR (result->>'duplicate_count')::int IS DISTINCT FROM 7 THEN
  RAISE EXCEPTION 'Duplicate biometric import failed %',result;
 END IF;
 IF (SELECT count(*) FROM public.attendance_device_latest_sync(ARRAY[device]))<>1 THEN RAISE EXCEPTION 'Device history latest sync missing'; END IF;
END $ingest$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
INSERT INTO public.attendance_biometric_event_decisions(event_id,decision)
 SELECT id,'accepted' FROM public.attendance_biometric_events WHERE device_id='eeeeeeee-7300-4000-8000-000000000122' AND event_status='mapped';
DO $unmapped$
BEGIN
 IF (SELECT count(*) FROM public.attendance_biometric_events WHERE device_id='eeeeeeee-7300-4000-8000-000000000122' AND event_status='unmapped')<>1 THEN
  RAISE EXCEPTION 'Unmapped biometric event did not stay unassigned.';
 END IF;
 BEGIN
  INSERT INTO public.attendance_biometric_event_decisions(event_id,decision)
   SELECT id,'accepted' FROM public.attendance_biometric_events WHERE device_id='eeeeeeee-7300-4000-8000-000000000122' AND event_status='unmapped';
  RAISE EXCEPTION 'Unmapped biometric event could be accepted.';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'Only events with an approved employee mapping%' THEN RAISE; END IF;
 END;
END $unmapped$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $calculate$
DECLARE employee uuid:='eeeeeeee-7300-4000-8000-000000000100';
 events uuid[];
 result jsonb;
BEGIN
 SELECT array_agg(id) INTO events FROM public.attendance_calculation_event_options(employee,'2026-09-02');
 IF cardinality(events) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'Biometric event selector offered the wrong evidence.'; END IF;
 result:=public.attendance_calculate_day(employee,'2026-09-02','biometric','[]',events,true);
 IF result->>'classification' IS DISTINCT FROM 'on_time' THEN RAISE EXCEPTION 'Accepted entry/exit did not calculate on time: %',result; END IF;
 SELECT array_agg(id) INTO events FROM public.attendance_calculation_event_options(employee,'2026-09-04');
 IF cardinality(events) IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'The overnight calculation did not restrict next-day punches to the approved shift end.'; END IF;
 result:=public.attendance_calculate_day(employee,'2026-09-04','biometric','[]',events,true);
 IF result->>'classification' IS DISTINCT FROM 'on_time' THEN RAISE EXCEPTION 'Accepted overnight entry/exit did not calculate on time: %',result; END IF;
 SELECT array_agg(id) INTO events FROM public.attendance_calculation_event_options(employee,'2026-09-03');
 result:=public.attendance_calculate_day(employee,'2026-09-03','biometric','[]',events,true);
 IF result->>'classification' IS DISTINCT FROM 'needs_review'
  OR result->'metrics'->>'reason_code' IS NULL THEN
  RAISE EXCEPTION 'Missing biometric punch did not fail safely: %',result;
 END IF;
END $calculate$;
SELECT set_config('app.test_do_not_classify_policy', public.policy_settings_create_draft(
 'attendance.calculation_rules','Attendance','Synthetic missing-punch setting change',NULL,
 '{"lateness":{"enabled":false,"grace_period_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "early_departure":{"enabled":false,"threshold_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},
 "absence":{"full_day_condition":"no_valid_sessions","partial_session_condition":"one_or_more_required_shifts_missing","missing_punch_action":"do_not_classify"},
 "leave":{"measurement_unit":null,"units_per_day":null,"full_day_match_method":null},
 "holiday":{"exempt_when_calendar_entry":false}}','json','2026-09-03',NULL)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
SELECT public.policy_settings_approve(current_setting('app.test_do_not_classify_policy')::uuid,'SYNTHETIC-ALTERNATIVE');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $alternative_rule$
DECLARE employee uuid:='eeeeeeee-7300-4000-8000-000000000100'; events uuid[]; result jsonb;
BEGIN
 SELECT array_agg(id) INTO events FROM public.attendance_calculation_event_options(employee,'2026-09-03');
 result:=public.attendance_calculate_day(employee,'2026-09-03','biometric','[]',events,true);
 IF result->>'rules_setting_id' IS DISTINCT FROM current_setting('app.test_do_not_classify_policy') THEN
   RAISE EXCEPTION 'Alternative policy was not selected.';
 END IF;
 IF result->>'classification' IS DISTINCT FROM 'unclassified'
   OR result->'metrics'->>'reason_code' IS DISTINCT FROM 'missing_punch_unclassified' THEN
   RAISE EXCEPTION 'The approved do-not-classify policy must remain blocked with its own audit outcome: %',result;
 END IF;
 PERFORM set_config('app.test_unclassified_run',result->>'id',true);
END $alternative_rule$;

SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000002',true);
DO $no_payroll_from_incomplete$
BEGIN
 BEGIN
  INSERT INTO public.attendance_calculation_decisions(calculation_run_id,decision)
  VALUES(current_setting('app.test_unclassified_run')::uuid,'approved');
  RAISE EXCEPTION 'Unclassified biometric evidence could be approved for Payroll.';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'A calculation requiring configuration or review%' THEN RAISE; END IF;
 END;
END $no_payroll_from_incomplete$;

-- Independent AI projection must match the existing Attendance/HR permission
-- boundary. These are synthetic classifications approved above.
RESET ROLE;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('eeeeeeee-7300-4000-8000-000000000003','authenticated','authenticated','attendance-only-ai@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES('workforce-ai-attendance-only','Synthetic limited AI reader',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='workforce-ai-attendance-only' AND ((p.module='attendance' AND p.action='view') OR (p.module='ai_sib' AND p.action='use')))
OR (r.name='workforce-regression-maker' AND p.module='ai_sib' AND p.action='use');
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'eeeeeeee-7300-4000-8000-000000000003',id FROM public.roles WHERE name='workforce-ai-attendance-only';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000003',true);
DO $limited_ai$
BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(public.ai_sib_live_policy_context('attendance','2026-09-01')) x WHERE x->>'key'='attendance.scoped_financial_rules') THEN
  RAISE EXCEPTION 'Attendance-only AI reader must not receive restricted HR classification evidence';
 END IF;
END $limited_ai$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7300-4000-8000-000000000001',true);
DO $combined_ai$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.ai_sib_live_policy_context('attendance','2026-09-01')) x WHERE x->>'key'='attendance.scoped_financial_rules' AND x->>'scope' LIKE '%SYN-FIN-POLICY') THEN
  RAISE EXCEPTION 'Joint role must retain the approved classification context';
 END IF;
END $combined_ai$;
RESET ROLE;
ROLLBACK;
