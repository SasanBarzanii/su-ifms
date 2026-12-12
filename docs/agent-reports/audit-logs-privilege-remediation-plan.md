# Audit Logs Client Privilege Remediation Plan

## Purpose and scope

This report proposes an additive correction for excessive client privileges on `public.audit_logs`. It is based on the checked-in migration and application tests only. It does not establish the current hosted database grants. No migration was created, no SQL was executed, and no role, permission, accounting, or organizational behavior was changed.

## 1. Historical migration findings

The source of the table and relevant controls is `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql`.

### Table and RLS

`public.audit_logs` contains a UUID ID, optional user reference, action, module, optional table/record identifiers, description, old/new JSON values, optional IP address, and creation timestamp. The user reference points to `auth.users(id)` with `ON DELETE SET NULL`.

The baseline enables RLS and explicitly sets `NO FORCE ROW LEVEL SECURITY` for this table. It creates this SELECT policy for authenticated users:

```sql
USING (has_permission('audit', 'view'))
```

There is no INSERT, UPDATE, DELETE, or TRUNCATE policy for clients. RLS controls row access for supported commands; it does not replace table privileges and does not constrain `TRUNCATE`.

### Immutable audit-row trigger

The baseline defines `prevent_audit_log_changes()` as a trigger function that raises an exception. `audit_logs_immutable` invokes it `BEFORE DELETE OR UPDATE` on each row. It protects row-level UPDATE and DELETE attempts from succeeding, but it does not fire for `TRUNCATE`. The table privilege must therefore deny client truncation directly.

### Excessive table grants

After revoking previous privileges, the baseline grants:

```sql
GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.audit_logs TO anon;
GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.audit_logs TO authenticated;
```

The authenticated SELECT policy can filter reads, but it does not neutralize the other granted privileges. In particular, a role with `TRUNCATE` can remove all audit rows without a row policy or row trigger check. `REFERENCES`, `TRIGGER`, and `MAINTAIN` are unnecessary for ordinary audit reading and should not be available to these client roles.

The same migration grants `service_role` broad privileges on `audit_logs`. This proposal does not change them: no technical requirement to alter that role’s access has been demonstrated in this task.

## 2. How database-triggered audit inserts work

`record_accounting_audit()` is declared `SECURITY DEFINER`, has an empty fixed `search_path`, and writes to the fully qualified `public.audit_logs` table. It records INSERT, UPDATE, or DELETE events from source rows, including actor from `auth.uid()`, module `accounting`, source table, record ID, and old/new row JSON where available.

The function owner is explicitly changed to `postgres`. Its function EXECUTE privilege is revoked from client roles and granted to `postgres`. The function is attached to accounting tables as an AFTER-row trigger. A caller’s table privilege on `audit_logs` is not needed for the source-table trigger to call this function. Under trigger execution, the SECURITY DEFINER function operates with its owner’s privileges; the owner’s existing INSERT privilege allows the audit row to be written. The table is `NO FORCE ROW LEVEL SECURITY`, so its table owner is not forced through client RLS policies. The privilege correction should leave the function, its owner, source triggers, and RLS mode unchanged.

The correction must be tested, rather than assumed, because a future change to function ownership, `SECURITY DEFINER`, table ownership, or RLS FORCE status could alter this behavior.

## 3. Proposed additive migration design

Do not edit the historical baseline. Add one timestamped migration after the current migration chain, with a name such as:

`supabase/migrations/<timestamp>_audit_logs_client_privilege_hardening.sql`

The intended privilege delta is:

```sql
REVOKE ALL PRIVILEGES ON TABLE public.audit_logs
  FROM anon, authenticated;

GRANT SELECT ON TABLE public.audit_logs TO authenticated;
```

This is a design sketch only and has not been executed. Before implementation, check for inherited privileges, grants to `PUBLIC`, default privileges, role memberships, and object ownership in the target migration environment. The historical source revokes table grants from `PUBLIC` and gives the client roles the explicit grants above; no later checked-in migration changes those table grants. A privilege check should still verify the effective result instead of relying solely on direct ACL text.

Expected client privileges after migration:

| Role | Table privileges intended | Row-level result |
|---|---|---|
| `anon` | None | Cannot select or truncate. |
| `authenticated` | SELECT only | Existing `audit.view` policy determines which rows are visible; without that permission, SELECT returns no rows. No client write or table-maintenance privilege. |
| `service_role` | Unchanged from existing grants | Not assessed or modified by this proposal. |
| Database trigger owner (`postgres` per current function definition) | Unchanged | Retains ability to insert trigger-generated audit records. |

The migration should not alter the audit table, its policy, immutable trigger, audit function, accounting triggers, role assignments, permissions, or data. It should not add a new permission or assign `audit.view` to any real role.

## 4. PostgreSQL privilege and RLS interactions to test

1. **ACL before RLS:** a user needs the table privilege for a command before RLS can permit rows. Authenticated SELECT should have the SELECT grant and then be filtered by `audit_logs_select_permission`.
2. **RLS is row-oriented:** the existing SELECT policy does not make `TRUNCATE` safe. `TRUNCATE` is a table privilege/operation and bypasses row filtering and row-level triggers.
3. **Missing SELECT authorization:** with SELECT privilege but no `audit.view`, authenticated access should succeed at the SQL command level but return zero visible rows. The current policy is permissive and should be confirmed in local execution.
4. **No client write privilege:** `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, and `TRIGGER` must fail at the privilege check for authenticated; anon has no table access. UPDATE/DELETE trigger errors are not a substitute for privilege denial.
5. **SECURITY DEFINER trigger path:** client privilege revocation must not prevent a normal operation on an audited accounting source table from appending an `audit_logs` record through `record_accounting_audit()`.
6. **Function execution:** trigger functions are invoked through triggers. Their EXECUTE ACL and function owner must remain as currently defined; do not grant `record_accounting_audit()` to authenticated or anon as a substitute.
7. **Role context:** tests must connect/set role as `anon` and `authenticated`, not as a table owner, superuser, or `BYPASSRLS` role. Otherwise RLS/grant results can be misleading. Test JWT claim setup for `auth.uid()` and `has_permission()` using disposable local identities only.
8. **Effective privileges:** validate direct and inherited table privileges, including role membership and PUBLIC grants. Confirm that the authenticated role has only SELECT and no client-maintenance privileges after the migration.
9. **Service-role scope:** compare service-role privileges before and after and confirm they are unchanged; this design intentionally does not revoke them.
10. **Migration safety:** apply the complete migration chain to an empty disposable local database and to a disposable copy/state containing synthetic audit rows. Verify the migration neither deletes rows nor changes table policies, triggers, function definition/owner, or service-role grants.

## 5. Local validation plan

Run only against disposable local PostgreSQL/Supabase after implementation is separately approved. Use synthetic data; do not use hosted Supabase or production records.

1. Apply the full migration chain, including the proposed additive migration. Capture table ACL, effective privileges, RLS flags/policies, trigger definitions, and function owner/security/search-path before and after.
2. Insert synthetic audit records as a database owner for read-policy checks. Create only temporary local test identities/role-permission rows as needed, inside a rollback transaction or a disposable database. Do not alter institutional role assignments.
3. As `anon`, assert SELECT is denied and TRUNCATE is denied. Confirm no row count changes.
4. As `authenticated` without `audit.view`, assert SELECT returns zero visible rows. Confirm INSERT, UPDATE, DELETE, and TRUNCATE are denied by privileges and no row is changed.
5. As `authenticated` with a synthetic `audit.view` permission, assert SELECT can see permitted audit rows. Verify this permission grants no mutation or maintenance privilege.
6. As authenticated, assert `REFERENCES`, `TRIGGER`, and `MAINTAIN` privileges are absent in addition to the required insert/update/delete/truncate denials.
7. As an authenticated caller allowed to perform a harmless operation on an existing audited accounting table in the local database, confirm the operation’s database trigger writes exactly the expected synthetic audit event. Verify this remains true after client ACL reduction and that the resulting log row remains immutable to client roles.
8. Verify the trigger-generated record includes the expected action, source table/record, `accounting` module, actor behavior for the configured JWT context, and relevant old/new values. Do not treat this as review of the broader accounting audit policy.
9. Test SELECT and audit-history API regression behavior through the local application only after database checks: authorized route access still queries scoped audit rows; absence of `audit.view` still avoids returning audit history. Existing route tests are mock-based and do not replace the database checks.
10. Confirm all synthetic rows/assignments are rolled back or the disposable database is discarded, and that migration changes only intended ACLs.

## 6. Existing test framework and recommended regression coverage

`package.json` defines `npm test` as `vitest run`. Existing accounting audit-history route tests are:

- `app/api/accounting/journal-entries/[id]/audit-history/route.test.ts`
- `app/api/accounting/periods/[id]/audit-history/route.test.ts`

These mock the Supabase client and test application-level `audit.view` checks, scoped queries, field selection, and returned output. They do **not** exercise PostgreSQL grants, RLS, `TRUNCATE`, or the SECURITY DEFINER trigger. No checked-in `supabase/tests` SQL test directory or database ACL test harness was found; the Phase 5B.1 implementation report records local manual catalog/assertion validation as precedent.

Recommended coverage for a future implementation:

- Add a focused local database validation script or SQL assertion test in the repository’s chosen Supabase test convention to inspect effective privileges and exercise each role/command matrix above.
- Add a trigger integration assertion that confirms an audited source-table write still inserts a log entry after the privilege migration.
- Keep the existing Vitest route tests and add/retain explicit cases for missing `audit.view`, successful scoped audit reads, and safe behavior when the database denies access. These tests validate route behavior only.
- Run the full existing Vitest suite after implementation as regression coverage, plus `git diff --check` and the approved local migration validation. Do not add a unit test that merely parses SQL text as a substitute for PostgreSQL behavior.

## Assumptions, limits, and approval boundary

- The intended authenticated audit-reader contract is SELECT guarded by the existing `audit.view` policy. This plan does not decide which University roles receive that permission.
- The privilege design assumes the present trigger function remains owned by `postgres`, remains `SECURITY DEFINER`, and `audit_logs` stays `NO FORCE ROW LEVEL SECURITY`. The local validation must verify the function write path under those exact conditions.
- The proposal leaves `service_role` unchanged because no demonstrated need to alter it was supplied. This does not endorse broad service-role access for arbitrary application use.
- Repository migration text shows the excessive grants; hosted grants and actual migration application state remain unverified.
- This is a design proposal only. Wait for approval before creating a migration or changing any file other than this report.
