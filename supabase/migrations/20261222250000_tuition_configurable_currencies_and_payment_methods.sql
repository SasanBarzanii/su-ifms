-- Tuition currencies and payment methods are institution-configured, effective-dated
-- options. Existing financial records are preserved; no values are backfilled.

ALTER TABLE public.tuition_fee_schedules
  ADD COLUMN currency_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;
ALTER TABLE public.student_tuition_accounts
  ADD COLUMN currency_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;
ALTER TABLE public.tuition_payments
  ADD COLUMN currency_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
  ADD COLUMN payment_method_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;

-- Currency and payment-method values must come from approved institutional policy,
-- not permanent software-level CHECK lists.
ALTER TABLE public.tuition_fee_schedules
  DROP CONSTRAINT IF EXISTS tuition_fee_schedules_currency_check;
ALTER TABLE public.student_tuition_accounts
  DROP CONSTRAINT IF EXISTS student_tuition_accounts_currency_check;
ALTER TABLE public.tuition_installments
  DROP CONSTRAINT IF EXISTS tuition_installments_currency_check;
ALTER TABLE public.tuition_adjustments
  DROP CONSTRAINT IF EXISTS tuition_adjustments_currency_check;
ALTER TABLE public.tuition_payments
  DROP CONSTRAINT IF EXISTS tuition_payments_currency_check,
  DROP CONSTRAINT IF EXISTS tuition_payments_payment_method_check;

CREATE INDEX tuition_fee_schedule_currency_policy_idx
  ON public.tuition_fee_schedules(currency_policy_setting_id);
CREATE INDEX tuition_accounts_currency_policy_idx
  ON public.student_tuition_accounts(currency_policy_setting_id);
CREATE INDEX tuition_payments_policy_provenance_idx
  ON public.tuition_payments(payment_method_policy_setting_id, currency_policy_setting_id);

CREATE OR REPLACE FUNCTION private.tuition_policy_setting_id(p_on_date date)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT s.id
  FROM public.institutional_policy_settings AS s
  WHERE p_on_date IS NOT NULL
    AND s.setting_key = 'tuition.options'
    AND s.status IN ('active', 'superseded')
    AND s.value_type = 'json'
    AND s.effective_from <= p_on_date
    AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    AND jsonb_typeof(s.value_text::jsonb) = 'object'
  ORDER BY s.effective_from DESC, s.version DESC
  LIMIT 1;
$function$;
ALTER FUNCTION private.tuition_policy_setting_id(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_setting_id(date)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.tuition_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT jsonb_build_object('policy_setting_id', s.id, 'version', s.version)
      || s.value_text::jsonb
    FROM public.institutional_policy_settings AS s
    WHERE p_on_date IS NOT NULL
      AND s.setting_key = 'tuition.options'
      AND s.status IN ('active', 'superseded')
      AND s.value_type = 'json'
      AND s.effective_from <= p_on_date
      AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
      AND jsonb_typeof(s.value_text::jsonb) = 'object'
    ORDER BY s.effective_from DESC, s.version DESC
    LIMIT 1
  ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.tuition_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_options(date)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.tuition_policy_option_allowed(
  p_setting_id uuid,
  p_group text,
  p_value text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT p_setting_id IS NOT NULL
    AND p_group IN ('currencies', 'payment_methods')
    AND NULLIF(btrim(p_value), '') IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.institutional_policy_settings AS s
      CROSS JOIN LATERAL jsonb_array_elements(
        CASE
          WHEN s.value_type = 'json'
            AND jsonb_typeof(s.value_text::jsonb) = 'object'
            AND jsonb_typeof(s.value_text::jsonb -> p_group) = 'array'
          THEN s.value_text::jsonb -> p_group
          ELSE '[]'::jsonb
        END
      ) AS options(item)
      WHERE s.id = p_setting_id
        AND s.setting_key = 'tuition.options'
        AND jsonb_typeof(options.item) = 'object'
        AND options.item ->> 'value' = p_value
    );
$function$;
ALTER FUNCTION private.tuition_policy_option_allowed(uuid, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_option_allowed(uuid, text, text)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.tuition_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'view') THEN
    RAISE EXCEPTION 'Tuition policy access is not authorized.' USING ERRCODE = '42501';
  END IF;
  IF p_on_date IS NULL THEN
    RAISE EXCEPTION 'A policy date is required.' USING ERRCODE = '22023';
  END IF;
  RETURN private.tuition_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.tuition_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.tuition_policy_options(date)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.tuition_policy_options(date) TO authenticated;

CREATE OR REPLACE FUNCTION private.validate_tuition_policy_activation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_options jsonb;
  v_group text;
  v_item jsonb;
  v_value text;
  v_count integer;
  v_distinct_count integer;
BEGIN
  IF NEW.setting_key <> 'tuition.options' OR NEW.status <> 'active' THEN
    RETURN NEW;
  END IF;

  IF NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
    RAISE EXCEPTION 'Tuition options must be a configured JSON object before activation.'
      USING ERRCODE = '23514';
  END IF;

  v_options := NEW.value_text::jsonb;
  IF jsonb_typeof(v_options) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Tuition options must be a JSON object before activation.'
      USING ERRCODE = '23514';
  END IF;

  FOREACH v_group IN ARRAY ARRAY['currencies', 'payment_methods']
  LOOP
    IF jsonb_typeof(v_options -> v_group) IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'Tuition % options must be a JSON array before activation.', v_group
        USING ERRCODE = '23514';
    END IF;
    IF jsonb_array_length(v_options -> v_group) = 0 THEN
      RAISE EXCEPTION 'Configure at least one approved Tuition % option before activation.', v_group
        USING ERRCODE = '23514';
    END IF;

    v_count := 0;
    v_distinct_count := 0;
    FOR v_item IN SELECT value FROM jsonb_array_elements(v_options -> v_group)
    LOOP
      v_count := v_count + 1;
      IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
         OR jsonb_typeof(v_item -> 'value') IS DISTINCT FROM 'string' THEN
        RAISE EXCEPTION 'Each Tuition % option requires a string value.', v_group
          USING ERRCODE = '23514';
      END IF;

      v_value := v_item ->> 'value';
      IF v_group = 'currencies' THEN
        IF v_value !~ '^[A-Z]{3}$' THEN
          RAISE EXCEPTION 'Each Tuition currency must use a three-letter uppercase code.'
            USING ERRCODE = '23514';
        END IF;
      ELSIF v_value !~ '^[a-z][a-z0-9_-]{0,63}$' THEN
        RAISE EXCEPTION 'Each Tuition payment method must use a lowercase identifier.'
          USING ERRCODE = '23514';
      END IF;

      IF (v_item ? 'label' AND (jsonb_typeof(v_item -> 'label') <> 'string'
          OR length(v_item ->> 'label') > 120))
         OR (v_item ? 'label_en' AND (jsonb_typeof(v_item -> 'label_en') <> 'string'
          OR length(v_item ->> 'label_en') > 120))
         OR (v_item ? 'label_ku' AND (jsonb_typeof(v_item -> 'label_ku') <> 'string'
          OR length(v_item ->> 'label_ku') > 120))
         OR (v_item ? 'label_ar' AND (jsonb_typeof(v_item -> 'label_ar') <> 'string'
          OR length(v_item ->> 'label_ar') > 120)) THEN
        RAISE EXCEPTION 'Tuition option labels must be text of at most 120 characters.'
          USING ERRCODE = '23514';
      END IF;
    END LOOP;

    SELECT count(DISTINCT item ->> 'value')
    INTO v_distinct_count
    FROM jsonb_array_elements(v_options -> v_group) AS entries(item);
    IF v_count <> v_distinct_count THEN
      RAISE EXCEPTION 'Tuition % option values must be unique.', v_group
        USING ERRCODE = '23514';
    END IF;
  END LOOP;

  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.validate_tuition_policy_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_tuition_policy_activation()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS institutional_policy_validate_tuition_activation
  ON public.institutional_policy_settings;
CREATE TRIGGER institutional_policy_validate_tuition_activation
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW
WHEN (NEW.setting_key = 'tuition.options' AND NEW.status = 'active')
EXECUTE FUNCTION private.validate_tuition_policy_activation();

-- New fee schedules capture the exact approved currency policy version used.
CREATE OR REPLACE FUNCTION public.create_tuition_fee_schedule(
  p_year text,
  p_faculty text,
  p_department text,
  p_level text,
  p_mode text,
  p_fee numeric,
  p_currency text,
  p_effective date,
  p_effective_to date,
  p_source text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
  v_version integer;
  v_lock_key bigint;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'manage_schedules') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_year !~ '^[0-9]{4}-[0-9]{4}$'
     OR substring(p_year, 6, 4)::integer <> substring(p_year, 1, 4)::integer + 1
     OR length(btrim(p_faculty)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_department)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_level)) NOT BETWEEN 1 AND 60
     OR p_mode NOT IN ('morning', 'parallel', 'evening')
     OR p_fee IS NULL OR p_fee <= 0
     OR p_currency IS NULL
     OR p_effective IS NULL
     OR (p_effective_to IS NOT NULL AND p_effective_to < p_effective)
     OR (p_source IS NOT NULL AND length(p_source) > 1000) THEN
    RAISE EXCEPTION 'Invalid fee schedule' USING ERRCODE = '22023';
  END IF;

  v_currency_policy_id := private.tuition_policy_setting_id(p_effective);
  IF v_currency_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_currency_policy_id, 'currencies', p_currency) THEN
    RAISE EXCEPTION 'No effective approved Tuition currency policy permits this currency on the schedule effective date.'
      USING ERRCODE = '22023';
  END IF;

  v_lock_key := pg_catalog.hashtextextended(concat_ws('|', p_year, lower(btrim(p_faculty)),
    lower(btrim(p_department)), btrim(p_level), p_mode), 0);
  PERFORM pg_catalog.pg_advisory_xact_lock(v_lock_key);

  SELECT COALESCE(max(version), 0) + 1 INTO v_version
  FROM public.tuition_fee_schedules
  WHERE academic_year = p_year
    AND lower(faculty_name) = lower(btrim(p_faculty))
    AND lower(department_name) = lower(btrim(p_department))
    AND study_level = btrim(p_level)
    AND study_mode = p_mode;

  INSERT INTO public.tuition_fee_schedules(
    academic_year, faculty_name, department_name, study_level, study_mode,
    annual_fee, currency, currency_policy_setting_id, effective_from, effective_to,
    source_reference, version, created_by
  )
  VALUES (
    p_year, btrim(p_faculty), btrim(p_department), btrim(p_level), p_mode,
    p_fee, p_currency, v_currency_policy_id, p_effective, p_effective_to,
    NULLIF(btrim(p_source), ''), v_version, auth.uid()
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_FEE_SCHEDULE_CREATED', 'tuition', 'tuition_fee_schedules', v_id,
    'Tuition fee schedule created',
    jsonb_build_object(
      'academic_year', p_year,
      'version', v_version,
      'study_mode', p_mode,
      'study_level', btrim(p_level),
      'annual_fee', p_fee::text,
      'currency', p_currency,
      'currency_policy_setting_id', v_currency_policy_id,
      'effective_from', p_effective,
      'effective_to', p_effective_to,
      'source_reference', p_source
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text)
  TO authenticated;

-- Assessment copies the currency policy provenance to the account. Legacy
-- schedules without this evidence are preserved but cannot create new accounts.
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
  WHERE student_id = p_student AND is_current FOR UPDATE;
  SELECT * INTO s FROM public.tuition_fee_schedules
  WHERE id = p_schedule AND status = 'active' FOR SHARE;
  SELECT * INTO pl FROM public.tuition_installment_plans
  WHERE id = p_plan AND status = 'active' AND academic_year = e.academic_year FOR SHARE;

  IF e.id IS NULL OR s.id IS NULL OR pl.id IS NULL
     OR s.approval_reference IS NULL OR s.approved_by IS NULL OR s.approved_at IS NULL
     OR s.currency_policy_setting_id IS NULL
     OR pl.approval_reference IS NULL OR pl.approved_by IS NULL OR pl.approved_at IS NULL
     OR pl.created_by = pl.approved_by
     OR s.academic_year <> e.academic_year
     OR s.faculty_name <> e.faculty_name
     OR s.department_name <> e.department_name
     OR s.study_level <> e.study_level
     OR s.study_mode <> e.study_mode
     OR e.enrollment_start_date < s.effective_from
     OR (s.effective_to IS NOT NULL AND e.enrollment_start_date > s.effective_to) THEN
    RAISE EXCEPTION 'An independently approved active fee schedule and installment plan with configured currency policy must match the enrollment and its effective period.'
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
    academic_year, annual_fee, currency, currency_policy_setting_id, assessed_by
  )
  VALUES (
    p_student, e.id, s.id, pl.id,
    e.academic_year, s.annual_fee, s.currency, s.currency_policy_setting_id, auth.uid()
  )
  RETURNING id INTO v_id;

  WITH plan_lines AS (
    SELECT l.*, row_number() OVER (ORDER BY l.sequence_no) rn, count(*) OVER () line_count
    FROM public.tuition_installment_plan_lines l
    WHERE l.plan_id = pl.id
  ), amounts AS (
    SELECT sequence_no, label, due_date,
      CASE WHEN rn = line_count THEN s.annual_fee - COALESCE(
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
      'currency_policy_setting_id', s.currency_policy_setting_id,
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

-- Each receipt records the exact effective policy version for its payment method.
-- Currency provenance is inherited from the account's assessed fee schedule.
CREATE OR REPLACE FUNCTION public.record_tuition_payment(
  p_installment uuid,
  p_amount numeric,
  p_date date,
  p_method text,
  p_reference text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  i public.tuition_installments%ROWTYPE;
  v_paid numeric;
  v_adjustments numeric;
  v_due numeric;
  v_id uuid;
  v_receipt text;
  v_method_policy_id uuid;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'record_payments') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_date IS NULL
     OR p_method IS NULL OR (p_reference IS NOT NULL AND length(p_reference) > 120) THEN
    RAISE EXCEPTION 'Invalid payment' USING ERRCODE = '22023';
  END IF;

  v_method_policy_id := private.tuition_policy_setting_id(p_date);
  IF v_method_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_method_policy_id, 'payment_methods', p_method) THEN
    RAISE EXCEPTION 'No effective approved Tuition payment-method policy permits this method on the payment date.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO i FROM public.tuition_installments WHERE id = p_installment FOR UPDATE;
  IF i.id IS NULL THEN
    RAISE EXCEPTION 'Installment not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT a.currency_policy_setting_id INTO v_currency_policy_id
  FROM public.student_tuition_accounts AS a
  WHERE a.id = i.account_id;

  SELECT COALESCE(sum(amount), 0) INTO v_paid
  FROM public.tuition_payments WHERE installment_id = i.id;
  SELECT COALESCE(sum(amount), 0) INTO v_adjustments
  FROM public.tuition_adjustments
  WHERE installment_id = i.id AND adjustment_type IN ('discount', 'waiver');
  v_due := i.original_amount - v_paid - v_adjustments;
  IF v_due <= 0 OR p_amount > v_due THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE = '22023';
  END IF;

  v_receipt := 'SU-TU-' || to_char(p_date, 'YYYYMMDD') || '-'
    || lpad(nextval('public.tuition_receipt_number_seq')::text, 8, '0');
  INSERT INTO public.tuition_payments(
    receipt_number, installment_id, amount, currency, payment_date,
    payment_method, reference_number, received_by,
    currency_policy_setting_id, payment_method_policy_setting_id
  )
  VALUES (
    v_receipt, i.id, p_amount, i.currency, p_date,
    p_method, NULLIF(btrim(p_reference), ''), auth.uid(),
    v_currency_policy_id, v_method_policy_id
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_PAYMENT_RECEIVED', 'tuition', 'tuition_payments', v_id,
    'Tuition payment received',
    jsonb_build_object(
      'receipt_number', v_receipt,
      'installment_id', i.id,
      'amount', p_amount::text,
      'currency', i.currency,
      'currency_policy_setting_id', v_currency_policy_id,
      'payment_date', p_date,
      'method', p_method,
      'payment_method_policy_setting_id', v_method_policy_id
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.record_tuition_payment(uuid, numeric, date, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_tuition_payment(uuid, numeric, date, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_tuition_payment(uuid, numeric, date, text, text)
  TO authenticated;
