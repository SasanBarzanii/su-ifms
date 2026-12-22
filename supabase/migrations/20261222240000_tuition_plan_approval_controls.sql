-- Tuition fee schedule maker/checker separation and independent installment-plan approval.
-- Existing active plans are preserved as legacy records; they are not assigned
-- invented approvers. They are excluded from new assessments until reviewed.

INSERT INTO public.permissions(module, action, description)
VALUES ('tuition', 'approve_plans', 'Approve and activate installment plans independently of plan creation')
ON CONFLICT (module, action) DO NOTHING;

ALTER TABLE public.tuition_installment_plans
  ADD COLUMN approval_reference varchar(120),
  ADD COLUMN approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN approved_at timestamptz;

CREATE INDEX tuition_installment_plan_approval_idx
  ON public.tuition_installment_plans(status, approved_at DESC, academic_year);

-- Enforce maker/checker for fee schedules. The existing permission boundary
-- remains unchanged; a creator who also has approval permission cannot approve
-- their own fee schedule.
CREATE OR REPLACE FUNCTION public.activate_tuition_fee_schedule(p_id uuid, p_approval_reference text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v public.tuition_fee_schedules%ROWTYPE;
  v_previous public.tuition_fee_schedules%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'approve_schedules') THEN
    RAISE EXCEPTION 'Fee schedule approval permission required' USING ERRCODE = '42501';
  END IF;
  IF p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'A valid approval reference is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v
  FROM public.tuition_fee_schedules
  WHERE id = p_id AND status = 'draft'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Draft fee schedule not found' USING ERRCODE = 'P0002';
  END IF;
  IF v.created_by = auth.uid() THEN
    RAISE EXCEPTION 'The fee schedule creator cannot approve the same schedule.' USING ERRCODE = '42501';
  END IF;
  IF v.effective_to IS NOT NULL AND v.effective_to < v.effective_from THEN
    RAISE EXCEPTION 'Invalid fee schedule effective period' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_previous
  FROM public.tuition_fee_schedules
  WHERE academic_year = v.academic_year
    AND lower(faculty_name) = lower(v.faculty_name)
    AND lower(department_name) = lower(v.department_name)
    AND study_level = v.study_level
    AND study_mode = v.study_mode
    AND status = 'active'
  FOR UPDATE;

  UPDATE public.tuition_fee_schedules
  SET status = 'superseded'
  WHERE academic_year = v.academic_year
    AND lower(faculty_name) = lower(v.faculty_name)
    AND lower(department_name) = lower(v.department_name)
    AND study_level = v.study_level
    AND study_mode = v.study_mode
    AND status = 'active';

  UPDATE public.tuition_fee_schedules
  SET status = 'active',
      approval_reference = btrim(p_approval_reference),
      approved_by = auth.uid(),
      approved_at = pg_catalog.now()
  WHERE id = p_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, old_values, new_values)
  VALUES (
    auth.uid(), 'TUITION_FEE_SCHEDULE_APPROVED', 'tuition', 'tuition_fee_schedules', p_id,
    'Versioned tuition fee schedule approved and activated',
    CASE WHEN v_previous.id IS NULL THEN NULL ELSE jsonb_build_object(
      'previous_schedule_id', v_previous.id,
      'previous_version', v_previous.version,
      'previous_annual_fee', v_previous.annual_fee::text,
      'previous_currency', v_previous.currency
    ) END,
    jsonb_build_object(
      'academic_year', v.academic_year,
      'version', v.version,
      'annual_fee', v.annual_fee::text,
      'currency', v.currency,
      'study_level', v.study_level,
      'study_mode', v.study_mode,
      'effective_from', v.effective_from,
      'effective_to', v.effective_to,
      'approval_reference', btrim(p_approval_reference)
    )
  );
END;
$function$;
ALTER FUNCTION public.activate_tuition_fee_schedule(uuid, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.activate_tuition_fee_schedule(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.activate_tuition_fee_schedule(uuid, text) TO authenticated;

-- Remove the old plan activation signature. All future activations require a
-- separate permission, a different approver, and an approval reference.
REVOKE ALL ON FUNCTION public.activate_tuition_installment_plan(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.activate_tuition_installment_plan(
  p_id uuid,
  p_approval_reference text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_plan public.tuition_installment_plans%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'approve_plans') THEN
    RAISE EXCEPTION 'Installment plan approval permission required' USING ERRCODE = '42501';
  END IF;
  IF p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'A valid installment plan approval reference is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_plan
  FROM public.tuition_installment_plans
  WHERE id = p_id AND status = 'draft'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Draft installment plan not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_plan.created_by = auth.uid() THEN
    RAISE EXCEPTION 'The installment plan creator cannot approve the same plan.' USING ERRCODE = '42501';
  END IF;
  IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id = p_id) IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Installment plan percentages must total 100.' USING ERRCODE = '22023';
  END IF;

  UPDATE public.tuition_installment_plans
  SET status = 'active',
      approval_reference = btrim(p_approval_reference),
      approved_by = auth.uid(),
      approved_at = pg_catalog.now()
  WHERE id = p_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_INSTALLMENT_PLAN_APPROVED', 'tuition',
    'tuition_installment_plans', p_id,
    'Tuition installment plan approved and activated',
    jsonb_build_object(
      'name', v_plan.name,
      'academic_year', v_plan.academic_year,
      'approval_reference', btrim(p_approval_reference)
    )
  );
END;
$function$;
ALTER FUNCTION public.activate_tuition_installment_plan(uuid, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.activate_tuition_installment_plan(uuid, text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.activate_tuition_installment_plan(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION private.validate_tuition_installment_plan_activation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NEW.status = 'active' AND OLD.status IS DISTINCT FROM 'active' THEN
    IF NEW.approved_by IS NULL
       OR NEW.approved_at IS NULL
       OR NULLIF(btrim(NEW.approval_reference), '') IS NULL
       OR NEW.created_by = NEW.approved_by THEN
      RAISE EXCEPTION 'An installment plan requires independent approval before activation.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.validate_tuition_installment_plan_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_tuition_installment_plan_activation()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS tuition_installment_plan_approval_guard
  ON public.tuition_installment_plans;
CREATE TRIGGER tuition_installment_plan_approval_guard
BEFORE UPDATE OF status ON public.tuition_installment_plans
FOR EACH ROW
EXECUTE FUNCTION private.validate_tuition_installment_plan_activation();

-- New assessments require a plan with retained independent approval evidence.
-- Previously assessed accounts are untouched; legacy active plans without
-- approval metadata remain visible but cannot be used for new assessments.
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
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'create_accounts') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO e FROM public.student_enrollments
  WHERE student_id = p_student AND is_current
  FOR UPDATE;
  SELECT * INTO s FROM public.tuition_fee_schedules
  WHERE id = p_schedule AND status = 'active'
  FOR SHARE;
  SELECT * INTO pl FROM public.tuition_installment_plans
  WHERE id = p_plan AND status = 'active' AND academic_year = e.academic_year
  FOR SHARE;

  IF e.id IS NULL OR s.id IS NULL OR pl.id IS NULL
     OR s.approval_reference IS NULL OR s.approved_by IS NULL OR s.approved_at IS NULL
     OR pl.approval_reference IS NULL OR pl.approved_by IS NULL OR pl.approved_at IS NULL
     OR pl.created_by = pl.approved_by
     OR s.academic_year <> e.academic_year
     OR s.faculty_name <> e.faculty_name
     OR s.department_name <> e.department_name
     OR s.study_level <> e.study_level
     OR s.study_mode <> e.study_mode
     OR e.enrollment_start_date < s.effective_from
     OR (s.effective_to IS NOT NULL AND e.enrollment_start_date > s.effective_to) THEN
    RAISE EXCEPTION 'An independently approved active fee schedule and installment plan must match the enrollment and its effective period.'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM public.student_tuition_accounts WHERE enrollment_id = e.id) THEN
    RAISE EXCEPTION 'Tuition already assessed for this enrollment' USING ERRCODE = '23505';
  END IF;
  IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id = pl.id) IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Plan percentages must total 100' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.student_tuition_accounts(
    student_id, enrollment_id, fee_schedule_id, plan_id,
    academic_year, annual_fee, currency, assessed_by
  )
  VALUES (p_student, e.id, s.id, pl.id, e.academic_year, s.annual_fee, s.currency, auth.uid())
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
  FROM amounts ORDER BY sequence_no;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_ASSESSED', 'tuition', 'student_tuition_accounts', v_id,
    'Student tuition assessed',
    jsonb_build_object(
      'student_id', p_student,
      'academic_year', e.academic_year,
      'fee_schedule_id', s.id,
      'fee_schedule_version', s.version,
      'fee_schedule_approval_reference', s.approval_reference,
      'installment_plan_id', pl.id,
      'installment_plan_approval_reference', pl.approval_reference,
      'annual_fee', s.annual_fee::text,
      'currency', s.currency
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.assess_student_tuition(uuid, uuid, uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.assess_student_tuition(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assess_student_tuition(uuid, uuid, uuid) TO authenticated;
