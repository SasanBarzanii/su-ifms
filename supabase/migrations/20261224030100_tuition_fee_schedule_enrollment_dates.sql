-- Choose the latest independently approved fee schedule effective on enrollment; an expired replacement cannot reactivate its predecessor.
CREATE OR REPLACE FUNCTION public.assess_student_tuition(p_student uuid, p_schedule uuid, p_plan uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  e public.student_enrollments%ROWTYPE;
  s public.tuition_fee_schedules%ROWTYPE;
  pl public.tuition_installment_plans%ROWTYPE;
  v_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','create_accounts') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO e
  FROM public.student_enrollments
  WHERE student_id = p_student AND is_current
  FOR UPDATE;
  SELECT * INTO s
  FROM public.tuition_fee_schedules
  WHERE status IN ('active','superseded')
    AND academic_year=e.academic_year AND lower(faculty_name)=lower(e.faculty_name)
    AND lower(department_name)=lower(e.department_name)
    AND study_level=e.study_level AND study_mode=e.study_mode
    AND approval_reference IS NOT NULL AND approved_by IS NOT NULL AND approved_at IS NOT NULL
    AND created_by IS DISTINCT FROM approved_by
    AND effective_from<=e.enrollment_start_date
  ORDER BY effective_from DESC,version DESC,id
  LIMIT 1
  FOR SHARE;
  SELECT * INTO pl
  FROM public.tuition_installment_plans
  WHERE id = p_plan
    AND status IN ('active','superseded')
    AND academic_year = e.academic_year
    AND effective_from IS NOT NULL
    AND effective_from <= e.enrollment_start_date
    AND (effective_to IS NULL OR effective_to >= e.enrollment_start_date)
  FOR SHARE;

  IF e.id IS NULL OR s.id IS NULL OR pl.id IS NULL
     OR s.id IS DISTINCT FROM p_schedule OR s.approval_reference IS NULL OR s.approved_by IS NULL OR s.approved_at IS NULL
     OR s.currency_policy_setting_id IS NULL
     OR pl.approval_reference IS NULL OR pl.approved_by IS NULL OR pl.approved_at IS NULL
     OR pl.created_by = pl.approved_by
     OR EXISTS (
       SELECT 1
       FROM public.tuition_installment_plans newer
       WHERE newer.series_id = pl.series_id
         AND newer.version_no > pl.version_no
         AND newer.status IN ('active','superseded')
         AND newer.approved_by IS NOT NULL
         AND newer.approved_at IS NOT NULL
         AND newer.approval_reference IS NOT NULL
         AND newer.effective_from <= e.enrollment_start_date
     )
     OR s.academic_year <> e.academic_year
     OR lower(s.faculty_name) <> lower(e.faculty_name)
     OR lower(s.department_name) <> lower(e.department_name)
     OR s.study_level <> e.study_level
     OR s.study_mode <> e.study_mode
     OR e.enrollment_start_date < s.effective_from
     OR (s.effective_to IS NOT NULL AND e.enrollment_start_date > s.effective_to) THEN
    RAISE EXCEPTION 'An independently approved fee schedule and the latest effective installment plan version must match the enrollment and its effective period.'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM public.student_tuition_accounts WHERE enrollment_id = e.id) THEN
    RAISE EXCEPTION 'Tuition already assessed for this enrollment' USING ERRCODE = '23505';
  END IF;
  IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id = pl.id)
       IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Plan percentages must total 100' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.student_tuition_accounts(
    student_id, enrollment_id, fee_schedule_id, plan_id,
    academic_year, annual_fee, currency, currency_policy_setting_id, assessed_by
  )
  VALUES (p_student, e.id, s.id, pl.id, e.academic_year, s.annual_fee, s.currency, s.currency_policy_setting_id, auth.uid())
  RETURNING id INTO v_id;

  WITH plan_lines AS (
    SELECT l.*, row_number() OVER (ORDER BY l.sequence_no) rn, count(*) OVER () line_count
    FROM public.tuition_installment_plan_lines l
    WHERE l.plan_id = pl.id
  ), amounts AS (
    SELECT sequence_no, label, due_date,
      CASE WHEN rn = line_count THEN s.annual_fee - coalesce(
        sum(round(s.annual_fee * percentage / 100, 2))
          OVER (ORDER BY sequence_no ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0
      )
      ELSE round(s.annual_fee * percentage / 100, 2) END amount
    FROM plan_lines
  )
  INSERT INTO public.tuition_installments(account_id, sequence_no, label, due_date, original_amount, currency)
  SELECT v_id, sequence_no, label, due_date, amount, s.currency
  FROM amounts
  ORDER BY sequence_no;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_ASSESSED', 'tuition', 'student_tuition_accounts', v_id,
    'Student tuition assessed using an approved immutable installment plan version',
    jsonb_build_object(
      'student_id', p_student,
      'academic_year', e.academic_year,
      'fee_schedule_id', s.id,
      'fee_schedule_version', s.version,
      'fee_schedule_approval_reference', s.approval_reference,
      'currency_policy_setting_id', s.currency_policy_setting_id,
      'installment_plan_id', pl.id,
      'installment_plan_series_id', pl.series_id,
      'installment_plan_version_no', pl.version_no,
      'installment_plan_supersedes_plan_id', pl.supersedes_plan_id,
      'installment_plan_effective_from', pl.effective_from,
      'installment_plan_effective_to', pl.effective_to,
      'installment_plan_approval_reference', pl.approval_reference,
      'annual_fee', s.annual_fee::text,
      'currency', s.currency
    )
  );
  RETURN v_id;
END;
$function$;
