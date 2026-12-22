CREATE OR REPLACE FUNCTION private.tuition_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    COALESCE((
      SELECT jsonb_build_object('policy_setting_id', s.id, 'version', s.version)
        || s.value_text::jsonb
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.options'
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb)
    ||
    COALESCE((
      SELECT jsonb_build_object(
        'adjustment_policy_setting_id', s.id,
        'adjustment_policy_version', s.version,
        'adjustment_types', s.value_text::jsonb -> 'adjustment_types',
        'calculation_types', s.value_text::jsonb -> 'calculation_types',
        'require_policy_reference', s.value_text::jsonb -> 'require_policy_reference'
      )
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.adjustments'
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.tuition_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
