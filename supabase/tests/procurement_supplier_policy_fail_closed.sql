-- Regression coverage for fail-closed Procurement supplier requirements.
-- Runs after all migrations in the disposable local database harness.

\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES (
  'cccccccc-1000-4000-8000-000000000001',
  'authenticated', 'authenticated',
  'procurement-policy-fail-closed@example.invalid', '',
  '{}'::jsonb, '{}'::jsonb, now(), now()
);

INSERT INTO public.institutional_policy_settings (
  setting_key, category, label, value_text, value_type,
  effective_from, effective_to, version, status,
  created_by, approved_by, approved_at, approval_reference
)
VALUES (
  'procurement.options', 'Procurement', 'Synthetic valid supplier policy',
  '{"procurement_methods":[],"purchasing_categories":[],"currencies":[],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}',
  'json', DATE '2026-01-01', DATE '2026-12-31', 9001, 'active',
  'cccccccc-1000-4000-8000-000000000001',
  'cccccccc-1000-4000-8000-000000000001',
  now(), 'SYNTHETIC-PROCUREMENT-POLICY'
);

DO $assert_fail_closed_supplier_requirements$
DECLARE
  v_bad_values jsonb[] := ARRAY[
    '{"supplier_requirements":{}}'::jsonb,
    '{"supplier_requirements":{"require_email":null,"require_phone":false,"require_address":false,"require_tax_id":false}}'::jsonb,
    '{"supplier_requirements":{"require_email":"yes","require_phone":false,"require_address":false,"require_tax_id":false}}'::jsonb,
    '{"supplier_requirements":null}'::jsonb
  ];
  v_bad jsonb;
  v_index integer := 0;
  v_rejected boolean;
BEGIN
  IF private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2025-12-31'
  ) THEN
    RAISE EXCEPTION 'Supplier requirements passed without an effective Procurement policy.';
  END IF;

  IF NOT private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2026-06-01'
  ) THEN
    RAISE EXCEPTION 'Explicit false supplier requirements should permit omitted optional fields.';
  END IF;

  -- A configured true flag requires the corresponding supplier field.
  INSERT INTO public.institutional_policy_settings (
    setting_key, category, label, value_text, value_type,
    effective_from, effective_to, version, status,
    created_by, approved_by, approved_at, approval_reference
  )
  VALUES (
    'procurement.options', 'Procurement', 'Synthetic email-required policy',
    '{"procurement_methods":[],"purchasing_categories":[],"currencies":[],"supplier_requirements":{"require_email":true,"require_phone":false,"require_address":false,"require_tax_id":false}}',
    'json', DATE '2027-01-01', NULL, 9002, 'active',
    'cccccccc-1000-4000-8000-000000000001',
    'cccccccc-1000-4000-8000-000000000001',
    now(), 'SYNTHETIC-PROCUREMENT-POLICY-EMAIL'
  );

  IF private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2027-02-01'
  ) THEN
    RAISE EXCEPTION 'A required email field was accepted when empty.';
  END IF;

  IF NOT private.procurement_supplier_requirements_met(
    'supplier@example.invalid', NULL, NULL, NULL, DATE '2027-02-01'
  ) THEN
    RAISE EXCEPTION 'A present required email field was rejected.';
  END IF;

  -- Malformed active policy versions must be rejected at the activation
  -- boundary, not interpreted as "not required" by supplier creation.
  FOREACH v_bad IN ARRAY v_bad_values
  LOOP
    v_index := v_index + 1;
    v_rejected := false;
    BEGIN
      INSERT INTO public.institutional_policy_settings (
        setting_key, category, label, value_text, value_type,
        effective_from, version, status,
        created_by, approved_by, approved_at, approval_reference
      )
      VALUES (
        'procurement.options', 'Procurement', 'Synthetic malformed policy',
        v_bad::text, 'json', DATE '2030-01-01', 9100 + v_index, 'active',
        'cccccccc-1000-4000-8000-000000000001',
        'cccccccc-1000-4000-8000-000000000001',
        now(), 'SYNTHETIC-MALFORMED-POLICY'
      );
    EXCEPTION WHEN check_violation THEN
      v_rejected := true;
    END;
    IF NOT v_rejected THEN
      RAISE EXCEPTION 'Malformed active Procurement supplier policy % was accepted.', v_index;
    END IF;
  END LOOP;
END;
$assert_fail_closed_supplier_requirements$;

ROLLBACK;
