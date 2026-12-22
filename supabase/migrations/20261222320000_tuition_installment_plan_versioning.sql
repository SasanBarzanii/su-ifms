-- Tuition installment plans are immutable versions in an effective-dated series.
-- Existing rows receive their own version-1 series IDs; no policy dates are inferred.
ALTER TABLE public.tuition_installment_plans
  ADD COLUMN series_id uuid NOT NULL DEFAULT gen_random_uuid(),
  ADD COLUMN version_no integer NOT NULL DEFAULT 1,
  ADD COLUMN supersedes_plan_id uuid REFERENCES public.tuition_installment_plans(id) ON DELETE RESTRICT,
  ADD COLUMN effective_from date,
  ADD COLUMN effective_to date,
  ADD CONSTRAINT tuition_installment_plans_version_no_check CHECK (version_no >= 1),
  ADD CONSTRAINT tuition_installment_plans_effective_period_check
    CHECK (
      (effective_from IS NOT NULL OR effective_to IS NULL)
      AND (effective_to IS NULL OR effective_to >= effective_from)
    ),
  ADD CONSTRAINT tuition_installment_plans_series_version_unique UNIQUE (series_id, version_no);

ALTER TABLE public.tuition_installment_plans
  DROP CONSTRAINT tuition_installment_plans_status_check,
  ADD CONSTRAINT tuition_installment_plans_status_check
    CHECK (status = ANY (ARRAY['draft'::text,'active'::text,'superseded'::text,'withdrawn'::text]));

CREATE UNIQUE INDEX tuition_installment_plans_successor_unique_idx
  ON public.tuition_installment_plans(supersedes_plan_id)
  WHERE supersedes_plan_id IS NOT NULL AND status <> 'withdrawn';
CREATE INDEX tuition_installment_plans_series_effective_idx
  ON public.tuition_installment_plans(series_id, effective_from, version_no DESC);
CREATE INDEX tuition_installment_plans_effective_year_idx
  ON public.tuition_installment_plans(academic_year, status, effective_from);

-- Version-defining fields on approved plans are immutable. A successor approval
-- may change only the predecessor's status from active to superseded.
CREATE OR REPLACE FUNCTION private.guard_tuition_installment_plan_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF OLD.status IN ('active','superseded','withdrawn') THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.name IS DISTINCT FROM OLD.name
       OR NEW.academic_year IS DISTINCT FROM OLD.academic_year
       OR NEW.source_reference IS DISTINCT FROM OLD.source_reference
       OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.approval_reference IS DISTINCT FROM OLD.approval_reference
       OR NEW.approved_by IS DISTINCT FROM OLD.approved_by
       OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
       OR NEW.series_id IS DISTINCT FROM OLD.series_id
       OR NEW.version_no IS DISTINCT FROM OLD.version_no
       OR NEW.supersedes_plan_id IS DISTINCT FROM OLD.supersedes_plan_id
       OR NEW.effective_from IS DISTINCT FROM OLD.effective_from
       OR NEW.effective_to IS DISTINCT FROM OLD.effective_to THEN
      RAISE EXCEPTION 'Tuition installment plan versions are immutable; create a new version instead.'
        USING ERRCODE = '23514';
    END IF;
    IF OLD.status = 'active' AND NEW.status <> 'superseded' THEN
      RAISE EXCEPTION 'An approved Tuition installment plan can only become superseded by an approved successor.'
        USING ERRCODE = '23514';
    ELSIF OLD.status IN ('superseded','withdrawn') AND NEW.status <> OLD.status THEN
      RAISE EXCEPTION 'A superseded or withdrawn Tuition installment plan version cannot be reactivated or changed.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.guard_tuition_installment_plan_immutability() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_tuition_installment_plan_immutability()
  FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS tuition_installment_plan_immutability_guard
  ON public.tuition_installment_plans;
CREATE TRIGGER tuition_installment_plan_immutability_guard
BEFORE UPDATE ON public.tuition_installment_plans
FOR EACH ROW
EXECUTE FUNCTION private.guard_tuition_installment_plan_immutability();

-- Approved plan lines cannot be inserted, changed, or deleted. Revisions get
-- their own new plan row and their own line rows.
CREATE OR REPLACE FUNCTION private.guard_tuition_installment_plan_line_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_status text;
BEGIN
  IF TG_OP IN ('UPDATE','DELETE') THEN
    SELECT status INTO v_status
    FROM public.tuition_installment_plans
    WHERE id = OLD.plan_id;
    IF v_status IS DISTINCT FROM 'draft' THEN
      RAISE EXCEPTION 'Installment lines can only be changed while their plan is a draft.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  IF TG_OP IN ('INSERT','UPDATE') THEN
    SELECT status INTO v_status
    FROM public.tuition_installment_plans
    WHERE id = NEW.plan_id;
    IF v_status IS DISTINCT FROM 'draft' THEN
      RAISE EXCEPTION 'Installment lines can only be changed while their plan is a draft.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.guard_tuition_installment_plan_line_immutability() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_tuition_installment_plan_line_immutability()
  FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS tuition_installment_plan_line_immutability_guard
  ON public.tuition_installment_plan_lines;
CREATE TRIGGER tuition_installment_plan_line_immutability_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.tuition_installment_plan_lines
FOR EACH ROW
EXECUTE FUNCTION private.guard_tuition_installment_plan_line_immutability();

-- New plans require an explicit effective date. A revision copies the series
-- identity and increments the version; the predecessor remains unchanged.
CREATE OR REPLACE FUNCTION public.create_tuition_installment_plan_version(
  p_name text,
  p_year text,
  p_source text,
  p_lines jsonb,
  p_effective_from date,
  p_effective_to date,
  p_revision_of_plan_id uuid DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
  v_series_id uuid;
  v_version_no integer;
  v_previous public.tuition_installment_plans%ROWTYPE;
  v_total numeric;
  v_count integer;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_effective_from IS NULL
     OR (p_effective_to IS NOT NULL AND p_effective_to < p_effective_from) THEN
    RAISE EXCEPTION 'A valid effective period is required for a new plan version.'
      USING ERRCODE = '22023';
  END IF;
  IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array'
     OR jsonb_array_length(p_lines) NOT BETWEEN 1 AND 24 THEN
    RAISE EXCEPTION 'Installment lines required.' USING ERRCODE = '22023';
  END IF;
  SELECT sum((x->>'percentage')::numeric), count(*)
    INTO v_total, v_count
  FROM jsonb_array_elements(p_lines) AS x;
  IF v_total IS DISTINCT FROM 100::numeric
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(p_lines) AS x
       WHERE (x->>'percentage')::numeric <= 0
          OR NULLIF(btrim(x->>'due_date'),'') IS NULL
          OR NULLIF(btrim(x->>'label'),'') IS NULL
          OR length(btrim(x->>'label')) NOT BETWEEN 1 AND 120
     ) THEN
    RAISE EXCEPTION 'Installment percentages must total 100 and each line needs a date and label.'
      USING ERRCODE = '22023';
  END IF;

  IF p_revision_of_plan_id IS NULL THEN
    IF length(btrim(coalesce(p_name,''))) NOT BETWEEN 1 AND 120
       OR p_year !~ '^[0-9]{4}-[0-9]{4}$'
       OR substring(p_year,6,4)::integer <> substring(p_year,1,4)::integer + 1 THEN
      RAISE EXCEPTION 'Invalid installment plan name or academic year.'
        USING ERRCODE = '22023';
    END IF;
    v_series_id := gen_random_uuid();
    v_version_no := 1;
  ELSE
    SELECT * INTO v_previous
    FROM public.tuition_installment_plans
    WHERE id = p_revision_of_plan_id
      AND status = 'active'
      AND approved_by IS NOT NULL
      AND approved_at IS NOT NULL
      AND NULLIF(btrim(approval_reference),'') IS NOT NULL
      AND created_by <> approved_by
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Only the latest independently approved active plan can be revised.'
        USING ERRCODE = '22023';
    END IF;
    IF p_name IS DISTINCT FROM v_previous.name
       OR p_year IS DISTINCT FROM v_previous.academic_year THEN
      RAISE EXCEPTION 'A plan revision must retain its plan name and academic year.'
        USING ERRCODE = '22023';
    END IF;
    IF v_previous.effective_from IS NOT NULL
       AND p_effective_from < v_previous.effective_from THEN
      RAISE EXCEPTION 'A plan revision cannot begin before its predecessor version.'
        USING ERRCODE = '22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.tuition_installment_plans p
      WHERE p.series_id = v_previous.series_id
        AND p.version_no > v_previous.version_no
        AND p.status <> 'withdrawn'
    ) THEN
      RAISE EXCEPTION 'A newer or pending plan version already exists in this series.'
        USING ERRCODE = '23505';
    END IF;
    v_series_id := v_previous.series_id;
    SELECT coalesce(max(version_no),v_previous.version_no) + 1
      INTO v_version_no
    FROM public.tuition_installment_plans
    WHERE series_id = v_previous.series_id;
  END IF;

  INSERT INTO public.tuition_installment_plans(
    name, academic_year, status, source_reference, created_by,
    series_id, version_no, supersedes_plan_id, effective_from, effective_to
  )
  VALUES (
    btrim(p_name), p_year, 'draft', NULLIF(btrim(p_source),''), auth.uid(),
    v_series_id, v_version_no, p_revision_of_plan_id, p_effective_from, p_effective_to
  )
  RETURNING id INTO v_id;

  INSERT INTO public.tuition_installment_plan_lines(
    plan_id, sequence_no, percentage, due_date, label
  )
  SELECT
    v_id,
    row_number() OVER (ORDER BY ordinality),
    (x->>'percentage')::numeric,
    (x->>'due_date')::date,
    btrim(x->>'label')
  FROM jsonb_array_elements(p_lines) WITH ORDINALITY AS j(x, ordinality);

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_INSTALLMENT_PLAN_VERSION_CREATED', 'tuition',
    'tuition_installment_plans', v_id,
    'Tuition installment plan version saved as draft',
    jsonb_build_object(
      'series_id', v_series_id,
      'version_no', v_version_no,
      'supersedes_plan_id', p_revision_of_plan_id,
      'effective_from', p_effective_from,
      'effective_to', p_effective_to,
      'academic_year', p_year
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.create_tuition_installment_plan_version(text,text,text,jsonb,date,date,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_tuition_installment_plan_version(text,text,text,jsonb,date,date,uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_tuition_installment_plan_version(text,text,text,jsonb,date,date,uuid)
  TO authenticated;
REVOKE ALL ON FUNCTION public.create_tuition_installment_plan(text,text,text,jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

-- Approval activates the new version and supersedes only its immediate
-- predecessor. Existing student accounts continue to reference their
-- original immutable plan ID and installment lines.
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
  v_previous public.tuition_installment_plans%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_plans') THEN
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
    RAISE EXCEPTION 'The installment plan creator cannot approve the same plan.'
      USING ERRCODE = '42501';
  END IF;
  IF v_plan.effective_from IS NULL
     OR (v_plan.effective_to IS NOT NULL AND v_plan.effective_to < v_plan.effective_from) THEN
    RAISE EXCEPTION 'A valid effective period is required before approval.'
      USING ERRCODE = '22023';
  END IF;
  IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id = p_id)
       IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Installment plan percentages must total 100.'
      USING ERRCODE = '22023';
  END IF;

  IF v_plan.supersedes_plan_id IS NULL THEN
    IF v_plan.version_no <> 1 OR EXISTS (
      SELECT 1 FROM public.tuition_installment_plans p
      WHERE p.series_id = v_plan.series_id
        AND p.id <> v_plan.id
        AND p.status <> 'withdrawn'
    ) THEN
      RAISE EXCEPTION 'A new plan series must begin with version 1.'
        USING ERRCODE = '23505';
    END IF;
  ELSE
    SELECT * INTO v_previous
    FROM public.tuition_installment_plans
    WHERE id = v_plan.supersedes_plan_id
    FOR UPDATE;
    IF NOT FOUND
       OR v_previous.status <> 'active'
       OR v_previous.series_id <> v_plan.series_id
       OR v_previous.version_no >= v_plan.version_no
       OR v_previous.approved_by IS NULL
       OR v_previous.approved_at IS NULL
       OR v_previous.created_by = v_previous.approved_by
       OR (v_previous.effective_from IS NOT NULL AND v_plan.effective_from < v_previous.effective_from) THEN
      RAISE EXCEPTION 'The predecessor plan is no longer the latest approved version.'
        USING ERRCODE = '22023';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.tuition_installment_plans p
      WHERE p.series_id = v_plan.series_id
        AND p.version_no > v_previous.version_no
        AND p.id <> v_plan.id
        AND p.status <> 'withdrawn'
    ) THEN
      RAISE EXCEPTION 'A newer or pending plan version already exists in this series.'
        USING ERRCODE = '23505';
    END IF;

    UPDATE public.tuition_installment_plans
    SET status = 'superseded'
    WHERE id = v_previous.id;

    INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
    VALUES (
      auth.uid(), 'TUITION_INSTALLMENT_PLAN_SUPERSEDED', 'tuition',
      'tuition_installment_plans', v_previous.id,
      'Approved Tuition plan version superseded by a new version',
      jsonb_build_object(
        'superseded_by_plan_id', v_plan.id,
        'superseded_by_version_no', v_plan.version_no,
        'series_id', v_plan.series_id
      )
    );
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
    'Tuition installment plan version approved and activated',
    jsonb_build_object(
      'name', v_plan.name,
      'academic_year', v_plan.academic_year,
      'series_id', v_plan.series_id,
      'version_no', v_plan.version_no,
      'supersedes_plan_id', v_plan.supersedes_plan_id,
      'effective_from', v_plan.effective_from,
      'effective_to', v_plan.effective_to,
      'approval_reference', btrim(p_approval_reference)
    )
  );
END;
$function$;
ALTER FUNCTION public.activate_tuition_installment_plan(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.activate_tuition_installment_plan(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.activate_tuition_installment_plan(uuid,text)
  TO authenticated;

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
       OR NULLIF(btrim(NEW.approval_reference),'') IS NULL
       OR NEW.created_by = NEW.approved_by
       OR NEW.effective_from IS NULL
       OR (NEW.effective_to IS NOT NULL AND NEW.effective_to < NEW.effective_from) THEN
      RAISE EXCEPTION 'A Tuition plan version requires an effective period and independent approval before activation.'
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

-- A selected plan must be the latest approved version effective on the
-- enrollment's start date. Superseded versions remain valid only before the
-- next approved version starts; expired versions never silently reactivate.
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
  WHERE id = p_schedule AND status = 'active'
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
     OR s.approval_reference IS NULL OR s.approved_by IS NULL OR s.approved_at IS NULL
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
     OR s.faculty_name <> e.faculty_name
     OR s.department_name <> e.department_name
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
ALTER FUNCTION public.assess_student_tuition(uuid,uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.assess_student_tuition(uuid,uuid,uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assess_student_tuition(uuid,uuid,uuid)
  TO authenticated;
