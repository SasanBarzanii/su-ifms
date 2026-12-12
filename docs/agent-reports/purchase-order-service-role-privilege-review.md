# Purchase-Order Service-Role Privilege Review

## Verdict: TEST STRENGTHENING RECOMMENDED

No current service-role privilege defect is evidenced by the checked-in migration chain. The regression test checks service-role table-level privileges but does not check service-role column privileges. Since PostgreSQL can grant column privileges independently of table privileges, adding effective column checks is meaningful coverage for the migration's explicit service-role revocation contract.

## Verified source facts

### Complete privilege history

Repository-wide migration search found three migrations affecting `purchase_orders` grants:

1. `20261207120000_phase_5a_suppliers_procurement.sql` first runs `REVOKE ALL ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated, service_role`, which includes the service role. It then grants table SELECT and column INSERT on `po_number`, `supplier_id`, `order_date`, `status`, and `description` to `authenticated`. It does not grant anything to `PUBLIC`, `anon`, or `service_role` after revoking them.
2. `20261208120000_phase_5_currency_exchange_foundation.sql` adds `currency_code` and grants column INSERT on that column to `authenticated` only.
3. `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql` revokes table-level INSERT and column INSERT (all ten current columns) from `PUBLIC`, `anon`, and `authenticated`, then grants authenticated INSERT on `po_number`, `supplier_id`, `order_date`, `description`, and `currency_code`. It does not mention `service_role`.

The PO schema columns in the current chain are `id`, `po_number`, `supplier_id`, `order_date`, `status`, `description`, `created_by`, `created_at`, `updated_at`, and `currency_code`. No migration grants table-level or column-level privileges on this table to `service_role`. The original explicit revocation from `service_role` remains in effect under the checked-in chain; the later currency and hardening migrations neither grant service-role privileges nor revoke them.

### Current test coverage

`supabase/tests/purchase_order_draft_status_hardening.sql` checks `service_role` with `has_table_privilege()` for all eight supported table privileges: `INSERT`, `SELECT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN`. It fails if any effective table-level privilege exists, matching the original explicit service-role revocation in the migration chain.

The test does **not** call `has_column_privilege()` for `service_role`. Its PUBLIC ACL inspection concerns INSERT grants and does not establish that service-role column ACLs are absent. Other column-level checks cover authenticated and anon clients, not the service role.

## Inheritance and PUBLIC effects

PostgreSQL's effective `has_table_privilege()` and `has_column_privilege()` checks account for privileges available through PUBLIC and role membership/inheritance, in addition to direct grants. Thus the proposed column checks would detect effective service-role column access even if it arrived indirectly. Explicit `pg_class`/`pg_attribute` ACL inspection can separately identify direct or PUBLIC ACL entries, but it is not required to detect effective access when the goal is to assert the role's usable privilege state.

RLS bypass is separate from SQL privileges: a role's `BYPASSRLS` attribute does not itself grant table or column privileges. Whether the deployed Supabase role membership graph adds privileges is a runtime catalog fact; this review did not inspect any live database.

## Recommended additional assertions

The following checks are compatible with PostgreSQL's `has_column_privilege()` signatures and the current ten-column schema. They should be added inside the existing `$assert_grants_and_policies$` block if the project chooses to strengthen the regression:

```sql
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

`v_column text` would need to be declared alongside the existing `v_privilege text`. The supported column privileges are SELECT, INSERT, UPDATE, and REFERENCES. DELETE, TRUNCATE, TRIGGER, and MAINTAIN are relation-level privileges and remain covered by the existing table-level loop. The current explicit table revocation makes all proposed column checks expect `false`; a table-level grant, inherited grant, or PUBLIC grant would also make the corresponding effective column check true.

Optionally, a catalog assertion can check for direct ACL entries granted specifically to the `service_role` OID on `purchase_orders` and each live `pg_attribute`. That is more diagnostic but can be brittle against catalog ACL representation and adds little beyond effective checks for this contract. If distinguishing *why* a privilege is available matters, inspect `aclexplode()` plus role memberships as a separate assertion rather than replacing the effective checks.

## Assessment and limits

- **Security defect:** none confirmed in the checked-in chain. The migrations revoke all table privileges from `service_role` at PO creation and later migrations do not add any.
- **Regression-test coverage gap:** confirmed. Separate column ACLs are not covered by the service-role table-privilege loop, although current source contains no column grants to that role.
- **Unnecessary testing:** no. The added loop would lock down the existing migration contract and catch an accidental future column grant or inherited/PUBLIC path.
- **Runtime verification:** not performed. This was source-only and read-only; no SQL was executed and no local or hosted database was inspected. A deployed environment could have role memberships or manual ACL changes outside this migration chain.
- **Compatibility:** the assertions are standard PostgreSQL privilege checks for this schema and align with the source's explicit `REVOKE ALL` from `service_role`. The project already expects no effective service-role table privileges in this test, so the column assertions do not introduce a new policy decision.

No migration or test was modified for this review. Existing workspace changes were left untouched; no database, staging area, branch, or remote was changed.
