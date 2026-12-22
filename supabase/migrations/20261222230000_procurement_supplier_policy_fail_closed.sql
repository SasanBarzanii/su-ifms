-- Procurement supplier requirements must never fail open.
-- Missing policy/flags now block supplier creation; authorized policy approvers
-- must explicitly configure each requirement as true or false before activation.

CREATE OR REPLACE FUNCTION private.procurement_supplier_requirements_met(
  p_email text,
  p_phone text,
  p_address text,
  p_tax_id text,
  p_on_date date
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_options jsonb;
  v_requirements jsonb;
BEGIN
  IF p_on_date IS NULL THEN
    RETURN false;
  END IF;

  v_options := private.procurement_policy_options(p_on_date);
  IF jsonb_typeof(v_options) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;

  v_requirements := v_options -> 'supplier_requirements';
  IF jsonb_typeof(v_requirements) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;

  -- Every consumed requirement must be explicitly boolean. A missing, null,
  -- or malformed flag is not equivalent to "not required".
  IF jsonb_typeof(v_requirements -> 'require_email') IS DISTINCT FROM 'boolean'
     OR jsonb_typeof(v_requirements -> 'require_phone') IS DISTINCT FROM 'boolean'
     OR jsonb_typeof(v_requirements -> 'require_address') IS DISTINCT FROM 'boolean'
     OR jsonb_typeof(v_requirements -> 'require_tax_id') IS DISTINCT FROM 'boolean' THEN
    RETURN false;
  END IF;

  RETURN (
    (v_requirements ->> 'require_email' = 'false' OR NULLIF(btrim(p_email), '') IS NOT NULL)
    AND (v_requirements ->> 'require_phone' = 'false' OR NULLIF(btrim(p_phone), '') IS NOT NULL)
    AND (v_requirements ->> 'require_address' = 'false' OR NULLIF(btrim(p_address), '') IS NOT NULL)
    AND (v_requirements ->> 'require_tax_id' = 'false' OR NULLIF(btrim(p_tax_id), '') IS NOT NULL)
  );
END;
$function$;

ALTER FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date)
  TO authenticated;

CREATE OR REPLACE FUNCTION private.validate_procurement_policy_activation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_options jsonb;
  v_requirements jsonb;
  v_flag text;
BEGIN
  IF NEW.setting_key <> 'procurement.options' OR NEW.status <> 'active' THEN
    RETURN NEW;
  END IF;

  IF NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
    RAISE EXCEPTION 'Procurement options must be a configured JSON object before activation.'
      USING ERRCODE = '23514';
  END IF;

  v_options := NEW.value_text::jsonb;
  IF jsonb_typeof(v_options) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Procurement options must be a JSON object before activation.'
      USING ERRCODE = '23514';
  END IF;

  v_requirements := v_options -> 'supplier_requirements';
  IF jsonb_typeof(v_requirements) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Configure supplier requirements before activating Procurement options.'
      USING ERRCODE = '23514';
  END IF;

  FOREACH v_flag IN ARRAY ARRAY[
    'require_email',
    'require_phone',
    'require_address',
    'require_tax_id'
  ]
  LOOP
    IF jsonb_typeof(v_requirements -> v_flag) IS DISTINCT FROM 'boolean' THEN
      RAISE EXCEPTION 'Procurement supplier requirement "%" must be explicitly true or false before activation.', v_flag
        USING ERRCODE = '23514';
    END IF;
  END LOOP;

  RETURN NEW;
END;
$function$;

ALTER FUNCTION private.validate_procurement_policy_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_procurement_policy_activation()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS institutional_policy_validate_procurement_activation
  ON public.institutional_policy_settings;
CREATE TRIGGER institutional_policy_validate_procurement_activation
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW
WHEN (NEW.setting_key = 'procurement.options' AND NEW.status = 'active')
EXECUTE FUNCTION private.validate_procurement_policy_activation();
