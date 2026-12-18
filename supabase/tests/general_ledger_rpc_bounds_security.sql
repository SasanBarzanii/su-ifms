-- General Ledger RPC argument-boundary regression. Runs on a fresh disposable database.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
) VALUES (
  'bbbbbbbb-dd01-4000-8000-000000000001',
  'authenticated', 'authenticated', 'general-ledger-bounds@example.invalid',
  '', '{}'::jsonb, '{}'::jsonb, now(), now()
);

INSERT INTO public.permissions(module, action, description)
VALUES ('accounting', 'view', 'General Ledger RPC bounds regression')
ON CONFLICT (module, action) DO NOTHING;

INSERT INTO public.roles(name, description)
VALUES ('general-ledger-bounds-test', 'Synthetic General Ledger RPC bounds role');

INSERT INTO public.role_permissions(role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
JOIN public.permissions p ON p.module = 'accounting' AND p.action = 'view'
WHERE r.name = 'general-ledger-bounds-test';

INSERT INTO public.user_roles(user_id, role_id)
SELECT 'bbbbbbbb-dd01-4000-8000-000000000001', id
FROM public.roles
WHERE name = 'general-ledger-bounds-test';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-dd01-4000-8000-000000000001', true);

DO $bounded_rpc_arguments$
DECLARE
  v_case text;
  v_rejected boolean;
BEGIN
  IF NOT public.has_permission('accounting', 'view') THEN
    RAISE EXCEPTION 'Synthetic General Ledger viewer permission was not established.';
  END IF;

  FOR v_case IN
    SELECT unnest(ARRAY[
      'null_account',
      'null_limit',
      'null_offset',
      'oversized_limit',
      'oversized_offset',
      'reversed_date_range'
    ])
  LOOP
    v_rejected := false;
    BEGIN
      CASE v_case
        WHEN 'null_account' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            NULL, NULL, NULL, 1, 0
          );
        WHEN 'null_limit' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            '11111111-1111-4111-8111-111111111111', NULL, NULL, NULL, 0
          );
        WHEN 'null_offset' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            '11111111-1111-4111-8111-111111111111', NULL, NULL, 1, NULL
          );
        WHEN 'oversized_limit' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            '11111111-1111-4111-8111-111111111111', NULL, NULL, 102, 0
          );
        WHEN 'oversized_offset' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            '11111111-1111-4111-8111-111111111111', NULL, NULL, 1, 1000001
          );
        WHEN 'reversed_date_range' THEN
          PERFORM * FROM public.get_general_ledger_activity_page(
            '11111111-1111-4111-8111-111111111111',
            DATE '2026-12-31', DATE '2026-01-01', 1, 0
          );
      END CASE;
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM <> 'Invalid General Ledger page request.' THEN
        RAISE;
      END IF;
      v_rejected := true;
    END;

    IF NOT v_rejected THEN
      RAISE EXCEPTION 'General Ledger RPC accepted invalid arguments: %', v_case;
    END IF;
  END LOOP;

  -- The documented inclusive upper bounds remain accepted.
  PERFORM * FROM public.get_general_ledger_activity_page(
    '11111111-1111-4111-8111-111111111111', NULL, NULL, 101, 1000000
  );
END;
$bounded_rpc_arguments$;

RESET ROLE;
ROLLBACK;
