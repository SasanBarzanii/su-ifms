-- Run only against a fresh disposable local Supabase database after migrations.
\set ON_ERROR_STOP on
BEGIN;

DO $assert_r1_privileges$
DECLARE
  v_table text;
  v_privilege text;
  v_signature text;
  v_proc record;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'permissions', 'roles', 'role_permissions', 'user_roles', 'profiles'
  ] LOOP
    FOREACH v_privilege IN ARRAY ARRAY[
      'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'
    ] LOOP
      IF has_table_privilege('anon', format('public.%I', v_table), v_privilege) THEN
        RAISE EXCEPTION 'anon unexpectedly has % on %', v_privilege, v_table;
      END IF;
    END LOOP;
  END LOOP;

  FOREACH v_privilege IN ARRAY ARRAY['INSERT', 'DELETE', 'TRUNCATE'] LOOP
    IF has_table_privilege('authenticated', 'public.journal_entries', v_privilege) THEN
      RAISE EXCEPTION 'authenticated unexpectedly has % on journal_entries', v_privilege;
    END IF;
    IF has_table_privilege('authenticated', 'public.journal_entry_lines', 'INSERT') THEN
      RAISE EXCEPTION 'authenticated unexpectedly has direct journal line insertion';
    END IF;
  END LOOP;

  IF NOT has_function_privilege(
    'authenticated',
    'public.create_journal_entry(date,text,text,uuid,jsonb)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'authenticated lacks the supported journal creation RPC';
  END IF;
  IF has_function_privilege(
    'anon',
    'public.create_journal_entry(date,text,text,uuid,jsonb)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon can execute journal creation RPC';
  END IF;
  FOREACH v_signature IN ARRAY ARRAY[
    'public.create_journal_reversal(uuid,date,uuid,text,uuid)',
    'public.transition_accounting_period(uuid,text,text)'
  ] LOOP
    SELECT pg_get_userbyid(p.proowner) AS owner_name, p.proowner,
           p.prosecdef,
           p.proconfig, p.proacl, p.oid
      INTO v_proc
      FROM pg_proc p
     WHERE p.oid = to_regprocedure(v_signature);
    IF NOT FOUND OR v_proc.owner_name <> 'postgres' OR NOT v_proc.prosecdef
       OR NOT (v_proc.proconfig @> ARRAY['search_path=""']) THEN
      RAISE EXCEPTION '% must be postgres-owned SECURITY DEFINER with empty search_path', v_signature;
    END IF;
    IF NOT has_function_privilege('authenticated', v_proc.oid, 'EXECUTE')
       OR has_function_privilege('anon', v_proc.oid, 'EXECUTE')
       OR has_function_privilege('service_role', v_proc.oid, 'EXECUTE') THEN
      RAISE EXCEPTION '% execute grants are not restricted to authenticated', v_signature;
    END IF;
    IF EXISTS (
      SELECT 1 FROM aclexplode(COALESCE(v_proc.proacl, acldefault('f', v_proc.proowner))) acl
       WHERE acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
    ) THEN
      RAISE EXCEPTION 'PUBLIC retains execute on %', v_signature;
    END IF;
  END LOOP;
  IF has_function_privilege('authenticated', 'public.enforce_accounting_period_lifecycle()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.enforce_accounting_period_lifecycle()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.enforce_accounting_period_lifecycle()', 'EXECUTE') THEN
    RAISE EXCEPTION 'period lifecycle trigger function is client-executable';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc
          WHERE oid = 'public.create_journal_entry(date,text,text,uuid,jsonb)'::regprocedure) THEN
    RAISE EXCEPTION 'journal creation RPC is not SECURITY DEFINER';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.journal_entries'::regclass
      AND tgname = 'enforce_journal_transition_accounts'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'transition account validation trigger is missing';
  END IF;
  IF has_table_privilege('authenticated', 'public.audit_logs', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.audit_logs', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.audit_logs', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated can mutate accounting audit history';
  END IF;
  IF has_column_privilege('authenticated', 'public.chart_of_accounts', 'created_by', 'INSERT')
     OR has_column_privilege('authenticated', 'public.chart_of_accounts', 'created_at', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.journal_entries', 'created_by', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.accounting_periods', 'created_by', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated can write protected accounting metadata';
  END IF;
END;
$assert_r1_privileges$;

ROLLBACK;
