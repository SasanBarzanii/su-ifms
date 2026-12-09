-- Standalone local-only regression validation.
-- Run with psql against the disposable local Supabase database after migrations.
-- A synthetic audit row with id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa must be
-- inserted before applying the privilege migration. The assertion checks its
-- ID, action, module, and description after migration.
\set ON_ERROR_STOP on

BEGIN;

DO $assert_privilege_matrix$
DECLARE
  v_privilege text;
BEGIN
  IF has_table_privilege('anon', 'public.audit_logs', 'SELECT')
     OR has_table_privilege('anon', 'public.audit_logs', 'INSERT')
     OR has_table_privilege('anon', 'public.audit_logs', 'UPDATE')
     OR has_table_privilege('anon', 'public.audit_logs', 'DELETE')
     OR has_table_privilege('anon', 'public.audit_logs', 'TRUNCATE')
     OR has_table_privilege('anon', 'public.audit_logs', 'REFERENCES')
     OR has_table_privilege('anon', 'public.audit_logs', 'TRIGGER')
     OR has_table_privilege('anon', 'public.audit_logs', 'MAINTAIN') THEN
    RAISE EXCEPTION 'anon has an effective audit_logs privilege';
  END IF;

  FOREACH v_privilege IN ARRAY ARRAY[
    'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
  ] LOOP
    IF has_table_privilege('authenticated', 'public.audit_logs', v_privilege) THEN
      RAISE EXCEPTION 'authenticated unexpectedly has % on audit_logs', v_privilege;
    END IF;
  END LOOP;

  IF NOT has_table_privilege('authenticated', 'public.audit_logs', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated is missing SELECT on audit_logs';
  END IF;

  FOREACH v_privilege IN ARRAY ARRAY[
    'INSERT', 'SELECT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
  ] LOOP
    IF NOT has_table_privilege('service_role', 'public.audit_logs', v_privilege) THEN
      RAISE EXCEPTION 'service_role privilege % changed or is missing', v_privilege;
    END IF;
  END LOOP;

  IF NOT (SELECT relrowsecurity AND NOT relforcerowsecurity
          FROM pg_class WHERE oid = 'public.audit_logs'::regclass) THEN
    RAISE EXCEPTION 'audit_logs RLS mode changed unexpectedly';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_policy
    WHERE polrelid = 'public.audit_logs'::regclass
      AND polname = 'audit_logs_select_permission'
      AND polcmd = 'r'
      AND 'authenticated'::regrole = ANY (polroles)
      AND pg_get_expr(polqual, polrelid) LIKE '%has_permission%audit%view%'
  ) THEN
    RAISE EXCEPTION 'existing audit.view SELECT policy is missing or changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.audit_logs'::regclass
      AND tgname = 'audit_logs_immutable'
      AND tgenabled = 'O'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'audit_logs immutable trigger is missing or disabled';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    WHERE p.oid = 'public.record_accounting_audit()'::regprocedure
      AND p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proconfig @> ARRAY['search_path=""']
      AND has_table_privilege('postgres', 'public.audit_logs', 'INSERT')
  ) THEN
    RAISE EXCEPTION 'SECURITY DEFINER audit writer contract changed';
  END IF;
END;
$assert_privilege_matrix$;

-- Seed only disposable, synthetic authorization fixtures. The enclosing
-- transaction rolls them back after checks.
INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'authenticated', 'authenticated',
  'audit-hardening-test@example.invalid', '', '{}'::jsonb, '{}'::jsonb,
  now(), now()
);

INSERT INTO public.permissions (module, action, description)
VALUES
  ('audit', 'view', 'Synthetic local audit privilege test'),
  ('accounting', 'view', 'Synthetic local audit trigger test'),
  ('accounting', 'create', 'Synthetic local audit trigger test'),
  ('accounting', 'edit', 'Synthetic local audit trigger test'),
  ('accounting', 'delete', 'Synthetic local audit trigger test')
ON CONFLICT (module, action) DO NOTHING;

INSERT INTO public.roles (name, description)
VALUES ('audit-hardening-test-role', 'Synthetic local-only test role');

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.name = 'audit-hardening-test-role'
  AND (p.module, p.action) IN (
    ('audit', 'view'), ('accounting', 'view'), ('accounting', 'create'),
    ('accounting', 'edit'), ('accounting', 'delete')
  );

INSERT INTO public.user_roles (user_id, role_id)
SELECT 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', r.id
FROM public.roles r
WHERE r.name = 'audit-hardening-test-role';

-- Verify the pre-migration synthetic record retains its expected key fields.
DO $assert_preserved_record$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      AND action = 'PRESERVATION_SENTINEL'
      AND module = 'local_validation'
      AND description = 'Synthetic row created before privilege migration'
  ) THEN
    RAISE EXCEPTION 'pre-migration synthetic audit row is missing or changed';
  END IF;
END;
$assert_preserved_record$;

SET LOCAL ROLE anon;
DO $assert_anon_denied$
DECLARE
  v_denied boolean;
BEGIN
  IF current_user <> 'anon' THEN
    RAISE EXCEPTION 'anon test is running as %', current_user;
  END IF;

  v_denied := false;
  BEGIN
    EXECUTE 'SELECT count(*) FROM public.audit_logs';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'anon SELECT unexpectedly succeeded'; END IF;

  v_denied := false;
  BEGIN
    EXECUTE 'TRUNCATE public.audit_logs';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'anon TRUNCATE unexpectedly succeeded'; END IF;
END;
$assert_anon_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
DO $assert_authenticated_without_audit_view$
DECLARE
  v_rows bigint;
  v_denied boolean;
  v_statement text;
BEGIN
  IF current_user <> 'authenticated' THEN
    RAISE EXCEPTION 'authenticated test is running as %', current_user;
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', true);
  SELECT count(*) INTO v_rows FROM public.audit_logs;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'authenticated without audit.view saw % audit rows', v_rows;
  END IF;

  FOREACH v_statement IN ARRAY ARRAY[
    'INSERT INTO public.audit_logs (action, module) VALUES (''TEST'', ''local'')',
    'UPDATE public.audit_logs SET description = ''changed'' WHERE id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''',
    'DELETE FROM public.audit_logs WHERE id = ''aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa''',
    'TRUNCATE public.audit_logs'
  ] LOOP
    v_denied := false;
    BEGIN
      EXECUTE v_statement;
    EXCEPTION WHEN insufficient_privilege THEN
      v_denied := true;
    END;
    IF NOT v_denied THEN
      RAISE EXCEPTION 'authenticated statement unexpectedly succeeded: %', v_statement;
    END IF;
  END LOOP;

  IF has_table_privilege(current_user, 'public.audit_logs', 'REFERENCES')
     OR has_table_privilege(current_user, 'public.audit_logs', 'TRIGGER')
     OR has_table_privilege(current_user, 'public.audit_logs', 'MAINTAIN') THEN
    RAISE EXCEPTION 'authenticated has an unexpected REFERENCES/TRIGGER/MAINTAIN privilege';
  END IF;
END;
$assert_authenticated_without_audit_view$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $assert_authenticated_with_audit_view_and_trigger_write$
DECLARE
  v_visible boolean;
  v_account_id uuid;
  v_event_count integer;
BEGIN
  IF current_user <> 'authenticated' THEN
    RAISE EXCEPTION 'authorized authenticated test is running as %', current_user;
  END IF;
  IF auth.uid() <> 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid
     OR NOT public.has_permission('accounting', 'view')
     OR NOT public.has_permission('accounting', 'create')
     OR NOT public.has_permission('accounting', 'edit')
     OR NOT public.has_permission('accounting', 'delete') THEN
    RAISE EXCEPTION 'synthetic accounting permissions or JWT user context are unavailable';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  ) INTO v_visible;
  IF NOT v_visible THEN RAISE EXCEPTION 'audit.view user cannot read permitted sentinel row'; END IF;

  INSERT INTO public.chart_of_accounts (
    account_code, account_name, account_type, normal_balance, created_by
  ) VALUES (
    'LA-' || left(replace(gen_random_uuid()::text, '-', ''), 20),
    'Synthetic audit trigger test', 'asset', 'debit', auth.uid()
  ) RETURNING id INTO v_account_id;

  UPDATE public.chart_of_accounts
  SET description = 'Synthetic audit trigger update'
  WHERE id = v_account_id;

  DELETE FROM public.chart_of_accounts WHERE id = v_account_id;

  SELECT count(*) INTO v_event_count
  FROM public.audit_logs
  WHERE table_name = 'chart_of_accounts'
    AND record_id = v_account_id
    AND action IN ('INSERT', 'UPDATE', 'DELETE')
    AND user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

  IF v_event_count <> 3 THEN
    RAISE EXCEPTION 'expected 3 trigger audit rows, got %', v_event_count;
  END IF;
END;
$assert_authenticated_with_audit_view_and_trigger_write$;
RESET ROLE;

ROLLBACK;
