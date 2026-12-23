\set ON_ERROR_STOP on
BEGIN;
DO $operation_guards$
DECLARE tbl regclass; fn regprocedure;
BEGIN
 FOREACH tbl IN ARRAY ARRAY['private.expense_payment_fences'::regclass,'private.purchase_order_invoice_fences'::regclass] LOOP
  IF NOT EXISTS(SELECT FROM pg_class WHERE oid=tbl AND relrowsecurity AND relforcerowsecurity)
    OR has_table_privilege('authenticated',tbl,'INSERT')
    OR has_table_privilege('authenticated',tbl,'UPDATE')
    OR has_table_privilege('anon',tbl,'SELECT') THEN
   RAISE EXCEPTION 'Operation consistency fences must be private and enforce RLS.';
  END IF;
 END LOOP;
 FOREACH fn IN ARRAY ARRAY['private.bump_expense_payment_fence(uuid)'::regprocedure,'private.bump_purchase_order_invoice_fence(uuid)'::regprocedure] LOOP
  IF has_function_privilege('anon',fn,'EXECUTE') OR has_function_privilege('authenticated',fn,'EXECUTE') THEN
   RAISE EXCEPTION 'Operation consistency fence is directly executable.';
  END IF;
 END LOOP;
 -- Populated two-session workflow tests are executed by the separate
 -- financial-operation-concurrency-check.mjs in the owned disposable CI.
END
$operation_guards$;
ROLLBACK;
