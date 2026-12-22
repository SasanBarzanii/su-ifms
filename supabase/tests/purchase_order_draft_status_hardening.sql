-- Run with psql against the disposable local Supabase database after all
-- migrations. Fixtures are synthetic and the transaction is rolled back.
\set ON_ERROR_STOP on

BEGIN;

CREATE TEMP TABLE po_before AS
SELECT id, po_number, supplier_id, order_date, currency_code, status, description,
       created_by, created_at, updated_at, procurement_method, purchasing_category,
       workflow_policy_id, options_policy_id, payment_terms, budget_allocation_id, budget_reservation_id, budget_commitment_id,
       workflow_total, submitted_by, approved_by, approved_at
FROM public.purchase_orders;
GRANT SELECT ON po_before TO authenticated;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES
  ('aaaaaaaa-1000-4000-8000-000000000001', 'authenticated', 'authenticated',
   'po-create@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('aaaaaaaa-1000-4000-8000-000000000002', 'authenticated', 'authenticated',
   'po-no-create@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now());

INSERT INTO public.permissions (module, action, description)
VALUES ('procurement', 'create', 'Synthetic local PO hardening test'),
       ('procurement', 'view', 'Synthetic local PO hardening test')
ON CONFLICT (module, action) DO NOTHING;

INSERT INTO public.roles (name, description)
VALUES ('po-draft-hardening-test-role', 'Synthetic local-only PO test'),
       ('po-draft-hardening-view-role', 'Synthetic local-only view-only PO test');

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.name = 'po-draft-hardening-test-role'
  AND p.module = 'procurement'
  AND p.action IN ('create', 'view');

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.name = 'po-draft-hardening-view-role'
  AND p.module = 'procurement'
  AND p.action = 'view';

INSERT INTO public.user_roles (user_id, role_id)
SELECT 'aaaaaaaa-1000-4000-8000-000000000001', r.id
FROM public.roles r WHERE r.name = 'po-draft-hardening-test-role';

INSERT INTO public.institutional_policy_settings (
  setting_key,category,label,value_text,value_type,effective_from,version,status,
  created_by,approved_by,approved_at,approval_reference
) VALUES (
  'procurement.options','Procurement','Synthetic procurement policy',
  '{"procurement_methods":[{"value":"open_tender","label":"Open tender"}],"purchasing_categories":[{"value":"goods","label":"Goods"}],"currencies":[{"value":"IQD","label":"Iraqi Dinar"},{"value":"USD","label":"US Dollar"},{"value":"EUR","label":"Euro"}],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}',
  'json',DATE '2026-01-01',1,'active',
  'aaaaaaaa-1000-4000-8000-000000000001','aaaaaaaa-1000-4000-8000-000000000002',now(),'SYNTHETIC-PO-POLICY'
);

DO $assert_configured_currency_catalog_sync$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.currencies WHERE currency_code='EUR' AND currency_name='Euro') THEN
    RAISE EXCEPTION 'approved Procurement currency was not synchronized to the shared currency catalog';
  END IF;
  IF NOT private.procurement_policy_option_allowed('currencies','EUR',DATE '2026-01-01') THEN
    RAISE EXCEPTION 'effective-dated Procurement currency policy did not allow EUR';
  END IF;
END;
$assert_configured_currency_catalog_sync$;

INSERT INTO public.suppliers (supplier_code, supplier_name, created_by)
VALUES ('LOCAL-PO-HARDENING', 'Synthetic local supplier',
        'aaaaaaaa-1000-4000-8000-000000000001');

DO $assert_grants_and_policies$
DECLARE v_privilege text; v_column text;
BEGIN
  IF (SELECT array_agg(column_name::text ORDER BY ordinal_position)
      FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'purchase_orders')
     IS DISTINCT FROM ARRAY[
       'id', 'po_number', 'supplier_id', 'order_date', 'status', 'description',
       'created_by', 'created_at', 'updated_at', 'currency_code', 'procurement_method', 'purchasing_category',
       'workflow_policy_id', 'options_policy_id', 'payment_terms', 'budget_allocation_id', 'budget_reservation_id',
       'budget_commitment_id', 'workflow_total', 'submitted_by', 'approved_by', 'approved_at'
     ]::text[] THEN
    RAISE EXCEPTION 'purchase_orders schema changed; update the full preservation assertion';
  END IF;

  IF has_table_privilege('authenticated', 'public.purchase_orders', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated retains table-level INSERT';
  END IF;
  IF has_table_privilege('anon', 'public.purchase_orders', 'INSERT') THEN
    RAISE EXCEPTION 'anon retains effective table-level INSERT';
  END IF;

  -- Effective privilege checks include direct grants, inherited role grants,
  -- and PUBLIC grants. The catalog checks below also make PUBLIC ACL exposure
  -- explicit instead of relying only on the effective role result.
  IF EXISTS (
    SELECT 1
    FROM pg_class c
    CROSS JOIN LATERAL aclexplode(c.relacl) acl
    WHERE c.oid = 'public.purchase_orders'::regclass
      AND acl.grantee = 0
      AND acl.privilege_type = 'INSERT'
  ) OR EXISTS (
    SELECT 1
    FROM pg_attribute a
    CROSS JOIN LATERAL aclexplode(a.attacl) acl
    WHERE a.attrelid = 'public.purchase_orders'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped
      AND acl.grantee = 0
      AND acl.privilege_type = 'INSERT'
  ) THEN
    RAISE EXCEPTION 'PUBLIC has an explicit table or column INSERT grant on purchase_orders';
  END IF;

  FOREACH v_privilege IN ARRAY ARRAY['status', 'created_by', 'id', 'created_at', 'updated_at', 'workflow_policy_id', 'options_policy_id',
    'payment_terms', 'budget_allocation_id', 'budget_reservation_id', 'budget_commitment_id', 'workflow_total',
    'submitted_by', 'approved_by', 'approved_at'] LOOP
    IF has_column_privilege('authenticated', 'public.purchase_orders', v_privilege, 'INSERT') THEN
      RAISE EXCEPTION 'authenticated retains INSERT on protected column %', v_privilege;
    END IF;
  END LOOP;
  IF EXISTS (
    SELECT 1 FROM pg_attribute a
    WHERE a.attrelid = 'public.purchase_orders'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped
      AND has_column_privilege('anon', a.attrelid, a.attname, 'INSERT')
  ) THEN
    RAISE EXCEPTION 'anon retains an effective column-level INSERT privilege';
  END IF;
  FOREACH v_privilege IN ARRAY ARRAY[
    'po_number', 'supplier_id', 'order_date', 'description', 'currency_code', 'procurement_method', 'purchasing_category'
  ] LOOP
    IF NOT has_column_privilege('authenticated', 'public.purchase_orders', v_privilege, 'INSERT') THEN
      RAISE EXCEPTION 'authenticated lost intended INSERT on %', v_privilege;
    END IF;
  END LOOP;
  FOREACH v_privilege IN ARRAY ARRAY[
    'INSERT', 'SELECT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
  ] LOOP
    IF has_table_privilege('service_role', 'public.purchase_orders', v_privilege) THEN
      RAISE EXCEPTION 'service_role % is inconsistent with the existing explicit revocation', v_privilege;
    END IF;
  END LOOP;
  FOREACH v_privilege IN ARRAY ARRAY[
    'SELECT', 'INSERT', 'UPDATE', 'REFERENCES'
  ] LOOP
    FOR v_column IN SELECT column_name FROM information_schema.columns
      WHERE table_schema='public' AND table_name='purchase_orders' LOOP
      IF has_column_privilege(
        'service_role', 'public.purchase_orders', v_column, v_privilege
      ) THEN
        RAISE EXCEPTION 'service_role has effective % on purchase_orders.%',
          v_privilege, v_column;
      END IF;
    END LOOP;
  END LOOP;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.purchase_orders'::regclass
      AND polname = 'purchase_orders_insert'
      AND polcmd = 'a'
      AND pg_get_expr(polwithcheck, polrelid) LIKE '%has_permission%procurement%create%'
      AND pg_get_expr(polwithcheck, polrelid) LIKE '%created_by%auth.uid%'
      AND pg_get_expr(polwithcheck, polrelid) LIKE '%draft%'
  ) THEN
    RAISE EXCEPTION 'original procurement/create and creator checks or draft check are missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.purchase_orders'::regclass
      AND polname = 'purchase_orders_insert_draft_only'
      AND polcmd = 'a'
      AND polpermissive = false
      AND pg_get_expr(polwithcheck, polrelid) LIKE '%draft%'
  ) THEN
    RAISE EXCEPTION 'restrictive draft-only INSERT policy is missing';
  END IF;
  IF NOT (SELECT relrowsecurity AND relforcerowsecurity
          FROM pg_class WHERE oid = 'public.purchase_orders'::regclass) THEN
    RAISE EXCEPTION 'purchase_orders must retain enabled and forced RLS';
  END IF;
END;
$assert_grants_and_policies$;

-- Authorized authenticated user: omitting status uses the draft default.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000001', true);
DO $assert_authorized_default_draft$
DECLARE v_id uuid; v_status text; v_creator uuid;
BEGIN
  IF auth.uid() <> 'aaaaaaaa-1000-4000-8000-000000000001'::uuid
     OR NOT public.has_permission('procurement', 'create') THEN
    RAISE EXCEPTION 'authorized fixture permissions or identity unavailable';
  END IF;
  INSERT INTO public.purchase_orders (po_number, supplier_id, order_date, description, currency_code, procurement_method, purchasing_category)
  SELECT 'LOCAL-PO-DRAFT-DEFAULT', s.id, DATE '2026-01-01', 'Synthetic default test', 'IQD', 'open_tender', 'goods'
  FROM public.suppliers s WHERE s.supplier_code = 'LOCAL-PO-HARDENING'
  RETURNING id, status, created_by INTO v_id, v_status, v_creator;
  IF v_status <> 'draft' THEN RAISE EXCEPTION 'status default was %', v_status; END IF;
  IF v_creator <> auth.uid() THEN
    RAISE EXCEPTION 'database creator default % did not match authenticated identity %',
      v_creator, auth.uid();
  END IF;
END;
$assert_authorized_default_draft$;
RESET ROLE;

-- The existing currency-column INSERT contract remains usable after restoring
-- the five permitted business fields.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000001', true);
DO $assert_usd_currency_insert$
DECLARE v_currency text; v_status text;
BEGIN
  INSERT INTO public.purchase_orders
    (po_number, supplier_id, order_date, description, currency_code, procurement_method, purchasing_category)
  SELECT 'LOCAL-PO-USD-CURRENCY', s.id, DATE '2026-01-02',
         'Synthetic currency grant test', 'USD', 'open_tender', 'goods'
  FROM public.suppliers s WHERE s.supplier_code = 'LOCAL-PO-HARDENING'
  RETURNING currency_code, status INTO v_currency, v_status;
  IF v_currency <> 'USD' OR v_status <> 'draft' THEN
    RAISE EXCEPTION 'currency insert returned currency %, status %', v_currency, v_status;
  END IF;
END;
$assert_usd_currency_insert$;
RESET ROLE;

-- Temporarily restore status column privilege inside this rollback-only test.
-- This proves the RLS guard rejects elevated initial status independently of
-- the expected column privilege denial.
GRANT INSERT (status) ON TABLE public.purchase_orders TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000001', true);
DO $assert_non_draft_rejected_by_rls$
DECLARE v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.purchase_orders (po_number, supplier_id, order_date, status, currency_code, procurement_method, purchasing_category)
    SELECT 'LOCAL-PO-NON-DRAFT', id, DATE '2026-01-01', 'submitted', 'IQD', 'open_tender', 'goods'
    FROM public.suppliers WHERE supplier_code = 'LOCAL-PO-HARDENING';
  EXCEPTION WHEN insufficient_privilege THEN v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'non-draft direct insert unexpectedly succeeded'; END IF;
END;
$assert_non_draft_rejected_by_rls$;
RESET ROLE;
REVOKE INSERT (status) ON TABLE public.purchase_orders FROM authenticated;

-- Caller cannot spoof creator identity even with create permission.
GRANT INSERT (created_by) ON TABLE public.purchase_orders TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000001', true);
DO $assert_creator_spoof_rejected$
DECLARE v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.purchase_orders
      (po_number, supplier_id, order_date, created_by, currency_code, procurement_method, purchasing_category)
    SELECT 'LOCAL-PO-SPOOF', id, DATE '2026-01-01',
           'aaaaaaaa-1000-4000-8000-000000000002', 'IQD', 'open_tender', 'goods'
    FROM public.suppliers WHERE supplier_code = 'LOCAL-PO-HARDENING';
  EXCEPTION WHEN insufficient_privilege THEN v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'creator spoof unexpectedly succeeded'; END IF;
END;
$assert_creator_spoof_rejected$;
RESET ROLE;
REVOKE INSERT (created_by) ON TABLE public.purchase_orders FROM authenticated;

-- A user without procurement.create cannot insert; existing read visibility
-- continues to follow procurement.view.
INSERT INTO public.user_roles (user_id, role_id)
SELECT 'aaaaaaaa-1000-4000-8000-000000000002', r.id
FROM public.roles r WHERE r.name = 'po-draft-hardening-view-role';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000002', true);
DO $assert_no_create_and_read_scope$
DECLARE v_rejected boolean := false; v_rows bigint;
BEGIN
  SELECT count(*) INTO v_rows FROM public.purchase_orders;
  IF v_rows <> (SELECT count(*) FROM po_before) + 2 THEN
    RAISE EXCEPTION 'procurement.view behavior changed; view-only user saw % rows', v_rows;
  END IF;
  BEGIN
    INSERT INTO public.purchase_orders (po_number, supplier_id, order_date, currency_code, procurement_method, purchasing_category)
    SELECT 'LOCAL-PO-NO-CREATE', id, DATE '2026-01-01', 'IQD', 'open_tender', 'goods'
    FROM public.suppliers WHERE supplier_code = 'LOCAL-PO-HARDENING';
  EXCEPTION WHEN insufficient_privilege THEN v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'user without procurement.create inserted a PO'; END IF;
END;
$assert_no_create_and_read_scope$;
RESET ROLE;

-- Authorized viewer retains the existing permission-based read behavior.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-1000-4000-8000-000000000001', true);
DO $assert_read_behavior$
DECLARE v_rows bigint;
BEGIN
  SELECT count(*) INTO v_rows FROM public.purchase_orders;
  IF v_rows <> (SELECT count(*) FROM po_before) + 2 THEN
    RAISE EXCEPTION 'procurement.view read behavior changed; saw % rows', v_rows;
  END IF;
END;
$assert_read_behavior$;
RESET ROLE;

DO $assert_existing_rows_unchanged$
BEGIN
  IF EXISTS (
    (SELECT * FROM po_before EXCEPT
     SELECT id, po_number, supplier_id, order_date, currency_code, status, description,
            created_by, created_at, updated_at, procurement_method, purchasing_category,
       workflow_policy_id, options_policy_id, payment_terms, budget_allocation_id, budget_reservation_id, budget_commitment_id,
       workflow_total, submitted_by, approved_by, approved_at
     FROM public.purchase_orders WHERE id IN (SELECT id FROM po_before))
    UNION ALL
    (SELECT id, po_number, supplier_id, order_date, currency_code, status, description,
            created_by, created_at, updated_at, procurement_method, purchasing_category,
       workflow_policy_id, options_policy_id, payment_terms, budget_allocation_id, budget_reservation_id, budget_commitment_id,
       workflow_total, submitted_by, approved_by, approved_at
     FROM public.purchase_orders WHERE id IN (SELECT id FROM po_before)
     EXCEPT SELECT * FROM po_before)
  ) THEN
    RAISE EXCEPTION 'an existing purchase order changed during the regression test';
  END IF;
END;
$assert_existing_rows_unchanged$;

ROLLBACK;
