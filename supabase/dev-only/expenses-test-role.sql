-- DEVELOPMENT ONLY. Do not run against hosted/production Supabase.
-- Run only in the SQL Editor for the local SU-IFMS development database.
-- This script creates a dedicated role; it does NOT assign the role to any user.
BEGIN;

DO $setup$
DECLARE
  v_role_id uuid;
  v_expected integer := 10;
  v_found integer;
BEGIN
  SELECT count(*) INTO v_found
  FROM public.permissions
  WHERE (module, action) IN (
    ('expenses','view'),
    ('expenses','create'),
    ('expenses','submit'),
    ('expenses','approve'),
    ('expenses','reject'),
    ('expenses','cancel'),
    ('expenses','pay'),
    ('expenses','view_audit'),
    ('procurement','view'),
    ('audit','view')
  );

  IF v_found <> v_expected THEN
    RAISE EXCEPTION 'Required permissions are missing. Apply the Expenses & Suppliers migration first.';
  END IF;

  INSERT INTO public.roles(name, description, is_system_role)
  VALUES (
    'Local Expenses Test Operator',
    'LOCAL DEVELOPMENT ONLY: temporary test role for the Expenses & Suppliers workflow.',
    false
  )
  ON CONFLICT (name) DO UPDATE
    SET description = EXCLUDED.description,
        is_system_role = false
  RETURNING id INTO v_role_id;

  -- Rebuild only this explicitly named local test role's permission set.
  DELETE FROM public.role_permissions WHERE role_id = v_role_id;

  INSERT INTO public.role_permissions(role_id, permission_id)
  SELECT v_role_id, p.id
  FROM public.permissions p
  WHERE (p.module, p.action) IN (
    ('expenses','view'),
    ('expenses','create'),
    ('expenses','submit'),
    ('expenses','approve'),
    ('expenses','reject'),
    ('expenses','cancel'),
    ('expenses','pay'),
    ('expenses','view_audit'),
    ('procurement','view'),
    ('audit','view')
  );

  RAISE NOTICE 'Created/updated Local Expenses Test Operator with % permissions. No users were assigned.', v_expected;
END;
$setup$;

COMMIT;
