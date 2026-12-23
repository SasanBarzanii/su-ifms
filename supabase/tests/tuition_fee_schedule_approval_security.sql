\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('bbbbbbbb-6000-4000-8000-000000000021','authenticated','authenticated','fee-manager@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-6000-4000-8000-000000000022','authenticated','authenticated','fee-approver@example.invalid','','{}','{}',now(),now());

-- Synthetic academic options for this suite; no institutional values are seeded.
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference
) VALUES (
 'student_finance.academic_options','Student Finance','Synthetic academic test options',
 $academic${"study_levels":[{"value":"Master's"}],"study_modes":[{"value":"morning"}]}$academic$,
 'json',DATE '2000-01-01',1,'active','bbbbbbbb-6000-4000-8000-000000000021','bbbbbbbb-6000-4000-8000-000000000022',now(),'SYNTHETIC-ACADEMIC-OPTIONS'
);


INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES (
 'tuition.options','Student Finance','Synthetic Tuition options',
 '{"currencies":[{"value":"IQD","label_en":"Iraqi dinar"}],"payment_methods":[{"value":"cash","label_en":"Cash"},{"value":"bank_transfer","label_en":"Bank transfer"},{"value":"pos","label_en":"POS"},{"value":"other","label_en":"Other"}]}',
 'json',DATE '2026-01-01',NULL,9001,'active',
 'bbbbbbbb-6000-4000-8000-000000000021','bbbbbbbb-6000-4000-8000-000000000022',now(),'SYNTHETIC-TUITION-OPTIONS'
);
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,
 created_by,approved_by,approved_at,approval_reference
) VALUES (
 'tuition.adjustments','Student Finance','Synthetic Tuition adjustment options',
 '{"adjustment_types":["discount","waiver","increase"],"calculation_types":["percentage","fixed"],"require_policy_reference":true}',
 'json',DATE '2026-01-01',NULL,9002,'active',
 'bbbbbbbb-6000-4000-8000-000000000021','bbbbbbbb-6000-4000-8000-000000000022',now(),'SYNTHETIC-TUITION-ADJUSTMENTS'
);


INSERT INTO public.permissions(module,action,description) VALUES
 ('student_finance','view','test'),('student_finance','create','test'),('student_finance','manage_enrollments','test'),
 ('tuition','view','test'),('tuition','manage_schedules','test'),('tuition','approve_schedules','test'),
 ('tuition','approve_plans','test'),('tuition','adjust','test'),('tuition','approve_adjustments','test'),('tuition','create_accounts','test')
ON CONFLICT(module,action) DO NOTHING;

INSERT INTO public.roles(name,description) VALUES
 ('fee-manager-approval-test','synthetic fee schedule manager'),
 ('fee-approver-approval-test','synthetic fee schedule approver');

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fee-manager-approval-test'
 AND ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments'))
   OR (p.module='tuition' AND p.action IN('view','manage_schedules','adjust','create_accounts')));

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='fee-approver-approval-test'
 AND ((p.module='student_finance' AND p.action IN('view','create','manage_enrollments'))
   OR (p.module='tuition' AND p.action IN('view','manage_schedules','approve_schedules','approve_plans','adjust','approve_adjustments','create_accounts')));

INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000021',id FROM public.roles WHERE name='fee-manager-approval-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-6000-4000-8000-000000000022',id FROM public.roles WHERE name='fee-approver-approval-test';

SELECT set_config('test.tuition_policy_setting_id',(SELECT id::text FROM public.institutional_policy_settings WHERE setting_key='tuition.options' AND version=9001),true);
CREATE FUNCTION public.test_mutate_approved_tuition_plan_line(p_plan_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  UPDATE public.tuition_installment_plan_lines
  SET label = 'Synthetic tamper attempt'
  WHERE plan_id = p_plan_id;
END;
$function$;
ALTER FUNCTION public.test_mutate_approved_tuition_plan_line(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.test_mutate_approved_tuition_plan_line(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.test_mutate_approved_tuition_plan_line(uuid) TO authenticated;

CREATE FUNCTION public.test_mutate_approved_tuition_plan_metadata(p_plan_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  UPDATE public.tuition_installment_plans
  SET effective_from = effective_from + 1
  WHERE id = p_plan_id;
END;
$function$;
ALTER FUNCTION public.test_mutate_approved_tuition_plan_metadata(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.test_mutate_approved_tuition_plan_metadata(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.test_mutate_approved_tuition_plan_metadata(uuid) TO authenticated;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);

DO $maker_checker$
DECLARE
  v_student uuid;
  v_plan uuid;
  v_plan_v2 uuid;
  v_plan_v3 uuid;
  v_future_student uuid;
  v_schedule uuid;
  v_self_schedule uuid;
  v_revision uuid;
  v_installment uuid;
  v_adjustment_request uuid;
  v_other_request uuid;
  v_adjustment uuid;
  v_visible_count integer;
  v_visible_requests jsonb;
  v_rejected boolean;
BEGIN
  v_rejected := false;
  BEGIN
    PERFORM public.create_tuition_fee_schedule(
      '2025-2026','Faculty of Science','Computer Science','Master''s','morning',
      900000,'IQD',DATE '2025-09-01',DATE '2026-06-30','NO-EFFECTIVE-POLICY'
    );
  EXCEPTION WHEN invalid_parameter_value THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Fee schedule creation succeeded without an effective approved currency policy';
  END IF;

  v_student := public.create_student_record(
    'FEE-APPROVAL-1','Fee Approval Student',NULL,NULL,NULL,NULL,DATE '2026-09-01',
    '2026-2027','Faculty of Science','Computer Science','Master''s','morning',DATE '2026-09-15',true
  );

  v_rejected := false;
  BEGIN
    PERFORM public.create_tuition_installment_plan_version(
      'Fee approval test plan','2026-2027',NULL,
      '[{"percentage":100,"due_date":"2026-09-15","label":"Annual fee"}]'::jsonb,
      NULL,NULL,NULL
    );
  EXCEPTION WHEN invalid_parameter_value THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'A Tuition plan version was created without an explicit effective date';
  END IF;

  v_plan := public.create_tuition_installment_plan_version(
    'Fee approval test plan','2026-2027',NULL,
    '[{"percentage":100,"due_date":"2026-09-15","label":"Annual fee"}]'::jsonb,
    DATE '2026-09-01',NULL,NULL
  );
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_installment_plan(v_plan,'MANAGER-SELF-APPROVAL');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Plan manager without approve_plans activated an installment plan';
  END IF;

  v_schedule := public.create_tuition_fee_schedule(
    '2026-2027','Faculty of Science','Computer Science','Master''s','morning',
    1000000,'IQD',DATE '2026-09-01',DATE '2027-06-30','POLICY-FEE-2026'
  );
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_fee_schedule(v_schedule,'MANAGER-APPROVAL');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Schedule manager without approve_schedules activated a fee';
  END IF;

  -- The old one-argument activation entry point must not bypass approval.
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_fee_schedule(v_schedule);
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Legacy fee schedule activation function bypassed the approval gate';
  END IF;

  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  PERFORM public.activate_tuition_fee_schedule(v_schedule,'APPROVAL-2026-01');
  IF NOT EXISTS (
    SELECT 1 FROM public.tuition_fee_schedules
    WHERE id=v_schedule AND currency_policy_setting_id=current_setting('test.tuition_policy_setting_id')::uuid
  ) THEN
    RAISE EXCEPTION 'Fee schedule did not retain the currency policy version used';
  END IF;
  PERFORM public.activate_tuition_installment_plan(v_plan,'PLAN-APPROVAL-2026-01');

  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  v_plan_v2 := public.create_tuition_installment_plan_version(
    'Fee approval test plan','2026-2027','REVISION-2027',
    '[{"percentage":60,"due_date":"2027-01-15","label":"First revised installment"},{"percentage":40,"due_date":"2027-05-15","label":"Second revised installment"}]'::jsonb,
    DATE '2027-01-01',NULL,v_plan
  );
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_installment_plan(v_plan_v2,'MANAGER-SELF-APPROVAL-2027');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'A plan revision creator approved their own version';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  PERFORM public.activate_tuition_installment_plan(v_plan_v2,'PLAN-APPROVAL-2027-01');

  -- An approver who also manages plans still cannot approve their own revision.
  v_plan_v3 := public.create_tuition_installment_plan_version(
    'Fee approval test plan','2026-2027','REVISION-2027-2',
    '[{"percentage":100,"due_date":"2027-06-15","label":"Third version installment"}]'::jsonb,
    DATE '2027-06-01',NULL,v_plan_v2
  );
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_installment_plan(v_plan_v3,'APPROVER-SELF-APPROVAL-2027');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'An approver who created a plan revision approved their own version';
  END IF;
  v_rejected := false;
  BEGIN
    PERFORM public.create_tuition_installment_plan_version(
      'Fee approval test plan','2026-2027','DUPLICATE-REVISION',
      '[{"percentage":100,"due_date":"2027-06-15","label":"Duplicate draft"}]'::jsonb,
      DATE '2027-06-01',NULL,v_plan_v2
    );
  EXCEPTION WHEN unique_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'A second pending revision was created from the same predecessor';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.test_mutate_approved_tuition_plan_line(v_plan);
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Approved Tuition plan installment lines could be modified';
  END IF;
  v_rejected := false;
  BEGIN
    PERFORM public.test_mutate_approved_tuition_plan_metadata(v_plan);
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Approved Tuition plan effective dates could be modified';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tuition_installment_plans older
    JOIN public.tuition_installment_plans newer ON newer.supersedes_plan_id=older.id
    WHERE older.id=v_plan AND older.status='superseded'
      AND older.version_no=1 AND newer.id=v_plan_v2
      AND newer.status='active' AND newer.version_no=2
      AND newer.series_id=older.series_id
  ) THEN
    RAISE EXCEPTION 'Approved plan revision did not preserve and supersede the prior version correctly';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tuition_installment_plans
    WHERE id=v_plan AND status='superseded'
      AND approval_reference='PLAN-APPROVAL-2026-01'
      AND approved_by=auth.uid() AND approved_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Approved installment plan did not retain approver and approval reference';
  END IF;

  -- An approver who also has schedule-management permission still cannot
  -- approve a fee schedule they personally created.
  v_self_schedule := public.create_tuition_fee_schedule(
    '2026-2027','Faculty of Science','Mathematics','Master''s','morning',
    500000,'IQD',DATE '2026-09-01',DATE '2027-06-30','SELF-APPROVAL-TEST'
  );
  v_rejected := false;
  BEGIN
    PERFORM public.activate_tuition_fee_schedule(v_self_schedule,'SELF-APPROVAL-2026');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Fee schedule creator with approval permission approved their own schedule';
  END IF;

  -- Approving a later period must not take the historical fee out of service.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  v_revision:=public.create_tuition_fee_schedule(
    '2026-2027','Faculty of Science','Computer Science','Master''s','morning',
    1250000,'IQD',DATE '2027-03-01',DATE '2027-04-30','FUTURE-FEE-CHECK');
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  PERFORM public.activate_tuition_fee_schedule(v_revision,'FUTURE-FEE-APPROVAL');
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  PERFORM public.assess_student_tuition(v_student,v_schedule,v_plan);
  IF (SELECT count(*) FROM public.tuition_installment_plan_lines WHERE plan_id=v_plan)<>1
     OR (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id=v_plan)<>100
     OR (SELECT count(*) FROM public.tuition_installment_plan_lines WHERE plan_id=v_plan_v2)<>2 THEN
    RAISE EXCEPTION 'A plan revision changed or failed to preserve immutable installment lines';
  END IF;
  v_rejected := false;
  BEGIN
    PERFORM public.assess_student_tuition(v_student,v_schedule,v_plan_v2);
  EXCEPTION WHEN invalid_parameter_value THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'A future Tuition plan version was accepted before its effective date';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  v_future_student := public.create_student_record(
    'FEE-APPROVAL-2','Fee Approval Future Student',NULL,NULL,NULL,NULL,DATE '2027-01-15',
    '2026-2027','Faculty of Science','Computer Science','Master''s','morning',DATE '2027-01-15',true
  );
  v_rejected := false;
  BEGIN
    PERFORM public.assess_student_tuition(v_future_student,v_schedule,v_plan);
  EXCEPTION WHEN invalid_parameter_value THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'An older Tuition plan version was accepted after its successor became effective';
  END IF;
  PERFORM public.assess_student_tuition(v_future_student,v_schedule,v_plan_v2);
  IF NOT EXISTS (
    SELECT 1 FROM public.student_tuition_accounts
    WHERE student_id=v_student AND plan_id=v_plan
  ) OR NOT EXISTS (
    SELECT 1 FROM public.student_tuition_accounts
    WHERE student_id=v_future_student AND plan_id=v_plan_v2
  ) THEN
    RAISE EXCEPTION 'Tuition assessments did not retain the correct effective plan version';
  END IF;
  SELECT id INTO v_installment FROM public.tuition_installments
  WHERE account_id=(SELECT id FROM public.student_tuition_accounts WHERE student_id=v_student)
    AND installment_type='scheduled' ORDER BY sequence_no LIMIT 1;
  v_adjustment_request:=public.request_tuition_adjustment(
    (SELECT id FROM public.student_tuition_accounts WHERE student_id=v_student),
    v_installment,'discount','percentage',5,DATE '2026-09-01',NULL,
    'Synthetic maker checker adjustment','POLICY-TEST'
  );
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  v_other_request:=public.request_tuition_adjustment(
    (SELECT id FROM public.student_tuition_accounts WHERE student_id=v_student),
    v_installment,'discount','percentage',2,DATE '2026-09-01',NULL,
    'Synthetic second requester adjustment','POLICY-TEST'
  );
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  SELECT count(*) INTO v_visible_count FROM public.tuition_adjustment_requests;
  v_visible_requests:=public.get_tuition_adjustment_requests('pending');
  IF v_visible_count<>1 OR jsonb_array_length(v_visible_requests)<>1
     OR v_visible_requests->0->>'id'<>v_adjustment_request::text THEN
    RAISE EXCEPTION 'A requester could view another user''s Tuition adjustment request';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  SELECT count(*) INTO v_visible_count FROM public.tuition_adjustment_requests;
  IF v_visible_count<>2 THEN
    RAISE EXCEPTION 'An authorized Tuition approver could not view all pending adjustment requests';
  END IF;
  PERFORM public.cancel_tuition_adjustment_request(v_other_request);
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  v_rejected:=false;
  BEGIN
    PERFORM public.approve_tuition_adjustment_request(v_adjustment_request,'MANAGER-CANNOT-APPROVE');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected:=true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Tuition adjustment requester role approved without approve_adjustments permission';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  v_adjustment:=public.approve_tuition_adjustment_request(v_adjustment_request,'INDEPENDENT-ADJUSTMENT-APPROVAL');
  IF NOT EXISTS(
    SELECT 1 FROM public.tuition_adjustments
    WHERE id=v_adjustment AND request_id=v_adjustment_request
      AND created_by='bbbbbbbb-6000-4000-8000-000000000021'
      AND approved_by='bbbbbbbb-6000-4000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'Independent Tuition adjustment approval evidence was not retained';
  END IF;

  -- A later approved price revision must not rewrite an existing assessment.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000021',true);
  v_revision := public.create_tuition_fee_schedule(
    '2026-2027','Faculty of Science','Computer Science','Master''s','morning',
    1250000,'IQD',DATE '2026-09-01',DATE '2027-06-30','POLICY-FEE-REVISION-2026'
  );
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-6000-4000-8000-000000000022',true);
  PERFORM public.activate_tuition_fee_schedule(v_revision,'APPROVAL-2026-02');

  IF (SELECT annual_fee FROM public.student_tuition_accounts WHERE student_id=v_student)<>1000000 THEN
    RAISE EXCEPTION 'Changing a fee schedule rewrote an existing student assessment';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.tuition_fee_schedules
    WHERE id=v_revision AND annual_fee=1250000 AND status='active'
      AND approval_reference='APPROVAL-2026-02'
  ) THEN
    RAISE EXCEPTION 'Revised fee schedule was not activated as a new version';
  END IF;
END;
$maker_checker$;

RESET ROLE;
ROLLBACK;
