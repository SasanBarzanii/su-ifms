-- Standalone local-only regression validation.
-- Run with psql against the disposable local Supabase database after migrations.
-- A synthetic audit row with id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa must be
-- inserted before applying the privilege migration. Its complete row is
-- compared against the expected values below after migration and test writes.
-- Seed this exact row before that migration on a fresh disposable database:
-- INSERT INTO public.audit_logs
--   (id, user_id, action, module, table_name, record_id, description,
--    old_values, new_values, ip_address, created_at)
-- VALUES
--   ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', NULL, 'PRESERVATION_SENTINEL',
--    'local_validation', 'audit_logs_test',
--    'bbbbbbbb-aaaa-4bbb-8aaa-bbbbbbbbbbbb',
--    'Synthetic row created before privilege migration',
--    '{"before":"full-row-sentinel"}'::jsonb,
--    '{"after":"full-row-sentinel"}'::jsonb, '192.0.2.10'::inet,
--    TIMESTAMPTZ '2026-12-10 00:00:00+00');
\set ON_ERROR_STOP on

BEGIN;

DO $assert_privilege_matrix$
DECLARE
  v_privilege text;
  v_column text;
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

  IF has_table_privilege('authenticated', 'public.audit_logs', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated has blanket SELECT instead of audit metadata column grants';
  END IF;

  FOREACH v_privilege IN ARRAY ARRAY[
    'INSERT', 'SELECT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
  ] LOOP
    IF NOT has_table_privilege('service_role', 'public.audit_logs', v_privilege) THEN
      RAISE EXCEPTION 'service_role privilege % changed or is missing', v_privilege;
    END IF;
  END LOOP;

  -- Effective column checks include direct grants, role inheritance, and
  -- PUBLIC. Table-level grants imply the corresponding column privileges.
  FOR v_column IN
    SELECT a.attname::text
    FROM pg_attribute a
    WHERE a.attrelid = 'public.audit_logs'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped
  LOOP
    FOREACH v_privilege IN ARRAY ARRAY['SELECT', 'INSERT', 'UPDATE', 'REFERENCES'] LOOP
      IF has_column_privilege('anon', 'public.audit_logs', v_column, v_privilege) THEN
        RAISE EXCEPTION 'anon has effective % on audit_logs.%', v_privilege, v_column;
      END IF;

      IF has_column_privilege('authenticated', 'public.audit_logs', v_column, v_privilege)
         IS DISTINCT FROM (v_privilege = 'SELECT' AND v_column IN ('id','user_id','action','module','table_name','record_id','description','created_at')) THEN
        RAISE EXCEPTION 'authenticated effective % on audit_logs.% is inconsistent',
          v_privilege, v_column;
      END IF;

      IF NOT has_column_privilege('service_role', 'public.audit_logs', v_column, v_privilege) THEN
        RAISE EXCEPTION 'service_role is missing effective % on audit_logs.%',
          v_privilege, v_column;
      END IF;
    END LOOP;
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
      AND tgfoid = 'public.prevent_audit_log_changes()'::regprocedure
      AND (tgtype & 1) = 1   -- FOR EACH ROW
      AND (tgtype & 2) = 2   -- BEFORE
      AND (tgtype & 8) = 8   -- DELETE
      AND (tgtype & 16) = 16 -- UPDATE
      AND (tgtype & 4) = 0   -- no INSERT event
      AND (tgtype & 32) = 0  -- no TRUNCATE event
  ) THEN
    RAISE EXCEPTION 'audit_logs immutable trigger is missing, disabled, or misbound';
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

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_trigger t ON t.tgfoid = p.oid
    WHERE t.tgrelid = 'public.exchange_rates'::regclass
      AND t.tgname = 'exchange_rates_audit_insert'
      AND t.tgenabled = 'O'
      AND NOT t.tgisinternal
      AND p.oid = 'public.audit_exchange_rate_insert()'::regprocedure
      AND p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proconfig @> ARRAY['search_path=""']
      AND has_table_privilege('postgres', 'public.audit_logs', 'INSERT')
  ) THEN
    RAISE EXCEPTION 'SECURITY DEFINER exchange-rate audit trigger contract changed';
  END IF;
END;
$assert_privilege_matrix$;

-- The test executor is postgres, which has effective UPDATE/DELETE privileges.
-- Confirm the immutable trigger, rather than the client ACL, rejects both.
DO $assert_immutable_trigger_behavior$
DECLARE
  v_state text;
  v_message text;
  v_rejected boolean;
BEGIN
  IF NOT has_table_privilege(current_user, 'public.audit_logs', 'UPDATE')
     OR NOT has_table_privilege(current_user, 'public.audit_logs', 'DELETE') THEN
    RAISE EXCEPTION 'immutable-trigger test requires privileged UPDATE and DELETE';
  END IF;

  v_rejected := false;
  BEGIN
    UPDATE public.audit_logs
    SET description = 'Unexpected mutation'
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_message = MESSAGE_TEXT;
    IF v_state <> 'P0001'
       OR v_message <> 'Audit records cannot be modified or deleted.' THEN
      RAISE EXCEPTION 'unexpected UPDATE rejection: SQLSTATE %, message %', v_state, v_message;
    END IF;
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'privileged audit_logs UPDATE was not rejected by its immutable trigger';
  END IF;

  v_rejected := false;
  BEGIN
    DELETE FROM public.audit_logs
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE, v_message = MESSAGE_TEXT;
    IF v_state <> 'P0001'
       OR v_message <> 'Audit records cannot be modified or deleted.' THEN
      RAISE EXCEPTION 'unexpected DELETE rejection: SQLSTATE %, message %', v_state, v_message;
    END IF;
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'privileged audit_logs DELETE was not rejected by its immutable trigger';
  END IF;
END;
$assert_immutable_trigger_behavior$;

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
  ('accounting', 'delete', 'Synthetic local audit trigger test'),
  ('exchange_rates', 'manage', 'Synthetic local exchange-rate audit test')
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
    ('accounting', 'edit'), ('accounting', 'delete'), ('exchange_rates', 'manage')
  );

INSERT INTO public.user_roles (user_id, role_id)
SELECT 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', r.id
FROM public.roles r
WHERE r.name = 'audit-hardening-test-role';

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
  v_rate_id uuid;
  v_rate_audit_count integer;
BEGIN
  IF current_user <> 'authenticated' THEN
    RAISE EXCEPTION 'authorized authenticated test is running as %', current_user;
  END IF;
  IF auth.uid() <> 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid
     OR NOT public.has_permission('accounting', 'view')
     OR NOT public.has_permission('accounting', 'create')
     OR NOT public.has_permission('accounting', 'edit')
     OR NOT public.has_permission('accounting', 'delete')
     OR NOT public.has_permission('exchange_rates', 'manage') THEN
    RAISE EXCEPTION 'synthetic accounting permissions or JWT user context are unavailable';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
  ) INTO v_visible;
  IF NOT v_visible THEN RAISE EXCEPTION 'audit.view user cannot read permitted sentinel row'; END IF;

  INSERT INTO public.exchange_rates (
    currency_code, rate_to_iqd, rate_type, source, effective_date
  ) VALUES (
    'USD', 1500.125, 'synthetic_test', 'local rollback regression', DATE '2026-12-10'
  ) RETURNING id INTO v_rate_id;

  PERFORM set_config('test.audit_rate_id',v_rate_id::text,true);

  SELECT count(*) INTO v_rate_audit_count
  FROM public.audit_logs al
  WHERE al.user_id = auth.uid()
    AND al.action = 'INSERT'
    AND al.module = 'exchange_rates'
    AND al.table_name = 'exchange_rates'
    AND al.record_id = v_rate_id
    AND al.description = 'INSERT operation on exchange_rates';

  IF v_rate_audit_count <> 1 THEN
    RAISE EXCEPTION 'expected exactly one exchange-rate audit metadata row, got %',
      v_rate_audit_count;
  END IF;

  INSERT INTO public.chart_of_accounts (
    account_code, account_name, account_type, normal_balance
  ) VALUES (
    'LA-' || left(replace(gen_random_uuid()::text, '-', ''), 20),
    'Synthetic audit trigger test', 'asset', 'debit'
  ) RETURNING id INTO v_account_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts
    WHERE id = v_account_id AND created_by = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Chart of Accounts creator metadata was not derived from the authenticated user';
  END IF;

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

-- The privileged writer must still record the complete snapshot for internal evidence.
DO $assert_preserved_exchange_snapshot$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.audit_logs a JOIN public.exchange_rates er ON er.id=a.record_id
    WHERE er.id=current_setting('test.audit_rate_id')::uuid AND a.module='exchange_rates' AND a.action='INSERT'
      AND a.new_values=to_jsonb(er)) THEN
    RAISE EXCEPTION 'Privileged audit evidence lost the full exchange-rate snapshot';
  END IF;
END $assert_preserved_exchange_snapshot$;

-- Compare every audit_logs column to the known pre-migration sentinel values.
DO $assert_preserved_record$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.audit_logs
    WHERE id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      AND user_id IS NULL
      AND action = 'PRESERVATION_SENTINEL'
      AND module = 'local_validation'
      AND table_name IS NOT DISTINCT FROM 'audit_logs_test'::varchar
      AND record_id IS NOT DISTINCT FROM 'bbbbbbbb-aaaa-4bbb-8aaa-bbbbbbbbbbbb'::uuid
      AND description IS NOT DISTINCT FROM
        'Synthetic row created before privilege migration'::text
      AND old_values IS NOT DISTINCT FROM '{"before":"full-row-sentinel"}'::jsonb
      AND new_values IS NOT DISTINCT FROM '{"after":"full-row-sentinel"}'::jsonb
      AND ip_address IS NOT DISTINCT FROM '192.0.2.10'::inet
      AND created_at = TIMESTAMPTZ '2026-12-10 00:00:00+00'
  ) THEN
    RAISE EXCEPTION 'pre-migration synthetic audit sentinel is missing or any column changed';
  END IF;
END;
$assert_preserved_record$;

ROLLBACK;
