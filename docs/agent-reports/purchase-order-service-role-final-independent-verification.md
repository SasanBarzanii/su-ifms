# Final Independent Verification: PO Service-Role Column Test

## Verdict: ACCEPT WITH LIMITATIONS

The final test implements the requested service-role column privilege coverage correctly. The nested loops are in `$assert_grants_and_policies$`, use the PostgreSQL function arguments in the correct order, cover 40 effective privilege combinations, and retain all eight service-role table-level checks. The previous task's captured `psql` output shows the strengthened SQL test completed through `ROLLBACK` without error.

The limitation is provenance: `supabase/tests/purchase_order_draft_status_hardening.sql` was already untracked before the strengthening task, so there is no Git baseline or ordinary tracked-file diff for it. I compared the final file with the pre-change content and patch present in the previous task context. The prior strengthening report also describes the final untracked status imprecisely, as noted below.

## Verified final SQL block

The complete test was read. Its assertion block contains:

```sql
DECLARE v_privilege text; v_column text;
BEGIN
  FOREACH v_privilege IN ARRAY ARRAY[
    'INSERT', 'SELECT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'
  ] LOOP
    IF has_table_privilege('service_role', 'public.purchase_orders', v_privilege) THEN
      RAISE EXCEPTION 'service_role % is inconsistent with the existing explicit revocation', v_privilege;
    END IF;
  END LOOP;
  FOREACH v_privilege IN ARRAY ARRAY[
    'SELECT', 'INSERT', 'UPDATE', 'REFERENCES'
  ] LOOP
    FOREACH v_column IN ARRAY ARRAY[
      'id', 'po_number', 'supplier_id', 'order_date', 'status', 'description',
      'created_by', 'created_at', 'updated_at', 'currency_code'
    ] LOOP
      IF has_column_privilege(
        'service_role', 'public.purchase_orders', v_column, v_privilege
      ) THEN
        RAISE EXCEPTION 'service_role has effective % on purchase_orders.%',
          v_privilege, v_column;
      END IF;
    END LOOP;
  END LOOP;
```

This is the exact contiguous declaration and service-role assertion section in the test; preceding and following assertions in the enclosing DO block are unchanged.

The declaration `v_column text` is valid PL/pgSQL and appears alongside the pre-existing `v_privilege text`. The current PO column list is exactly the test's ten-column list, which is also checked against `information_schema.columns` earlier in the same block. The supported column privilege list contains exactly `SELECT`, `INSERT`, `UPDATE`, and `REFERENCES`. `has_column_privilege(role, table, column, privilege)` receives `service_role`, `public.purchase_orders`, `v_column`, and `v_privilege` in the documented order. On an unexpected grant, the exception reports both `%` substitutions in privilege-then-column order.

The original table-level loop remains unchanged with all eight privileges: `INSERT`, `SELECT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN`.

## Comparison and scope

Git history cannot provide a before/after diff: the PO SQL test was already shown as untracked before the strengthening task. The pre-change full test content and exact small patch are present in the prior task conversation. Comparing those with the final file shows the only SQL change from that task is:

1. Adding `v_column text` to the declaration in `$assert_grants_and_policies$`.
2. Adding the nested 4-privilege × 10-column `has_column_privilege()` loop after the existing service-role table-level loop.

No other assertions, transaction boundaries, fixtures, role contexts, behavior checks, or rollback statements were weakened or changed in that patch. The prior task's local `psql` execution output showed all DO blocks completed and the final `ROLLBACK`; this read-only verification did not execute SQL again.

Current `git status --short` shows the PO SQL test and the related reports as untracked, alongside other pre-existing untracked Phase 5 work. `git diff --name-only` and `git diff --cached --name-only` are empty; that is expected for untracked files and does not prove unchanged contents. From the prior task's initial status, the PO SQL test was already untracked before the change. The task changed its contents without staging it and created the strengthening report. No tracked file is modified, and no file is staged.

### Discrepancy in the prior report

`purchase-order-service-role-column-test-strengthening.md` states: “Final Git status shows the existing untracked files plus the test and this report.” The status did include all those paths, but this wording suggests that both the test and report were newly added. The test was already untracked before this task; only its contents were strengthened. The report was newly created as a deliverable. This is a minor status-description inaccuracy, not a discrepancy in the test implementation or its validation result.

## Validation and limits

- Final test and strengthening report inspected in full; current Git status, branch, tracked diff names, and staged diff names inspected.
- The captured result from the prior task shows the PO regression test passed in a fresh disposable local Supabase project, executed the SQL assertions, and ended in `ROLLBACK`; synthetic PO/user/role/supplier counts were reported as zero afterward.
- This review ran no SQL, made no database changes, and did not access hosted Supabase. It did not rerun tests. Git cannot independently reconstruct untracked-file history, so the before/after content comparison relies on the prior task's displayed pre-change file and patch evidence.
- No file was staged, committed, pushed, or deployed during this verification. This is test verification only and makes no production-readiness or Phase 5 completion claim.
