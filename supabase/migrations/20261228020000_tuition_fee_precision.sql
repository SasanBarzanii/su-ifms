-- Reject unsupported annual-fee precision at the authorized RPC boundary.
-- Preserve the signature, permission grants, policy checks, version lock and audit history.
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
  -- Validate the input before coercion into numeric(18,2) can round it.
  IF p_fee IS NULL OR p_fee <= 0 OR p_fee > 9999999999999999.99
     OR pg_catalog.scale(p_fee) > 2 THEN
    RAISE EXCEPTION 'Annual fee must be a positive amount with at most 16 integral digits and two decimal places.'
      USING ERRCODE = '22023';
  END IF;
  IF p_year !~ '^[0-9]{4}-[0-9]{4}$'
     OR substring(p_year, 6, 4)::integer <> substring(p_year, 1, 4)::integer + 1
     OR length(btrim(p_faculty)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_department)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_level)) NOT BETWEEN 1 AND 60
     OR p_mode IS NULL OR char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60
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
    lower(btrim(p_department)), btrim(p_level), btrim(p_mode)), 0);
  PERFORM pg_catalog.pg_advisory_xact_lock(v_lock_key);

  SELECT COALESCE(max(version), 0) + 1 INTO v_version
  FROM public.tuition_fee_schedules
  WHERE academic_year = p_year
    AND lower(faculty_name) = lower(btrim(p_faculty))
    AND lower(department_name) = lower(btrim(p_department))
    AND study_level = btrim(p_level)
    AND study_mode = btrim(p_mode);

  INSERT INTO public.tuition_fee_schedules(
    academic_year, faculty_name, department_name, study_level, study_mode,
    annual_fee, currency, currency_policy_setting_id, effective_from, effective_to,
    source_reference, version, created_by
  )
  VALUES (
    p_year, btrim(p_faculty), btrim(p_department), btrim(p_level), btrim(p_mode),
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
      'study_mode', btrim(p_mode),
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
