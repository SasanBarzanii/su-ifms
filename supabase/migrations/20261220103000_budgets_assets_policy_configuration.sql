-- Institutional policy integration for Budgets & Assets.
-- Existing budget allocations and fixed-asset rows are preserved. No policy values are seeded.

ALTER TABLE public.fixed_assets
  ADD COLUMN supporting_document_reference text;
ALTER TABLE public.fixed_assets
  ADD CONSTRAINT fixed_assets_supporting_reference_length
  CHECK (supporting_document_reference IS NULL OR length(btrim(supporting_document_reference)) BETWEEN 1 AND 500);

GRANT INSERT (supporting_document_reference)
  ON TABLE public.fixed_assets TO authenticated;


CREATE OR REPLACE FUNCTION private.validate_asset_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_options jsonb; v_item jsonb; v_value text; v_percent numeric;
BEGIN
 IF NEW.setting_key<>'assets.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN
  RAISE EXCEPTION 'The active Assets policy must be a JSON object.';
 END IF;
 v_options:=NEW.value_text::jsonb;
 IF jsonb_typeof(v_options)<>'object'
  OR jsonb_typeof(v_options->'categories') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_options->'currencies') IS DISTINCT FROM 'array'
  OR jsonb_typeof(v_options->'useful_life_months') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'Assets policy requires categories, currencies and useful-life arrays.';
 END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_options->'categories')
 LOOP
  v_value:=v_item->>'value';
  IF jsonb_typeof(v_item)<>'object' OR v_value IS NULL OR length(btrim(v_value)) NOT BETWEEN 1 AND 100 THEN
   RAISE EXCEPTION 'Each asset category requires a nonblank value of at most 100 characters.';
  END IF;
 END LOOP;
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_options->'useful_life_months')
 LOOP
  IF jsonb_typeof(v_item)<>'number' OR v_item::text !~ '^[0-9]+(p_on_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT COALESCE((
  SELECT CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
   THEN s.value_text::jsonb ELSE '{}'::jsonb END
  FROM public.institutional_policy_settings s
  WHERE s.setting_key='assets.options'
   AND s.status IN('active','superseded')
   AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
$function$;
ALTER FUNCTION private.asset_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.asset_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.asset_policy_option_allowed(p_group text,p_value text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT p_value IS NOT NULL AND p_on_date IS NOT NULL AND EXISTS(
  SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(private.asset_policy_options(p_on_date)->p_group)='array'
    THEN private.asset_policy_options(p_on_date)->p_group ELSE '[]'::jsonb END
  ) AS options(item)
  WHERE (jsonb_typeof(item)='object' AND item->>'value'=p_value)
     OR (jsonb_typeof(item)='number' AND item::text=p_value)
 );
$function$;
ALTER FUNCTION private.asset_policy_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.asset_policy_option_allowed(text,text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.asset_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT (public.has_permission('assets','create') OR public.has_permission('assets','edit') OR public.has_permission('assets','view')) THEN
  RAISE EXCEPTION 'Fixed asset policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 RETURN private.asset_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.asset_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.asset_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.asset_policy_options(date) TO authenticated;

CREATE OR REPLACE FUNCTION private.enforce_asset_institutional_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_options jsonb; v_residual_limit numeric;
BEGIN
 IF TG_OP='UPDATE' AND NEW.category IS NOT DISTINCT FROM OLD.category THEN RETURN NEW; END IF;\n v_options:=private.asset_policy_options(NEW.acquisition_date);
 IF NOT private.asset_policy_option_allowed('categories',NEW.category,NEW.acquisition_date)
  OR NOT private.asset_policy_option_allowed('currencies',NEW.currency_code,NEW.acquisition_date)
  OR NOT private.asset_policy_option_allowed('useful_life_months',NEW.useful_life_months::text,NEW.acquisition_date) THEN
  RAISE EXCEPTION 'ASSET_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF v_options ? 'residual_value_max_percent'
  AND jsonb_typeof(v_options->'residual_value_max_percent')='number' THEN
  v_residual_limit:=(v_options->>'residual_value_max_percent')::numeric;
  IF v_residual_limit<0 OR v_residual_limit>100
   OR NEW.residual_value>NEW.acquisition_cost*v_residual_limit/100 THEN
   RAISE EXCEPTION 'ASSET_RESIDUAL_VALUE_EXCEEDS_APPROVED_POLICY' USING ERRCODE='P0001';
  END IF;
 END IF;
 IF v_options->'require_supporting_document'='true'::jsonb
  AND NULLIF(btrim(NEW.supporting_document_reference),'') IS NULL THEN
  RAISE EXCEPTION 'ASSET_SUPPORTING_DOCUMENT_REQUIRED' USING ERRCODE='P0001';
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.enforce_asset_institutional_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.enforce_asset_institutional_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER fixed_assets_institutional_policy
 BEFORE INSERT ON public.fixed_assets FOR EACH ROW
 EXECUTE FUNCTION private.enforce_asset_institutional_policy();

CREATE OR REPLACE FUNCTION public.audit_fixed_asset_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),'CREATE','assets','fixed_assets',NEW.id,'Created fixed asset record',
   jsonb_build_object('asset_tag',NEW.asset_tag,'asset_name',NEW.asset_name,'category',NEW.category,
    'acquisition_date',NEW.acquisition_date,'acquisition_cost',NEW.acquisition_cost::text,
    'currency_code',NEW.currency_code,'useful_life_months',NEW.useful_life_months,
    'has_supporting_document',NEW.supporting_document_reference IS NOT NULL));
  RETURN NEW;
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES(auth.uid(),CASE WHEN OLD.status='active' AND NEW.status='disposed' THEN 'DISPOSE' ELSE 'UPDATE' END,
  'assets','fixed_assets',NEW.id,
  CASE WHEN OLD.status='active' AND NEW.status='disposed' THEN 'Disposed fixed asset' ELSE 'Updated fixed asset record' END,
  jsonb_build_object('asset_name',OLD.asset_name,'category',OLD.category,'location',OLD.location,
   'custodian_name',OLD.custodian_name,'status',OLD.status,
   'has_supporting_document',OLD.supporting_document_reference IS NOT NULL),
  jsonb_build_object('asset_name',NEW.asset_name,'category',NEW.category,'location',NEW.location,
   'custodian_name',NEW.custodian_name,'status',NEW.status,'disposal_date',NEW.disposal_date,
   'disposal_proceeds',NEW.disposal_proceeds::text,'disposal_reason',NEW.disposal_reason,
   'has_supporting_document',NEW.supporting_document_reference IS NOT NULL));
 RETURN NEW;
END;
$function$;
ALTER FUNCTION public.audit_fixed_asset_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_fixed_asset_change() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.sync_asset_policy_currencies()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_item jsonb; v_code text; v_name text; v_options jsonb;
BEGIN
 IF NEW.setting_key<>'assets.options' OR NEW.status<>'active'
  OR NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RETURN NEW; END IF;
 v_options:=NEW.value_text::jsonb;
 IF jsonb_typeof(v_options->'currencies') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_options->'currencies')
 LOOP
  IF jsonb_typeof(v_item)<>'object' THEN RAISE EXCEPTION 'Each Assets currency must be an object.'; END IF;
  v_code:=v_item->>'value';
  v_name:=COALESCE(NULLIF(btrim(v_item->>'label'),''),NULLIF(btrim(v_item->>'label_en'),''),v_code);
  IF v_code IS NULL OR v_code !~ '^[A-Z]{3}$' OR v_name IS NULL OR length(v_name)>120 THEN
   RAISE EXCEPTION 'Each Assets currency requires a three-letter uppercase code and valid label.';
  END IF;
  INSERT INTO public.currencies(currency_code,currency_name) VALUES(v_code,v_name)
  ON CONFLICT(currency_code) DO UPDATE SET currency_name=EXCLUDED.currency_name;
 END LOOP;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.sync_asset_policy_currencies() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.sync_asset_policy_currencies() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_sync_asset_currencies
 AFTER INSERT OR UPDATE OF status ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='assets.options' AND NEW.status='active')
 EXECUTE FUNCTION private.sync_asset_policy_currencies();

-- Budget options are versioned in Institutional Configuration. The existing
-- annual account-level allocation workflow has no department, project, currency,
-- approval, commitment or transfer model yet; those fields remain configuration
-- only until their corresponding workflows are implemented.

   OR (v_item::text)::integer NOT BETWEEN 1 AND 1200 THEN
   RAISE EXCEPTION 'Asset useful-life options must be whole months between 1 and 1200.';
  END IF;
 END LOOP;
 IF v_options ? 'residual_value_max_percent' AND v_options->'residual_value_max_percent'<>'null'::jsonb THEN
  IF jsonb_typeof(v_options->'residual_value_max_percent')<>'number' THEN
   RAISE EXCEPTION 'The residual-value maximum must be a percentage or null.';
  END IF;
  v_percent:=(v_options->>'residual_value_max_percent')::numeric;
  IF v_percent<0 OR v_percent>100 THEN RAISE EXCEPTION 'The residual-value maximum must be between 0 and 100 percent.'; END IF;
 END IF;
 IF v_options ? 'require_supporting_document'
  AND v_options->'require_supporting_document'<>'null'::jsonb
  AND jsonb_typeof(v_options->'require_supporting_document')<>'boolean' THEN
  RAISE EXCEPTION 'The supporting-document requirement must be true, false or null.';
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.validate_asset_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_asset_policy_setting() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_asset_options
 BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='assets.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_asset_policy_setting();

CREATE OR REPLACE FUNCTION private.asset_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT COALESCE((
  SELECT CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
   THEN s.value_text::jsonb ELSE '{}'::jsonb END
  FROM public.institutional_policy_settings s
  WHERE s.setting_key='assets.options'
   AND s.status IN('active','superseded')
   AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
$function$;
ALTER FUNCTION private.asset_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.asset_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.asset_policy_option_allowed(p_group text,p_value text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT p_value IS NOT NULL AND p_on_date IS NOT NULL AND EXISTS(
  SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(private.asset_policy_options(p_on_date)->p_group)='array'
    THEN private.asset_policy_options(p_on_date)->p_group ELSE '[]'::jsonb END
  ) AS options(item)
  WHERE (jsonb_typeof(item)='object' AND item->>'value'=p_value)
     OR (jsonb_typeof(item)='number' AND item::text=p_value)
 );
$function$;
ALTER FUNCTION private.asset_policy_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.asset_policy_option_allowed(text,text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.asset_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT (public.has_permission('assets','create') OR public.has_permission('assets','edit') OR public.has_permission('assets','view')) THEN
  RAISE EXCEPTION 'Fixed asset policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 RETURN private.asset_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.asset_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.asset_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.asset_policy_options(date) TO authenticated;

CREATE OR REPLACE FUNCTION private.enforce_asset_institutional_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_options jsonb; v_residual_limit numeric;
BEGIN
 IF TG_OP='UPDATE' AND NEW.category IS NOT DISTINCT FROM OLD.category THEN RETURN NEW; END IF;\n v_options:=private.asset_policy_options(NEW.acquisition_date);
 IF NOT private.asset_policy_option_allowed('categories',NEW.category,NEW.acquisition_date)
  OR NOT private.asset_policy_option_allowed('currencies',NEW.currency_code,NEW.acquisition_date)
  OR NOT private.asset_policy_option_allowed('useful_life_months',NEW.useful_life_months::text,NEW.acquisition_date) THEN
  RAISE EXCEPTION 'ASSET_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF v_options ? 'residual_value_max_percent'
  AND jsonb_typeof(v_options->'residual_value_max_percent')='number' THEN
  v_residual_limit:=(v_options->>'residual_value_max_percent')::numeric;
  IF v_residual_limit<0 OR v_residual_limit>100
   OR NEW.residual_value>NEW.acquisition_cost*v_residual_limit/100 THEN
   RAISE EXCEPTION 'ASSET_RESIDUAL_VALUE_EXCEEDS_APPROVED_POLICY' USING ERRCODE='P0001';
  END IF;
 END IF;
 IF v_options->'require_supporting_document'='true'::jsonb
  AND NULLIF(btrim(NEW.supporting_document_reference),'') IS NULL THEN
  RAISE EXCEPTION 'ASSET_SUPPORTING_DOCUMENT_REQUIRED' USING ERRCODE='P0001';
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.enforce_asset_institutional_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.enforce_asset_institutional_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER fixed_assets_institutional_policy
 BEFORE INSERT ON public.fixed_assets FOR EACH ROW
 EXECUTE FUNCTION private.enforce_asset_institutional_policy();

CREATE OR REPLACE FUNCTION private.sync_asset_policy_currencies()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_item jsonb; v_code text; v_name text; v_options jsonb;
BEGIN
 IF NEW.setting_key<>'assets.options' OR NEW.status<>'active'
  OR NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RETURN NEW; END IF;
 v_options:=NEW.value_text::jsonb;
 IF jsonb_typeof(v_options->'currencies') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_options->'currencies')
 LOOP
  IF jsonb_typeof(v_item)<>'object' THEN RAISE EXCEPTION 'Each Assets currency must be an object.'; END IF;
  v_code:=v_item->>'value';
  v_name:=COALESCE(NULLIF(btrim(v_item->>'label'),''),NULLIF(btrim(v_item->>'label_en'),''),v_code);
  IF v_code IS NULL OR v_code !~ '^[A-Z]{3}$' OR v_name IS NULL OR length(v_name)>120 THEN
   RAISE EXCEPTION 'Each Assets currency requires a three-letter uppercase code and valid label.';
  END IF;
  INSERT INTO public.currencies(currency_code,currency_name) VALUES(v_code,v_name)
  ON CONFLICT(currency_code) DO UPDATE SET currency_name=EXCLUDED.currency_name;
 END LOOP;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.sync_asset_policy_currencies() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.sync_asset_policy_currencies() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_sync_asset_currencies
 AFTER INSERT OR UPDATE OF status ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='assets.options' AND NEW.status='active')
 EXECUTE FUNCTION private.sync_asset_policy_currencies();

-- Budget options are versioned in Institutional Configuration. The existing
-- annual account-level allocation workflow has no department, project, currency,
-- approval, commitment or transfer model yet; those fields remain configuration
-- only until their corresponding workflows are implemented.
