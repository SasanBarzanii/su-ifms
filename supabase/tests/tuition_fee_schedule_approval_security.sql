\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('bbbbbbbb-6000-4000-8000-000000000021','authenticated','authenticated','fee-manager@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000022','authenticated','authenticated','fee-approver@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES
 ('student_finance','view','test'),('student_finance','create','test'),('student_finance','manage_enrollments','test'),
 ('tuition','view','test'),('tuition','manage_schedules','test'),('tuition','approve_schedules','test'),('tuition','approve_plans','test'),('tuition','create_accounts','test')
ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES
 ('fee-manager-approval-test','synthetic fee schedule manager'),
 ('fee-approver-approval-test','synthetic fee schedule approver');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fee-manager-approval-test'
 AND ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments')) OR (p.module='tuition' AND p.action IN('view','manage_schedules')));
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fee-approver-approval-test'
 AND ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments')) OR (p.module='tuition' AND p.action IN('view','manage_schedules','approve_schedules','create_accounts')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000021',id FROM public.roles WHERE name='fee-manager-approval-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000022',id FROM public.roles WHERE name='fee-approver-approval-test';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
DO $manager$
DECLARE sid uuid;plan_id uuid;sch uuid;sch_self uuid;rejected boolean;
BEGIN
 sid:=public.create_student_record('FEE-APPROVAL-1','Fee Approval Student',NULL,NULL,NULL,NULL,DATE '2026-09-01',
  '2026-2027','Faculty of Science','Computer Science','Master''s','morning',DATE '2026-09-15',true);
 plan_id:=public.create_tuition_installment_plan('Fee approval test plan','2026-2027',NULL,
  '[{"percentage":100,"due_date":"2026-09-15","label":"Annual fee"}]'::jsonb);
 rejected:=false;
 BEGIN PERFORM public.activate_tuition_installment_plan(plan_id,'MANAGER-SELF-APPROVAL');
 EXCEPTION WHEN insufficient_privilege THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'Plan manager without approval permission activated an installment plan'; END IF;
 sch:=public.create_tuition_fee_schedule('2026-2027','Faculty of Science','Computer Science','Master''s','morning',
  1000000,'IQD',DATE '2026-09-01',DATE '2027-06-30','POLICY-FEE-2026');
 rejected:=false;
 BEGIN PERFORM public.activate_tuition_fee_schedule(sch,'APPROVAL-2026-01');
 PERFORM public.activate_tuition_installment_plan(plan_id,'PLAN-APPROVAL-2026-01');
 IF NOT EXISTS(SELECT 1 FROM public.tuition_installment_plans WHERE id=plan_id AND status='active'
  AND approval_reference='PLAN-APPROVAL-2026-01' AND approved_by=auth.uid() AND approved_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Approved installment plan did not retain approver and approval reference';
 END IF;
 sch_self:=public.create_tuition_fee_schedule('2026-2027','Faculty of Science','Mathematics','Master''s','morning',
  500000,'IQD',DATE '2026-09-01',DATE '2027-06-30','SELF-APPROVAL-TEST');
 rejected:=false;
 BEGIN PERFORM public.activate_tuition_fee_schedule(sch_self,'SELF-APPROVAL-2026');
 EXCEPTION WHEN insufficient_privilege THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'Fee schedule creator with approval permission approved their own schedule'; END IF;
 EXCEPTION WHEN insufficient_privilege THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'Schedule manager without approval permission activated a fee'; END IF;
 -- The legacy one-argument activation entry point must not remain callable.
 rejected:=false;
 BEGIN PERFORM public.activate_tuition_fee_schedule(sch);
 EXCEPTION WHEN insufficient_privilege THEN rejected:=true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'Legacy activation function bypassed the approval gate'; END IF;
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
 PERFORM public.activate_tuition_fee_schedule(sch,'APPROVAL-2026-01');
 IF NOT EXISTS(SELECT 1 FROM public.tuition_fee_schedules WHERE id=sch AND status='active'
  AND approval_reference='APPROVAL-2026-01' AND approved_by=auth.uid() AND approved_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Approved fee schedule did not retain approver and approval reference';
 END IF;
 PERFORM public.assess_student_tuition(sid,sch,plan_id);
 -- A later approved price revision must not rewrite the first assessed account.
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
 sch:=public.create_tuition_fee_schedule('2026-2027','Faculty of Science','Computer Science','Master''s','morning',
  1250000,'IQD',DATE '2026-09-01',DATE '2027-06-30','POLICY-FEE-REVISION-2026');
 PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
 PERFORM public.activate_tuition_fee_schedule(sch,'APPROVAL-2026-02');
 IF (SELECT annual_fee FROM public.student_tuition_accounts WHERE student_id=sid)<>1000000 THEN
  RAISE EXCEPTION 'Changing a fee schedule rewrote an existing student assessment';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.tuition_fee_schedules WHERE id=sch AND annual_fee=1250000
  AND status='active' AND approval_reference='APPROVAL-2026-02') THEN
  RAISE EXCEPTION 'Revised fee schedule was not activated as a new version';
 END IF;
END;
$manager$;
RESET ROLE;
ROLLBACK;
