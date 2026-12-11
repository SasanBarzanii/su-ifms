-- Record only the existing supplier and draft purchase-order creation events.
-- Contact fields, descriptions, tax identifiers, and other free-form content
-- are intentionally excluded from the audit payload.

CREATE FUNCTION public.record_procurement_creation_audit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_values jsonb;
  v_description text;
BEGIN
  IF TG_TABLE_NAME = 'suppliers' THEN
    v_values := pg_catalog.jsonb_build_object(
      'supplier_code', NEW.supplier_code
    );
    v_description := 'Supplier created';
  ELSIF TG_TABLE_NAME = 'purchase_orders' THEN
    v_values := pg_catalog.jsonb_build_object(
      'po_number', NEW.po_number,
      'supplier_id', NEW.supplier_id,
      'order_date', NEW.order_date,
      'currency_code', NEW.currency_code,
      'status', NEW.status
    );
    v_description := 'Purchase order created';
  ELSE
    RAISE EXCEPTION 'Unsupported procurement audit table: %', TG_TABLE_NAME;
  END IF;

  INSERT INTO public.audit_logs (
    user_id,
    action,
    module,
    table_name,
    record_id,
    description,
    new_values
  )
  VALUES (
    (SELECT auth.uid()),
    'INSERT',
    'procurement',
    TG_TABLE_NAME,
    NEW.id,
    v_description,
    v_values
  );

  RETURN NEW;
END;
$function$;

ALTER FUNCTION public.record_procurement_creation_audit() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_procurement_creation_audit()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER suppliers_audit_insert
AFTER INSERT ON public.suppliers
FOR EACH ROW
EXECUTE FUNCTION public.record_procurement_creation_audit();

CREATE TRIGGER purchase_orders_audit_insert
AFTER INSERT ON public.purchase_orders
FOR EACH ROW
EXECUTE FUNCTION public.record_procurement_creation_audit();
