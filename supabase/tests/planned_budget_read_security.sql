-- Run with psql against a disposable local Supabase database after all
-- migrations. Fixtures and all access checks are rolled back.
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES
  ('bbbbbbbb-2000-4000-8000-000000000001', 'authenticated', 'authenticated',
   'budget-view@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('bbbbbbbb-2000-4000-8000-000000000002', 'authenticated', 'authenticated',
   'no-budget-view@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now());

INSERT INTO public.permissions (module, action, description)
VALUES
  ('budget', 'view', 'Synthetic local planned-budget read test'),
  ('accounting', 'view', 'Synthetic local planned-budget read test')
ON CONFLICT (module, action) DO NOTHING;

INSERT INTO public.roles (name, description)
VALUES ('planned-budget-view-test-role', 'Synthetic local-only budget test');

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE r.name = 'planned-budget-view-test-role'
  AND p.module = 'budget'
  AND p.action = 'view';

INSERT INTO public.user_roles (user_id, role_id)
SELECT 'bbbbbbbb-2000-4000-8000-000000000001', r.id
FROM public.roles r
WHERE r.name = 'planned-budget-view-test-role';

INSERT INTO public.chart_of_accounts (
  account_code, account_name, account_type, normal_balance, is_postable,
  is_active, created_by
)
VALUES
  ('LOCAL-BUDGET-PLAN-1', 'Synthetic planned budget account', 'expense', 'debit', true, true,
   'bbbbbbbb-2000-4000-8000-000000000001'),
  ('LOCAL-BUDGET-PLAN-2', 'Synthetic unreferenced account', 'expense', 'debit', true, true,
   'bbbbbbbb-2000-4000-8000-000000000001');

INSERT INTO public.budget_lines (financial_year, account_id, planned_amount, created_by)
SELECT 2099, id, 123.45, 'bbbbbbbb-2000-4000-8000-000000000001'
FROM public.chart_of_accounts
WHERE account_code = 'LOCAL-BUDGET-PLAN-1';

DO $assert_budget_read_contract$
DECLARE
  v_column text;
BEGIN
  IF NOT (SELECT relrowsecurity AND relforcerowsecurity
          FROM pg_class WHERE oid = 'public.budget_lines'::regclass) THEN
    RAISE EXCEPTION 'budget_lines must retain enabled and forced RLS';
  END IF;

  IF has_table_privilege('anon', 'public.budget_lines', 'SELECT')
     OR has_table_privilege('service_role', 'public.budget_lines', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.budget_lines', 'SELECT') THEN
    RAISE EXCEPTION 'budget_lines effective SELECT privileges changed';
  END IF;

  FOREACH v_column IN ARRAY ARRAY[
    'id', 'financial_year', 'account_id', 'planned_amount', 'created_by',
    'created_at', 'updated_at'
  ] LOOP
    IF has_column_privilege('anon', 'public.budget_lines', v_column, 'SELECT')
       OR has_column_privilege('service_role', 'public.budget_lines', v_column, 'SELECT')
       OR NOT has_column_privilege('authenticated', 'public.budget_lines', v_column, 'SELECT') THEN
      RAISE EXCEPTION 'budget_lines column SELECT privileges changed for %', v_column;
    END IF;
  END LOOP;

  IF NOT (SELECT relrowsecurity AND NOT relforcerowsecurity
          FROM pg_class WHERE oid = 'public.chart_of_accounts'::regclass) THEN
    RAISE EXCEPTION 'chart_of_accounts RLS mode changed unexpectedly';
  END IF;
  IF has_table_privilege('anon', 'public.chart_of_accounts', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.chart_of_accounts', 'SELECT')
     OR NOT has_table_privilege('service_role', 'public.chart_of_accounts', 'SELECT') THEN
    RAISE EXCEPTION 'chart_of_accounts effective SELECT privileges changed';
  END IF;

  FOREACH v_column IN ARRAY ARRAY[
    'id', 'account_code', 'account_name', 'account_name_ku', 'account_name_ar',
    'account_type', 'normal_balance', 'parent_id', 'description', 'is_postable',
    'is_active', 'created_by', 'created_at', 'updated_at'
  ] LOOP
    IF has_column_privilege('anon', 'public.chart_of_accounts', v_column, 'SELECT')
       OR NOT has_column_privilege('authenticated', 'public.chart_of_accounts', v_column, 'SELECT')
       OR NOT has_column_privilege('service_role', 'public.chart_of_accounts', v_column, 'SELECT') THEN
      RAISE EXCEPTION 'chart_of_accounts column SELECT privileges changed for %', v_column;
    END IF;
  END LOOP;

  IF has_function_privilege('anon',
       'public.list_planned_budget_account_labels()', 'EXECUTE')
     OR has_function_privilege('service_role',
       'public.list_planned_budget_account_labels()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.list_planned_budget_account_labels()', 'EXECUTE') THEN
    RAISE EXCEPTION 'planned-budget label function grants changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.list_planned_budget_account_labels()'::regprocedure
      AND p.prosecdef
      AND pg_get_userbyid(p.proowner) = 'postgres'
      AND p.proconfig @> ARRAY['search_path=""']
  ) THEN
    RAISE EXCEPTION 'planned-budget label function security contract changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.budget_lines'::regclass
      AND polname = 'budget_lines_select'
      AND polcmd = 'r'
      AND pg_get_expr(polqual, polrelid) LIKE '%budget%view%'
  ) THEN
    RAISE EXCEPTION 'existing budget.view RLS policy is missing or changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.chart_of_accounts'::regclass
      AND polname = 'coa_select_permission'
      AND polcmd = 'r'
      AND pg_get_expr(polqual, polrelid) LIKE '%accounting%view%'
  ) THEN
    RAISE EXCEPTION 'existing accounting.view COA SELECT policy is missing or changed';
  END IF;
END;
$assert_budget_read_contract$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-2000-4000-8000-000000000001', true);

DO $assert_budget_view_without_accounting_view$
DECLARE
  v_budget_rows bigint;
  v_label_rows bigint;
  v_label_code text;
  v_label_name text;
BEGIN
  IF NOT public.has_permission('budget', 'view')
     OR public.has_permission('accounting', 'view') THEN
    RAISE EXCEPTION 'fixture must have budget.view without accounting.view';
  END IF;

  SELECT count(*) INTO v_budget_rows
  FROM public.budget_lines
  WHERE financial_year = 2099;
  IF v_budget_rows <> 1 THEN
    RAISE EXCEPTION 'budget.view did not see exactly its planned row; saw %', v_budget_rows;
  END IF;

  -- Direct COA access stays protected by the existing accounting.view policy.
  IF EXISTS (
    SELECT 1 FROM public.chart_of_accounts
    WHERE account_code LIKE 'LOCAL-BUDGET-PLAN-%'
  ) THEN
    RAISE EXCEPTION 'budget.view unexpectedly bypassed chart-of-accounts RLS';
  END IF;

  SELECT count(*), min(labels.account_code), min(labels.account_name)
  INTO v_label_rows, v_label_code, v_label_name
  FROM public.list_planned_budget_account_labels() AS labels;

  IF v_label_rows <> 1
     OR v_label_code <> 'LOCAL-BUDGET-PLAN-1'
     OR v_label_name <> 'Synthetic planned budget account' THEN
    RAISE EXCEPTION 'label helper exposed unexpected rows or missed the referenced account';
  END IF;
END;
$assert_budget_view_without_accounting_view$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-2000-4000-8000-000000000002', true);
DO $assert_budget_access_denied_without_permission$
DECLARE
  v_rows bigint;
  v_rejected boolean := false;
BEGIN
  IF public.has_permission('budget', 'view') THEN
    RAISE EXCEPTION 'no-permission fixture unexpectedly has budget.view';
  END IF;

  SELECT count(*) INTO v_rows FROM public.budget_lines WHERE financial_year = 2099;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'authenticated user without budget.view saw % budget rows', v_rows;
  END IF;

  BEGIN
    PERFORM * FROM public.list_planned_budget_account_labels();
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'label function did not reject a user without budget.view';
  END IF;
END;
$assert_budget_access_denied_without_permission$;
RESET ROLE;

ROLLBACK;
