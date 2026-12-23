-- Run with psql against a disposable local Supabase database after all
-- migrations. Synthetic records and grants are rolled back.
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES
  ('bbbbbbbb-1000-4000-8000-000000000001', 'authenticated', 'authenticated',
   'procurement-audit@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('bbbbbbbb-1000-4000-8000-000000000002', 'authenticated', 'authenticated',
   'procurement-audit-denied@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now());

INSERT INTO public.permissions (module, action, description)
VALUES
  ('procurement', 'view', 'Synthetic local procurement audit test'),
  ('procurement', 'create', 'Synthetic local procurement audit test'),
  ('audit', 'view', 'Synthetic local procurement audit test')
ON CONFLICT (module, action) DO NOTHING;

INSERT INTO public.roles (name, description)
VALUES ('procurement-audit-test-role', 'Synthetic local-only audit test');

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.name = 'procurement-audit-test-role'
  AND (p.module, p.action) IN (
    ('procurement', 'view'), ('procurement', 'create'), ('audit', 'view'),
    ('reports','view'), ('reports','view_procurement')
  );

INSERT INTO public.user_roles (user_id, role_id)
SELECT 'bbbbbbbb-1000-4000-8000-000000000001', r.id
FROM public.roles r
WHERE r.name = 'procurement-audit-test-role';

INSERT INTO public.institutional_policy_settings (
  setting_key,category,label,value_text,value_type,effective_from,version,status,
  created_by,approved_by,approved_at,approval_reference
) VALUES (
  'procurement.options','Procurement','Synthetic procurement policy',
  '{"procurement_methods":[{"value":"open_tender","label":"Open tender"}],"purchasing_categories":[{"value":"goods","label":"Goods"}],"currencies":[{"value":"IQD","label":"Iraqi Dinar"},{"value":"USD","label":"US Dollar"}],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}',
  'json',DATE '2026-01-01',1,'active',
  'bbbbbbbb-1000-4000-8000-000000000001','bbbbbbbb-1000-4000-8000-000000000002',now(),'SYNTHETIC-AUDIT-POLICY'
);

DO $assert_trigger_contract$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    WHERE p.oid = 'public.record_procurement_creation_audit()'::regprocedure
      AND p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proconfig @> ARRAY['search_path=""']
      AND NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND NOT has_function_privilege('anon', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'procurement audit function owner/security/privilege contract changed';
  END IF;

  IF (SELECT count(*) FROM pg_trigger
      WHERE tgname IN ('suppliers_audit_insert', 'purchase_orders_audit_insert')
        AND tgenabled = 'O'
        AND NOT tgisinternal
        AND tgfoid = 'public.record_procurement_creation_audit()'::regprocedure
        AND (tgtype & 1) = 1
        AND (tgtype & 2) = 0
        AND (tgtype & 4) = 4
        AND (tgtype & 8) = 0
        AND (tgtype & 16) = 0)
     <> 2 THEN
    RAISE EXCEPTION 'expected exactly two enabled AFTER INSERT procurement audit triggers';
  END IF;

  IF has_table_privilege('authenticated', 'public.audit_logs', 'INSERT')
     OR has_table_privilege('anon', 'public.audit_logs', 'INSERT')
     OR has_column_privilege('authenticated', 'public.audit_logs', 'action', 'INSERT')
     OR has_column_privilege('anon', 'public.audit_logs', 'action', 'INSERT') THEN
    RAISE EXCEPTION 'client role can directly forge audit rows';
  END IF;
END;
$assert_trigger_contract$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-1000-4000-8000-000000000001', true);

DO $assert_procurement_creation_events$
DECLARE
  v_supplier_id uuid;
  v_po_id uuid;
  v_report jsonb;
  v_rejected boolean;
  v_before_count bigint;
  v_after_count bigint;
BEGIN
  IF auth.uid() <> 'bbbbbbbb-1000-4000-8000-000000000001'::uuid
     OR NOT public.has_permission('procurement', 'create')
     OR NOT public.has_permission('procurement', 'view')
     OR NOT public.has_permission('audit', 'view') THEN
    RAISE EXCEPTION 'synthetic procurement identity or permissions are unavailable';
  END IF;

  INSERT INTO public.suppliers (
    supplier_code, supplier_name, contact_person, email, phone, address, tax_id
  ) VALUES (
    'LOCAL-AUDIT-SUPPLIER', 'Synthetic supplier', 'Synthetic Contact',
    'contact@example.invalid', '000-0000', 'Synthetic address', 'SYNTHETIC-TAX-ID'
  ) RETURNING id INTO v_supplier_id;

  IF (SELECT count(*) FROM public.audit_logs
      WHERE record_id = v_supplier_id
        AND user_id = auth.uid()
        AND action = 'INSERT'
        AND module = 'procurement'
        AND table_name = 'suppliers'
        AND created_at IS NOT NULL
        AND description = 'Supplier created')
     <> 1 THEN
    RAISE EXCEPTION 'supplier insert did not create exactly one correctly attributed audit event';
  END IF;

  INSERT INTO public.purchase_orders (
    po_number, supplier_id, order_date, description, currency_code, procurement_method, purchasing_category
  ) VALUES (
    'LOCAL-AUDIT-PO', v_supplier_id, DATE '2026-12-10',
    'Synthetic free-form description excluded from audit', 'USD', 'open_tender', 'goods'
  ) RETURNING id INTO v_po_id;

  IF (SELECT count(*) FROM public.audit_logs
      WHERE record_id = v_po_id
        AND user_id = auth.uid()
        AND action = 'INSERT'
        AND module = 'procurement'
        AND table_name = 'purchase_orders'
        AND created_at IS NOT NULL
        AND description = 'Purchase order created') <> 1 THEN
    RAISE EXCEPTION 'draft PO insert did not create exactly one correctly attributed audit event';
  END IF;
  PERFORM set_config('test.procurement_audit_supplier_id',v_supplier_id::text,true);
  PERFORM set_config('test.procurement_audit_po_id',v_po_id::text,true);

  -- A rejected duplicate supplier row must not cause another AFTER INSERT event.
  SELECT count(*) INTO v_before_count
  FROM public.audit_logs
  WHERE table_name = 'suppliers' AND record_id=v_supplier_id;
  v_rejected := false;
  BEGIN
    INSERT INTO public.suppliers (supplier_code, supplier_name)
    VALUES ('LOCAL-AUDIT-SUPPLIER', 'Rejected duplicate');
  EXCEPTION WHEN unique_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'duplicate supplier insert was not rejected'; END IF;
  SELECT count(*) INTO v_after_count
  FROM public.audit_logs
  WHERE table_name = 'suppliers' AND record_id=v_supplier_id;
  IF v_after_count <> v_before_count THEN
    RAISE EXCEPTION 'rejected supplier insert created an audit event';
  END IF;

  -- A rejected duplicate PO row must not cause another AFTER INSERT event.
  SELECT count(*) INTO v_before_count
  FROM public.audit_logs
  WHERE table_name = 'purchase_orders' AND record_id=v_po_id;
  v_rejected := false;
  BEGIN
    INSERT INTO public.purchase_orders (po_number, supplier_id, order_date, currency_code, procurement_method, purchasing_category)
    VALUES ('LOCAL-AUDIT-PO', v_supplier_id, DATE '2026-12-10', 'USD', 'open_tender', 'goods');
  EXCEPTION WHEN unique_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'duplicate PO insert was not rejected'; END IF;
  SELECT count(*) INTO v_after_count
  FROM public.audit_logs
  WHERE table_name = 'purchase_orders' AND record_id=v_po_id;
  IF v_after_count <> v_before_count THEN
    RAISE EXCEPTION 'rejected PO insert created an audit event';
  END IF;

  -- The inner exception block rolls back the successful insert and its trigger
  -- event together; an independently raised marker drives the rollback.
  BEGIN
    INSERT INTO public.suppliers (supplier_code, supplier_name)
    VALUES ('LOCAL-AUDIT-ROLLED-BACK', 'Synthetic rolled-back supplier');
    RAISE SQLSTATE 'PZ001' USING MESSAGE = 'synthetic rollback marker';
  EXCEPTION WHEN SQLSTATE 'PZ001' THEN
    NULL;
  END;

  IF EXISTS (
    SELECT 1 FROM public.suppliers WHERE supplier_code = 'LOCAL-AUDIT-ROLLED-BACK'
  ) THEN
    RAISE EXCEPTION 'rolled-back supplier remained in the transaction';
  END IF;

  v_rejected := false;
  BEGIN
    INSERT INTO public.audit_logs (action, module, table_name)
    VALUES ('FORGED', 'procurement', 'suppliers');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'authenticated client forged an audit row'; END IF;
END;
$assert_procurement_creation_events$;

RESET ROLE;

-- Full audit storage is internal. Check the sanitized trigger payloads as the
-- disposable database owner while client metadata and mutations are tested above.
DO $assert_private_procurement_snapshots$
DECLARE supplier_id uuid:=current_setting('test.procurement_audit_supplier_id')::uuid;
 po_id uuid:=current_setting('test.procurement_audit_po_id')::uuid;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.audit_logs
   WHERE record_id=supplier_id AND module='procurement' AND table_name='suppliers' AND action='INSERT'
    AND new_values='{"supplier_code":"LOCAL-AUDIT-SUPPLIER"}'::jsonb) THEN
   RAISE EXCEPTION 'Supplier audit payload changed or leaked restricted supplier data';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM public.audit_logs
   WHERE record_id=po_id AND module='procurement' AND table_name='purchase_orders' AND action='INSERT'
    AND new_values=jsonb_build_object('po_number','LOCAL-AUDIT-PO','supplier_id',supplier_id,
     'order_date',DATE '2026-12-10','currency_code','USD','procurement_method','open_tender','purchasing_category','goods','status','draft')) THEN
   RAISE EXCEPTION 'PO audit payload changed or leaked its authored description';
 END IF;
 IF EXISTS(SELECT 1 FROM public.audit_logs WHERE table_name='suppliers' AND new_values->>'supplier_code'='LOCAL-AUDIT-ROLLED-BACK') THEN
   RAISE EXCEPTION 'Rolled-back supplier audit event remained in the transaction';
 END IF;
END $assert_private_procurement_snapshots$;

-- A valid insert-shaped request from an authenticated user without
-- procurement.create is rejected by RLS and emits no audit event.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-1000-4000-8000-000000000002', true);
DO $assert_unauthorized_insert_rejected$
DECLARE
  v_rejected boolean := false;
BEGIN
  IF public.has_permission('procurement', 'create') THEN
    RAISE EXCEPTION 'unauthorized fixture unexpectedly has procurement.create';
  END IF;
  BEGIN
    INSERT INTO public.suppliers (supplier_code, supplier_name)
    VALUES ('LOCAL-AUDIT-UNAUTHORIZED', 'Must not persist');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'unauthorized supplier insert unexpectedly succeeded'; END IF;
END;
$assert_unauthorized_insert_rejected$;
RESET ROLE;

DO $assert_no_unauthorized_record_or_event$
BEGIN
  IF EXISTS (SELECT 1 FROM public.suppliers WHERE supplier_code = 'LOCAL-AUDIT-UNAUTHORIZED')
     OR EXISTS (
       SELECT 1 FROM public.audit_logs
       WHERE table_name = 'suppliers'
         AND new_values ->> 'supplier_code' = 'LOCAL-AUDIT-UNAUTHORIZED'
     ) THEN
    RAISE EXCEPTION 'rejected unauthorized supplier insert left a row or audit event';
  END IF;
END;
$assert_no_unauthorized_record_or_event$;

ROLLBACK;
