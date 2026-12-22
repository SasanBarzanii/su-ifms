-- Integrated regression: each Prompt 2 financial workflow has a checked API
-- boundary; its backing records are never available to REST table clients.
BEGIN;
DO $$
DECLARE
  qualified_name text;
  table_id regclass;
  function_id regprocedure;
  operation text;
  role_name text;
BEGIN
  FOREACH qualified_name IN ARRAY ARRAY[
    'public.payroll_policy_versions','public.payroll_compensations','public.payroll_salary_scales',
    'public.payroll_periods','public.payroll_runs','public.payroll_run_inputs','public.payroll_run_results',
    'public.payroll_result_lines','public.payroll_payments','private.payroll_scope_grants',
    'private.payroll_unit_mappings','private.payroll_attendance_links','private.payroll_attendance_consumption',
    'private.payroll_input_consumption','private.payroll_command_log',
    'private.payroll_finance_runs','private.payroll_financial_events','private.payroll_budget_effects',
    'private.expense_payment_corrections','private.expense_correction_steps',
    'private.procurement_invoice_allocations','private.procurement_invoice_match_evidence'
  ] LOOP
    table_id := to_regclass(qualified_name);
    IF table_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM pg_class WHERE oid=table_id AND relrowsecurity AND relforcerowsecurity
    ) THEN
      RAISE EXCEPTION 'Financial backing relation % missing or not under forced RLS', qualified_name;
    END IF;
    FOREACH role_name IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
      FOREACH operation IN ARRAY ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE'] LOOP
        IF has_table_privilege(role_name,table_id,operation) OR (
          operation IN ('SELECT','INSERT','UPDATE') AND has_any_column_privilege(role_name,table_id,operation)
        ) THEN
          RAISE EXCEPTION 'Unexpected direct % on % for %', operation,qualified_name,role_name;
        END IF;
      END LOOP;
    END LOOP;
  END LOOP;
  FOREACH qualified_name IN ARRAY ARRAY[
    'public.payroll_workspace(uuid,uuid)','public.payroll_workflow(uuid,text,jsonb)',
    'public.payroll_finance_workspace(uuid)','public.generate_payroll_source_journal(uuid,date)',
    'public.change_expense_correction(uuid,uuid,text,jsonb)',
    'public.generate_expense_correction_journals(uuid,uuid,uuid,date)',
    'public.read_expense_corrections(uuid,uuid,integer)',
    'public.record_expense_replacement_payment(uuid,uuid,uuid,numeric,text,date,text,text)',
    'public.read_procurement_invoice_match(uuid)','public.mutate_procurement_invoice_match(uuid,text,jsonb)',
    'public.attendance_ingest_biometric_batch(uuid,text,timestamp with time zone,timestamp with time zone,jsonb,text)'
  ] LOOP
    function_id := to_regprocedure(qualified_name);
    IF function_id IS NULL
      OR has_function_privilege('anon',function_id,'EXECUTE')
      OR has_function_privilege('service_role',function_id,'EXECUTE')
      OR NOT has_function_privilege('authenticated',function_id,'EXECUTE') THEN
      RAISE EXCEPTION 'Incorrect RPC access boundary for %',qualified_name;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM public.payroll_policy_versions)
    OR EXISTS (SELECT 1 FROM public.payroll_compensations)
    OR EXISTS (SELECT 1 FROM private.payroll_scope_grants) THEN
    RAISE EXCEPTION 'Do not seed compensation, policy, or access assignments in migrations';
  END IF;
END $$;
ROLLBACK;
