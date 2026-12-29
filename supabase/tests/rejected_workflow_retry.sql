\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('eeeeeeee-7320-4000-8000-000000000001','authenticated','authenticated','retry-maker@example.invalid','','{}','{}',now(),now()),
('eeeeeeee-7320-4000-8000-000000000002','authenticated','authenticated','retry-checker@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description,is_system_role) VALUES
('retry-regression-maker','synthetic maker',false),('retry-regression-checker','synthetic checker',false);
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='retry-regression-maker' AND (
 (p.module='policy_settings' AND p.action IN('view','manage')) OR
 (p.module='hr' AND p.action IN('view','create','manage_leave_accruals','view_leave_balances')) OR
 (p.module='attendance' AND p.action IN('view','manage_assignments'))
)) OR (r.name='retry-regression-checker' AND (
 (p.module='policy_settings' AND p.action IN('view','approve')) OR
 (p.module='hr' AND p.action IN('view','approve_leave_accruals','view_leave_balances')) OR
 (p.module='attendance' AND p.action IN('view','approve_assignments'))
));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'eeeeeeee-7320-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='retry-regression-maker'
UNION ALL SELECT 'eeeeeeee-7320-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='retry-regression-checker';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000001',true);
SELECT set_config('app.retry_hr_policy',public.policy_settings_create_draft(
 'hr.options','HR','Synthetic HR retry options',NULL,
 '{"employment_types":[{"value":"retry-type"}],"employment_statuses":[{"value":"retry-active"}],"job_titles":[{"value":"retry-title"}],"contract_types":[],"contract_statuses":[],"leave_types":[{"value":"retry-leave"}],"leave_measurement_units":[{"value":"retry-day"}],"leave_entitlement_rules":[{"value":"retry-rule","leave_type":"retry-leave","measurement_unit":"retry-day","allow_manual_adjustments":true,"allow_leave_deduction":true,"allow_negative_balance":false,"accrual_method":"fixed_per_period","accrual_frequency":"monthly","accrual_amount_per_period":2,"eligible_employment_types":["retry-type"],"eligible_employment_statuses":["retry-active"],"prorate_partial_periods":false,"proration_basis":"not_applicable","eligibility_basis":"batch_date","expiry_method":"never"}]}',
 'json','2026-09-01',NULL)::text,true);
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000002',true);
SELECT public.policy_settings_approve(current_setting('app.retry_hr_policy')::uuid,'SYNTHETIC-RETRY-HR');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000001',true);
INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date)
VALUES('eeeeeeee-7320-4000-8000-000000000100','SYN-RETRY-EMP','Synthetic Worker','retry-title','retry-type','retry-active','2026-09-01');
INSERT INTO public.attendance_schedule_groups(id,group_code,name) VALUES('eeeeeeee-7320-4000-8000-000000000101','SYN-RETRY-GRP','Synthetic Group');
INSERT INTO public.attendance_schedule_group_members(id,group_id,employee_id,effective_from,effective_to)
VALUES('eeeeeeee-7320-4000-8000-000000000102','eeeeeeee-7320-4000-8000-000000000101','eeeeeeee-7320-4000-8000-000000000100','2026-09-01','2026-09-30');
SELECT set_config('app.retry_batch_first',public.hr_leave_accrual_batch_create('retry-leave','retry-day','2026-09-01','2026-09-30')::text,true);
DO $pending$
BEGIN
 BEGIN
  PERFORM public.hr_leave_accrual_batch_create('retry-leave','retry-day','2026-09-01','2026-09-30');
  RAISE EXCEPTION 'Duplicate pending accrual accepted' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'A pending or approved accrual batch%' THEN RAISE; END IF;
 END;
 BEGIN
  INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from,effective_to)
  VALUES('eeeeeeee-7320-4000-8000-000000000101','eeeeeeee-7320-4000-8000-000000000100','2026-09-01','2026-09-30');
  RAISE EXCEPTION 'Duplicate pending membership accepted' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'This employee already has an overlapping membership period%' THEN RAISE; END IF;
 END;
END $pending$;
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000002',true);
SELECT public.hr_leave_accrual_decision_create(current_setting('app.retry_batch_first')::uuid,'rejected','Synthetic rejection');
INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision)
VALUES('eeeeeeee-7320-4000-8000-000000000102','rejected');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000001',true);
SELECT set_config('app.retry_batch_second',public.hr_leave_accrual_batch_create('retry-leave','retry-day','2026-09-01','2026-09-30')::text,true);
INSERT INTO public.attendance_schedule_group_members(id,group_id,employee_id,effective_from,effective_to)
VALUES('eeeeeeee-7320-4000-8000-000000000103','eeeeeeee-7320-4000-8000-000000000101','eeeeeeee-7320-4000-8000-000000000100','2026-09-01','2026-09-30');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000002',true);
SELECT public.hr_leave_accrual_decision_create(current_setting('app.retry_batch_second')::uuid,'approved','Synthetic independent approval');
INSERT INTO public.attendance_schedule_group_member_decisions(membership_id,decision)
VALUES('eeeeeeee-7320-4000-8000-000000000103','approved');
SELECT set_config('request.jwt.claim.sub','eeeeeeee-7320-4000-8000-000000000001',true);
DO $verified$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.hr_leave_accrual_batches WHERE id=current_setting('app.retry_batch_second')::uuid AND replaces_batch_id=current_setting('app.retry_batch_first')::uuid) THEN
  RAISE EXCEPTION 'Rejected accrual provenance lost';
 END IF;
 IF (SELECT count(*) FROM public.hr_leave_balance_entries WHERE employee_id='eeeeeeee-7320-4000-8000-000000000100' AND entry_type='entitlement_accrual')<>1 THEN
  RAISE EXCEPTION 'Accrual was not posted exactly once';
 END IF;
 BEGIN
  PERFORM public.hr_leave_accrual_batch_create('retry-leave','retry-day','2026-09-01','2026-09-30');
  RAISE EXCEPTION 'Duplicate approved accrual accepted' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'A pending or approved accrual batch%' THEN RAISE; END IF;
 END;
 BEGIN
  INSERT INTO public.attendance_schedule_group_members(group_id,employee_id,effective_from,effective_to)
  VALUES('eeeeeeee-7320-4000-8000-000000000101','eeeeeeee-7320-4000-8000-000000000100','2026-09-01','2026-09-30');
  RAISE EXCEPTION 'Duplicate approved membership accepted' USING ERRCODE='22023';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'This employee already has an overlapping membership period%' THEN RAISE; END IF;
 END;
END $verified$;
RESET ROLE;
DO $period_fence$
BEGIN
 IF (SELECT count(*) FROM private.hr_leave_accrual_period_fences
      WHERE leave_type='retry-leave' AND measurement_unit='retry-day'
        AND period_start='2026-09-01' AND period_end='2026-09-30')<>1 THEN
  RAISE EXCEPTION 'Retry must use one canonical business period fence';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_class
   WHERE oid='private.hr_leave_accrual_period_fences'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR has_table_privilege('authenticated','private.hr_leave_accrual_period_fences','INSERT')
 OR has_table_privilege('authenticated','private.hr_leave_accrual_period_fences','UPDATE')
 OR has_function_privilege('authenticated','private.bump_hr_leave_accrual_period_fence(text,text,date,date)','EXECUTE')
 THEN RAISE EXCEPTION 'Internal write fence must not be client-mutable'; END IF;
END $period_fence$;
ROLLBACK;
