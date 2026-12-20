-- Procurement policy integration.
-- Values are entered and approved in Settings & Users > Institutional Configuration.
-- This migration does not seed policy values or rewrite existing supplier/PO rows.

ALTER TABLE public.purchase_orders
  ADD COLUMN procurement_method text,
  ADD COLUMN purchasing_category text,
  ALTER COLUMN currency_code DROP DEFAULT;

CREATE OR REPLACE FUNCTION private.procurement_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT CASE
      WHEN s.value_type = 'json' AND jsonb_typeof(s.value_text::jsonb) = 'object'
        THEN s.value_text::jsonb
      ELSE '{}'::jsonb
    END
    FROM public.institutional_policy_settings AS s
    WHERE s.setting_key = 'procurement.options'
      AND s.status IN ('active','superseded')
      AND s.effective_from <= p_on_date
      AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    ORDER BY s.effective_from DESC, s.version DESC
    LIMIT 1
  ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.procurement_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.procurement_policy_options(date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.procurement_policy_option_allowed(p_group text,p_value text,p_on_date date)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p_value IS NOT NULL AND p_on_date IS NOT NULL AND EXISTS (
    SELECT 1
    FROM jsonb_array_elements(
      CASE WHEN jsonb_typeof(private.procurement_policy_options(p_on_date)->p_group) = 'array'
        THEN private.procurement_policy_options(p_on_date)->p_group ELSE '[]'::jsonb END
    ) AS options(item)
    WHERE jsonb_typeof(item) = 'object' AND item->>'value' = p_value
  );
$function$;
ALTER FUNCTION private.procurement_policy_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.procurement_policy_option_allowed(text,text,date) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION private.procurement_policy_option_allowed(text,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION private.procurement_supplier_requirements_met(
  p_email text,p_phone text,p_address text,p_tax_id text,p_on_date date
)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p_on_date IS NOT NULL AND (
    CASE WHEN jsonb_typeof(private.procurement_policy_options(p_on_date)->'supplier_requirements') = 'object'
      THEN COALESCE(private.procurement_policy_options(p_on_date)->'supplier_requirements'->>'require_email' = 'true',false)
      ELSE false END = false OR NULLIF(btrim(p_email),'') IS NOT NULL
  ) AND (
    CASE WHEN jsonb_typeof(private.procurement_policy_options(p_on_date)->'supplier_requirements') = 'object'
      THEN COALESCE(private.procurement_policy_options(p_on_date)->'supplier_requirements'->>'require_phone' = 'true',false)
      ELSE false END = false OR NULLIF(btrim(p_phone),'') IS NOT NULL
  ) AND (
    CASE WHEN jsonb_typeof(private.procurement_policy_options(p_on_date)->'supplier_requirements') = 'object'
      THEN COALESCE(private.procurement_policy_options(p_on_date)->'supplier_requirements'->>'require_address' = 'true',false)
      ELSE false END = false OR NULLIF(btrim(p_address),'') IS NOT NULL
  ) AND (
    CASE WHEN jsonb_typeof(private.procurement_policy_options(p_on_date)->'supplier_requirements') = 'object'
      THEN COALESCE(private.procurement_policy_options(p_on_date)->'supplier_requirements'->>'require_tax_id' = 'true',false)
      ELSE false END = false OR NULLIF(btrim(p_tax_id),'') IS NOT NULL
  );
$function$;
ALTER FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION private.procurement_supplier_requirements_met(text,text,text,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.procurement_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF p_on_date IS NULL OR auth.uid() IS NULL
    OR NOT public.has_permission('procurement','view') THEN
    RAISE EXCEPTION 'Procurement policy access is not authorized.' USING ERRCODE = '42501';
  END IF;
  RETURN private.procurement_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.procurement_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.procurement_policy_options(date) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.procurement_policy_options(date) TO authenticated;

-- Approved currency options also extend the shared currency reference table.
-- Old currency rows are retained so historical foreign keys remain valid; the
-- effective-dated Procurement policy controls which currencies may be selected.
CREATE OR REPLACE FUNCTION private.sync_procurement_policy_currencies()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_item jsonb; v_code text; v_name text; v_options jsonb;
BEGIN
  IF NEW.setting_key <> 'procurement.options' OR NEW.status <> 'active'
     OR NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
    RETURN NEW;
  END IF;
  v_options := NEW.value_text::jsonb;
  IF jsonb_typeof(v_options->'currencies') IS DISTINCT FROM 'array' THEN
    RETURN NEW;
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(v_options->'currencies')
  LOOP
    IF jsonb_typeof(v_item) <> 'object' THEN
      RAISE EXCEPTION 'Each Procurement currency must be an object with a code and label.';
    END IF;
    v_code := v_item->>'value';
    v_name := COALESCE(NULLIF(btrim(v_item->>'label'),''),NULLIF(btrim(v_item->>'label_en'),''),v_code);
    IF v_code IS NULL OR v_code !~ '^[A-Z]{3}-- the form. Existing rows remain untouched; the new columns are nullable for
-- legacy rows, while all new PO inserts must satisfy these checks.
REVOKE INSERT (procurement_method,purchasing_category)
  ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated;
GRANT INSERT (procurement_method,purchasing_category)
  ON TABLE public.purchase_orders TO authenticated;

DROP POLICY IF EXISTS purchase_orders_insert ON public.purchase_orders;
CREATE POLICY purchase_orders_insert
ON public.purchase_orders
FOR INSERT TO authenticated
WITH CHECK (
  public.has_permission('procurement','create')
  AND created_by = auth.uid()
  AND status = 'draft'
  AND private.procurement_policy_option_allowed('procurement_methods',procurement_method,order_date)
  AND private.procurement_policy_option_allowed('purchasing_categories',purchasing_category,order_date)
  AND private.procurement_policy_option_allowed('currencies',currency_code,order_date)
);

DROP POLICY IF EXISTS purchase_orders_insert_draft_only ON public.purchase_orders;
CREATE POLICY purchase_orders_insert_draft_only
ON public.purchase_orders
AS RESTRICTIVE
FOR INSERT TO authenticated
WITH CHECK (
  status = 'draft'
  AND private.procurement_policy_option_allowed('procurement_methods',procurement_method,order_date)
  AND private.procurement_policy_option_allowed('purchasing_categories',purchasing_category,order_date)
  AND private.procurement_policy_option_allowed('currencies',currency_code,order_date)
);

DROP POLICY IF EXISTS suppliers_insert ON public.suppliers;
CREATE POLICY suppliers_insert
ON public.suppliers
FOR INSERT TO authenticated
WITH CHECK (
  public.has_permission('procurement','create')
  AND created_by = auth.uid()
  AND private.procurement_supplier_requirements_met(email,phone,address,tax_id,CURRENT_DATE)
);

-- Keep audit metadata useful without recording free-form descriptions or supplier PII.
CREATE OR REPLACE FUNCTION public.record_procurement_creation_audit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_values jsonb; v_description text;
BEGIN
  IF TG_TABLE_NAME = 'suppliers' THEN
    v_values := pg_catalog.jsonb_build_object('supplier_code',NEW.supplier_code);
    v_description := 'Supplier created';
  ELSIF TG_TABLE_NAME = 'purchase_orders' THEN
    v_values := pg_catalog.jsonb_build_object(
      'po_number',NEW.po_number,'supplier_id',NEW.supplier_id,'order_date',NEW.order_date,
      'currency_code',NEW.currency_code,'procurement_method',NEW.procurement_method,
      'purchasing_category',NEW.purchasing_category,'status',NEW.status
    );
    v_description := 'Purchase order created';
  ELSE
    RAISE EXCEPTION 'Unsupported procurement audit table: %',TG_TABLE_NAME;
  END IF;
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES((SELECT auth.uid()),'INSERT','procurement',TG_TABLE_NAME,NEW.id,v_description,v_values);
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.record_procurement_creation_audit() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_procurement_creation_audit() FROM PUBLIC,anon,authenticated,service_role;
 OR v_name IS NULL OR length(v_name)>120 THEN
      RAISE EXCEPTION 'Each Procurement currency requires a three-letter uppercase code and a valid label.';
    END IF;
    INSERT INTO public.currencies(currency_code,currency_name)
    VALUES(v_code,v_name)
    ON CONFLICT(currency_code) DO UPDATE SET currency_name=EXCLUDED.currency_name;
  END LOOP;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.sync_procurement_policy_currencies() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.sync_procurement_policy_currencies() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_sync_procurement_currencies
AFTER INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW
WHEN (NEW.setting_key='procurement.options' AND NEW.status='active')
EXECUTE FUNCTION private.sync_procurement_policy_currencies();

-- The configured options are enforced at the database boundary as well as in
-- the form. Existing rows remain untouched; the new columns are nullable for
-- legacy rows, while all new PO inserts must satisfy these checks.
REVOKE INSERT (procurement_method,purchasing_category)
  ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated;
GRANT INSERT (procurement_method,purchasing_category)
  ON TABLE public.purchase_orders TO authenticated;

DROP POLICY IF EXISTS purchase_orders_insert ON public.purchase_orders;
CREATE POLICY purchase_orders_insert
ON public.purchase_orders
FOR INSERT TO authenticated
WITH CHECK (
  public.has_permission('procurement','create')
  AND created_by = auth.uid()
  AND status = 'draft'
  AND private.procurement_policy_option_allowed('procurement_methods',procurement_method,order_date)
  AND private.procurement_policy_option_allowed('purchasing_categories',purchasing_category,order_date)
  AND private.procurement_policy_option_allowed('currencies',currency_code,order_date)
);

DROP POLICY IF EXISTS purchase_orders_insert_draft_only ON public.purchase_orders;
CREATE POLICY purchase_orders_insert_draft_only
ON public.purchase_orders
AS RESTRICTIVE
FOR INSERT TO authenticated
WITH CHECK (
  status = 'draft'
  AND private.procurement_policy_option_allowed('procurement_methods',procurement_method,order_date)
  AND private.procurement_policy_option_allowed('purchasing_categories',purchasing_category,order_date)
  AND private.procurement_policy_option_allowed('currencies',currency_code,order_date)
);

DROP POLICY IF EXISTS suppliers_insert ON public.suppliers;
CREATE POLICY suppliers_insert
ON public.suppliers
FOR INSERT TO authenticated
WITH CHECK (
  public.has_permission('procurement','create')
  AND created_by = auth.uid()
  AND private.procurement_supplier_requirements_met(email,phone,address,tax_id,CURRENT_DATE)
);

-- Keep audit metadata useful without recording free-form descriptions or supplier PII.
CREATE OR REPLACE FUNCTION public.record_procurement_creation_audit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_values jsonb; v_description text;
BEGIN
  IF TG_TABLE_NAME = 'suppliers' THEN
    v_values := pg_catalog.jsonb_build_object('supplier_code',NEW.supplier_code);
    v_description := 'Supplier created';
  ELSIF TG_TABLE_NAME = 'purchase_orders' THEN
    v_values := pg_catalog.jsonb_build_object(
      'po_number',NEW.po_number,'supplier_id',NEW.supplier_id,'order_date',NEW.order_date,
      'currency_code',NEW.currency_code,'procurement_method',NEW.procurement_method,
      'purchasing_category',NEW.purchasing_category,'status',NEW.status
    );
    v_description := 'Purchase order created';
  ELSE
    RAISE EXCEPTION 'Unsupported procurement audit table: %',TG_TABLE_NAME;
  END IF;
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES((SELECT auth.uid()),'INSERT','procurement',TG_TABLE_NAME,NEW.id,v_description,v_values);
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.record_procurement_creation_audit() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_procurement_creation_audit() FROM PUBLIC,anon,authenticated,service_role;
