-- Local-only synthetic regression assertions for the Phase 5B.1 foundation.
-- Run with psql against a disposable database after all migrations.
-- Every fixture and temporary helper is created within one rollback transaction.
\set ON_ERROR_STOP on

BEGIN;

CREATE FUNCTION pg_temp.assert_sql_error(
  p_statement text,
  p_expected_state text,
  p_expected_message text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
AS $function$
DECLARE
  v_state text;
  v_message text;
BEGIN
  BEGIN
    EXECUTE p_statement;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
      v_state = RETURNED_SQLSTATE,
      v_message = MESSAGE_TEXT;
    IF v_state <> p_expected_state
       OR (p_expected_message IS NOT NULL AND v_message <> p_expected_message) THEN
      RAISE EXCEPTION 'Expected SQLSTATE % and message %, got SQLSTATE % and message %',
        p_expected_state, p_expected_message, v_state, v_message;
    END IF;
    RETURN;
  END;

  RAISE EXCEPTION 'Expected SQLSTATE % for statement, but it succeeded: %',
    p_expected_state, p_statement;
END;
$function$;

DO $assert_security_contract$
DECLARE
  v_table text;
  v_column record;
  v_privilege text;
  v_role text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'organizational_unit_types', 'organizational_units', 'organizational_unit_versions'
  ] LOOP
    IF NOT (SELECT relrowsecurity AND relforcerowsecurity
            FROM pg_class WHERE oid = format('public.%I', v_table)::regclass) THEN
      RAISE EXCEPTION '% must have enabled and forced RLS', v_table;
    END IF;

    IF EXISTS (SELECT 1 FROM pg_policy
               WHERE polrelid = format('public.%I', v_table)::regclass) THEN
      RAISE EXCEPTION '% should have no RLS policies', v_table;
    END IF;

    FOREACH v_privilege IN ARRAY ARRAY[
      'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
    ] LOOP
      FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
        IF has_table_privilege(v_role, format('public.%I', v_table), v_privilege) THEN
          RAISE EXCEPTION '% has unexpected effective % privilege on %',
            v_role, v_privilege, v_table;
        END IF;
      END LOOP;
    END LOOP;

    -- Effective column checks account for direct, inherited, and PUBLIC grants.
    FOR v_column IN
      SELECT a.attname
      FROM pg_attribute a
      WHERE a.attrelid = format('public.%I', v_table)::regclass
        AND a.attnum > 0 AND NOT a.attisdropped
    LOOP
      FOREACH v_privilege IN ARRAY ARRAY['SELECT', 'INSERT', 'UPDATE', 'REFERENCES'] LOOP
        FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
          IF has_column_privilege(
            v_role, format('public.%I', v_table), v_column.attname, v_privilege
          ) THEN
            RAISE EXCEPTION '% has unexpected effective column % privilege on %.%',
              v_role, v_privilege, v_table, v_column.attname;
          END IF;
        END LOOP;
      END LOOP;
    END LOOP;

    -- Explicit PUBLIC ACL entries are forbidden even if no current client role
    -- happens to inherit them.
    IF EXISTS (
      SELECT 1
      FROM pg_class c
      CROSS JOIN LATERAL aclexplode(c.relacl) acl
      WHERE c.oid = format('public.%I', v_table)::regclass
        AND acl.grantee = 0
    ) OR EXISTS (
      SELECT 1
      FROM pg_attribute a
      CROSS JOIN LATERAL aclexplode(a.attacl) acl
      WHERE a.attrelid = format('public.%I', v_table)::regclass
        AND a.attnum > 0 AND NOT a.attisdropped
        AND acl.grantee = 0
    ) THEN
      RAISE EXCEPTION 'PUBLIC has an explicit table or column grant on %', v_table;
    END IF;
  END LOOP;

  IF EXISTS (SELECT 1 FROM public.organizational_unit_types)
     OR EXISTS (SELECT 1 FROM public.organizational_units)
     OR EXISTS (SELECT 1 FROM public.organizational_unit_versions) THEN
    RAISE EXCEPTION 'B1 identity tables must be empty before synthetic fixtures';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.permissions
    WHERE lower(module) LIKE 'org%'
  ) OR EXISTS (
    SELECT 1
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE lower(p.module) LIKE 'org%'
  ) THEN
    RAISE EXCEPTION 'B1 must not define organizational permissions or role assignments';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.organizational_unit_versions'::regclass
      AND contype = 'f'
      AND conname IN (
        'organizational_unit_versions_unit_fkey',
        'organizational_unit_versions_type_fkey',
        'organizational_unit_versions_parent_fkey',
        'organizational_unit_versions_recorded_by_fkey'
      )
      AND confdeltype <> 'r'
  ) OR (
    SELECT count(*) FROM pg_constraint
    WHERE conrelid = 'public.organizational_unit_versions'::regclass
      AND contype = 'f'
      AND conname IN (
        'organizational_unit_versions_unit_fkey',
        'organizational_unit_versions_type_fkey',
        'organizational_unit_versions_parent_fkey',
        'organizational_unit_versions_recorded_by_fkey'
      )
  ) <> 4 THEN
    RAISE EXCEPTION 'B1 unit/type/parent/actor references must be RESTRICT foreign keys';
  END IF;
END;
$assert_security_contract$;

-- Prove direct client access is denied under real Postgres role contexts.
SET LOCAL ROLE anon;
DO $assert_anon_client_denied$
DECLARE v_table text; v_statement text;
BEGIN
  IF current_user <> 'anon' THEN
    RAISE EXCEPTION 'anon check is running as %', current_user;
  END IF;
  FOREACH v_table IN ARRAY ARRAY[
    'organizational_unit_types', 'organizational_units', 'organizational_unit_versions'
  ] LOOP
    FOREACH v_statement IN ARRAY ARRAY[
      format('SELECT count(*) FROM public.%I', v_table),
      format('INSERT INTO public.%I DEFAULT VALUES', v_table),
      format('UPDATE public.%I SET id = id', v_table),
      format('DELETE FROM public.%I', v_table),
      format('TRUNCATE public.%I', v_table)
    ] LOOP
      PERFORM pg_temp.assert_sql_error(v_statement, '42501');
    END LOOP;
  END LOOP;
END;
$assert_anon_client_denied$;
RESET ROLE;

SET LOCAL ROLE authenticated;
DO $assert_authenticated_client_denied$
DECLARE v_table text; v_statement text;
BEGIN
  IF current_user <> 'authenticated' THEN
    RAISE EXCEPTION 'authenticated check is running as %', current_user;
  END IF;
  FOREACH v_table IN ARRAY ARRAY[
    'organizational_unit_types', 'organizational_units', 'organizational_unit_versions'
  ] LOOP
    FOREACH v_statement IN ARRAY ARRAY[
      format('SELECT count(*) FROM public.%I', v_table),
      format('INSERT INTO public.%I DEFAULT VALUES', v_table),
      format('UPDATE public.%I SET id = id', v_table),
      format('DELETE FROM public.%I', v_table),
      format('TRUNCATE public.%I', v_table)
    ] LOOP
      PERFORM pg_temp.assert_sql_error(v_statement, '42501');
    END LOOP;
  END LOOP;
END;
$assert_authenticated_client_denied$;
RESET ROLE;

DO $assert_synthetic_invariants$
DECLARE
  v_type_root uuid := gen_random_uuid();
  v_type_child uuid := gen_random_uuid();
  v_unit_root uuid := gen_random_uuid();
  v_unit_middle uuid := gen_random_uuid();
  v_unit_leaf uuid := gen_random_uuid();
  v_root_v1 uuid := gen_random_uuid();
  v_root_v2 uuid := gen_random_uuid();
  v_middle_v1 uuid := gen_random_uuid();
  v_middle_v2 uuid := gen_random_uuid();
  v_leaf_v1 uuid := gen_random_uuid();
  v_leaf_v2 uuid := gen_random_uuid();
  v_original_middle_code text;
  v_original_middle_name text;
  v_original_parent uuid;
  v_original_recorded_at timestamptz;
  v_original_recorded_by uuid;
BEGIN
  -- Unenumerated, data-defined types remain supported without schema changes.
  INSERT INTO public.organizational_unit_types (id, type_code, display_name)
  VALUES (v_type_root, 'SYNTH-ROOT-' || v_type_root::text, 'Synthetic root class');
  INSERT INTO public.organizational_unit_types (id, type_code, display_name)
  VALUES (v_type_child, 'SYNTH-CHILD-' || v_type_child::text, 'Synthetic child class');
  INSERT INTO public.organizational_units (id)
  VALUES (v_unit_root), (v_unit_middle), (v_unit_leaf);

  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name)
  VALUES (v_root_v1, v_unit_root, v_type_root, 'ROOT-1', 'Synthetic root v1');
  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name)
  VALUES (v_root_v2, v_unit_root, v_type_root, 'ROOT-2', 'Synthetic root v2');
  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name,
     parent_version_id)
  VALUES (v_middle_v1, v_unit_middle, v_type_root, 'MID-1', 'Synthetic middle v1', v_root_v1);

  SELECT unit_code, unit_name, parent_version_id, recorded_at, recorded_by
  INTO v_original_middle_code, v_original_middle_name, v_original_parent,
       v_original_recorded_at, v_original_recorded_by
  FROM public.organizational_unit_versions WHERE id = v_middle_v1;

  -- A later structural snapshot keeps the same stable identity. Previous
  -- snapshots, values, and parent links remain unchanged.
  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name,
     parent_version_id)
  VALUES (v_middle_v2, v_unit_middle, v_type_root, 'MID-2', 'Synthetic middle v2', v_root_v2);

  IF NOT EXISTS (
    SELECT 1 FROM public.organizational_unit_versions
    WHERE id = v_middle_v1
      AND organizational_unit_id = v_unit_middle
      AND unit_code IS NOT DISTINCT FROM v_original_middle_code
      AND unit_name = v_original_middle_name
      AND parent_version_id IS NOT DISTINCT FROM v_original_parent
      AND recorded_at = v_original_recorded_at
      AND recorded_by IS NOT DISTINCT FROM v_original_recorded_by
  ) THEN
    RAISE EXCEPTION 'adding a later version changed the historical snapshot';
  END IF;
  IF (SELECT count(*) FROM public.organizational_unit_versions
      WHERE organizational_unit_id = v_unit_middle) <> 2 THEN
    RAISE EXCEPTION 'stable identity did not retain both versions';
  END IF;

  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name,
     parent_version_id)
  VALUES (v_leaf_v1, v_unit_leaf, v_type_child, 'LEAF-1', 'Synthetic leaf v1', v_middle_v1);
  INSERT INTO public.organizational_unit_versions
    (id, organizational_unit_id, organizational_unit_type_id, unit_code, unit_name,
     parent_version_id)
  VALUES (v_leaf_v2, v_unit_leaf, v_type_child, 'LEAF-2', 'Synthetic leaf v2', v_middle_v2);

  -- Verify valid depth-three structures and versioned re-parenting.
  IF NOT EXISTS (
    SELECT 1 FROM public.organizational_unit_versions leaf
    JOIN public.organizational_unit_versions middle ON middle.id = leaf.parent_version_id
    JOIN public.organizational_unit_versions root ON root.id = middle.parent_version_id
    WHERE leaf.id = v_leaf_v1 AND middle.id = v_middle_v1 AND root.id = v_root_v1
  ) OR NOT EXISTS (
    SELECT 1 FROM public.organizational_unit_versions leaf
    JOIN public.organizational_unit_versions middle ON middle.id = leaf.parent_version_id
    JOIN public.organizational_unit_versions root ON root.id = middle.parent_version_id
    WHERE leaf.id = v_leaf_v2 AND middle.id = v_middle_v2 AND root.id = v_root_v2
  ) THEN
    RAISE EXCEPTION 'valid multi-level parent-version relationships were not retained';
  END IF;

  -- Nonblank checks and uniqueness must reject the intended bad values.
  PERFORM pg_temp.assert_sql_error(
    $$INSERT INTO public.organizational_unit_types (type_code, display_name)
      VALUES ('  ', 'Synthetic blank code')$$,
    '23514'
  );
  PERFORM pg_temp.assert_sql_error(
    $$INSERT INTO public.organizational_unit_types (type_code, display_name)
      VALUES ('SYNTH-BLANK-NAME-' || gen_random_uuid()::text, '  ')$$,
    '23514'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_types (type_code, display_name) VALUES (%L, %L)',
      'SYNTH-ROOT-' || v_type_root::text,
      'Synthetic duplicate type'
    ),
    '23505'
  );

  -- All version FKs reject missing unit, type, and parent identities.
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name) VALUES (%L, %L, %L)',
      gen_random_uuid(), v_type_root, 'Synthetic missing unit'
    ),
    '23503'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name) VALUES (%L, %L, %L)',
      v_unit_middle, gen_random_uuid(), 'Synthetic missing type'
    ),
    '23503'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name, recorded_by) VALUES (%L, %L, %L, %L)',
      v_unit_middle, v_type_root, 'Synthetic missing actor', gen_random_uuid()
    ),
    '23503'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name, parent_version_id) VALUES (%L, %L, %L, %L)',
      v_unit_middle, v_type_root, 'Synthetic missing parent', gen_random_uuid()
    ),
    '23503'
  );

  -- Cycle checks are trigger-specific: require the trigger's SQLSTATE and exact
  -- error message so an unrelated constraint failure cannot make this pass.
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name, parent_version_id) VALUES (%L, %L, %L, %L)',
      v_unit_middle, v_type_root, 'Synthetic own-ancestor cycle', v_leaf_v1
    ),
    'P0001',
    'An organizational unit version cannot be its own ancestor.'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'INSERT INTO public.organizational_unit_versions (organizational_unit_id, organizational_unit_type_id, unit_name, parent_version_id) VALUES (%L, %L, %L, %L)',
      v_unit_root, v_type_root, 'Synthetic cross-snapshot cycle', v_leaf_v2
    ),
    'P0001',
    'An organizational unit version cannot be its own ancestor.'
  );

  -- Immutable type/version triggers must be the actual rejection source.
  PERFORM pg_temp.assert_sql_error(
    format(
      'UPDATE public.organizational_unit_types SET display_name = %L WHERE id = %L',
      'Synthetic changed type', v_type_root
    ),
    'P0001',
    'Organizational unit types are immutable; append a new type record.'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'DELETE FROM public.organizational_unit_types WHERE id = %L', v_type_root
    ),
    'P0001',
    'Organizational unit types are immutable; append a new type record.'
  );
  PERFORM pg_temp.assert_sql_error(
    format(
      'UPDATE public.organizational_unit_versions SET unit_name = %L WHERE id = %L',
      'Synthetic changed snapshot', v_middle_v1
    ),
    'P0001',
    'Organizational unit snapshots are immutable; append a new snapshot.'
  );
  PERFORM pg_temp.assert_sql_error(
    format('DELETE FROM public.organizational_unit_versions WHERE id = %L', v_middle_v1),
    'P0001',
    'Organizational unit snapshots are immutable; append a new snapshot.'
  );

  -- Stable-unit deletion is blocked by its RESTRICT version FK.
  PERFORM pg_temp.assert_sql_error(
    format('DELETE FROM public.organizational_units WHERE id = %L', v_unit_middle),
    '23503'
  );
END;
$assert_synthetic_invariants$;

ROLLBACK;
