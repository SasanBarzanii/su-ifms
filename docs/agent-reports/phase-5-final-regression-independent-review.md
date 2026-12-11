# Phase 5 Final Regression Independent Review

**Review date:** 2026-12-10
**Verdict: CHANGES REQUIRED** — the regression SQL is generally well-targeted, but one post-test cleanup claim in the final closure report is not supported by the recorded verification query. This is an evidence/report correction, not a demonstrated database-security defect.

## Review boundary and repository state

This was a read-only source and Git review. No SQL was executed and no database, application file, migration, or configuration was changed. The requested review report is the only file created by this review.

At inspection, branch `dev/phase-5-procurement-expenses` was at `90fdc96ea0720341a9242e4c0acf0561f337afdc`, tracking `origin/dev/phase-5-procurement-expenses` with zero ahead/behind. The tracked diff contains one modification: `supabase/tests/audit_logs_privilege_hardening.sql`. No staged diff was present. Existing untracked Phase 5 implementation files and reports were present and preserved. After saving this report, it is an additional untracked deliverable.

## Audit immutable trigger

**Verified:** The baseline migration defines `prevent_audit_log_changes()` to raise `Audit records cannot be modified or deleted.` and attaches `audit_logs_immutable` as a BEFORE DELETE OR UPDATE FOR EACH ROW trigger on `public.audit_logs`. The test checks the trigger is non-internal, enabled in origin mode (`tgenabled = 'O'`), bound to that exact function OID, row-level, BEFORE, has DELETE and UPDATE bits, and lacks INSERT and TRUNCATE bits. PostgreSQL's `tgtype` bits used by the assertions match these event/timing checks.

**Verified:** The UPDATE and DELETE probes use the actual sentinel row, first verify the current execution role has effective table UPDATE and DELETE, and require SQLSTATE `P0001` plus the exact function message. If no row is affected, the local `v_rejected` remains false and the test raises. If a permission/RLS/other error occurs, the handler compares it and fails rather than treating it as success. The test's recorded invocation used the local database `postgres` role; it therefore tests a privileged operation that can reach the row and does not merely test client ACL denial. Both attempts are inside the enclosing transaction and the sentinel is rechecked afterward.

**Limit:** The SQL block does not assert `current_user = 'postgres'`; it asserts effective UPDATE/DELETE privilege instead. That is adequate to establish the statement is not rejected solely for lack of table ACL, and exact trigger error matching plus the enabled/bound trigger assertion establish the expected source. The test depends on a pre-seeded sentinel; its header documents the required pre-hardening seed. Without that prerequisite the trigger behavior probes fail closed rather than passing vacuously.

## Exchange-rate audit trigger

**Verified from migration source:** `audit_exchange_rate_insert()` is an AFTER INSERT, FOR EACH ROW trigger function on `public.exchange_rates`, is `SECURITY DEFINER`, owned by `postgres`, and has an empty search path. It inserts `auth.uid()`, action `INSERT`, module/table `exchange_rates`, `NEW.id`, the literal description `INSERT operation on exchange_rates`, and `to_jsonb(NEW)` into `audit_logs`.

**Verified in the regression SQL:** The test checks the trigger name/table/function binding, enabled-origin state, definer flag, owner/search-path configuration, and the owner's effective audit-table INSERT privilege. It then creates an authenticated user and grants the existing `exchange_rates.manage` permission within the rollback transaction, checks `auth.uid()` is that fixture, inserts a permitted rate, and requires exactly one matching audit event. The predicate checks actor, action, module, table, record ID, description, and JSONB equality between `new_values` and `to_jsonb()` of the inserted rate row. JSONB equality covers the complete row object, not a selected subset. The exercised write proves the normal authenticated insert policy and trigger path together; the row and trigger-generated audit event are in the same transaction.

**Limit:** The assertion proves the function's effective owner INSERT ability, not the provenance of that ability as a direct ACL grant versus owner implicit privilege. That is acceptable here: the migration makes the function owner `postgres`, and a real authenticated exchange-rate INSERT exercises the function. The test does not separately assert `old_values IS NULL`; the migration's function omits that column for this insert, but the selected task requirements centered on insert metadata and complete `new_values`.

## Table and column privileges

The audit test retains effective table privilege checks: `anon` has none of the listed supported table privileges; `authenticated` has SELECT and lacks INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN; `service_role` retains all listed privileges. The migration only revokes all table privileges from `anon` and `authenticated`, then grants authenticated SELECT. It does not alter service-role grants.

The new column loop selects every live, non-dropped `audit_logs` column from `pg_attribute` and checks SELECT, INSERT, UPDATE, and REFERENCES using `has_column_privilege()` for all three roles. Thus it covers newly added columns without a stale hardcoded list and detects effective direct, membership/inherited, PUBLIC, and table-level privileges. Expected results follow from the migration and baseline ACLs: no anon privilege; authenticated SELECT only; service-role privileges consistent with its broad table grant. The SQL test was previously executed on PostgreSQL 17 local Supabase as recorded in the closure report; this review did not rerun it.

The authenticated read policy is checked in the catalog and also exercised with a synthetic user who lacks audit.view (zero visible rows) and a synthetic user with audit.view (sentinel visible). The accounting audit function contract and its chart-of-accounts insert/update/delete behavior remain tested.

## Sentinel preservation and transaction behavior

The documented seed inserts the sentinel before the audit-hardening migration. The final comparison checks all eleven columns in the current table: ID, user ID, action, module, table name, record ID, description, old JSON, new JSON, IP address, and timestamp. Non-null expected fields use equality (which cannot match NULL), while selected nullable fields use `IS NOT DISTINCT FROM`; together these checks require the exact expected row. The test ends with `ROLLBACK`; every synthetic auth user, permission/role association, chart-of-accounts row, exchange rate, and trigger-generated audit row is within that transaction. The sentinel intentionally predates the migration and is left in place for its preservation comparison.

No post-rollback assertion exists inside the SQL script, which is normal because the transaction has ended. The script's explicit ROLLBACK and the recorded test output establish transaction completion. Independent residual-record verification is a separate check and must query the actual fixture keys/prefixes.

## PO draft-status regression

**Verified:** `purchase_order_draft_status_hardening.sql` snapshots all ten current PO fields, including `currency_code`, and has an exact schema-column-set guard. It verifies no authenticated or anon table INSERT; no authenticated INSERT on `status`, `created_by`, `id`, `created_at`, or `updated_at`; authenticated INSERT on the five intended business columns; no anon column INSERT; and no service-role table privileges across eight table privilege types.

The nested service-role loop contains exactly ten current PO column names × four privileges (`SELECT`, `INSERT`, `UPDATE`, `REFERENCES`), i.e. 40 `has_column_privilege()` checks. It rejects any effective service-role column privilege. The separate PUBLIC ACL scan checks table and column `INSERT` ACLs explicitly. As the migration's original service-role revocations and expected behavior are no privileges, these assertions are consistent with source.

The test checks both PO insert policies and forced RLS, tests an authorized status-omitting insert and default draft status, a USD insert, and temporarily restores INSERT privileges to test the RLS draft guard and creator check independently of missing column ACLs. It tests a view-only user and an authorized viewer, compares all pre-existing rows in both directions with `EXCEPT`, and ends in `ROLLBACK`. The user/role/supplier fixtures and temporary grants are transaction-bound. No source-level defect was found in these assertions.

## B1 organizational identity regression

**Verified:** The B1 script begins with empty-table checks before fixtures, verifies enabled and forced RLS and absence of policies, checks effective table and column privileges for anon/authenticated/service_role, and rejects explicit PUBLIC table/column ACL entries. It enters actual `anon` and `authenticated` role contexts and requires SQLSTATE `42501` for SELECT/INSERT/UPDATE/DELETE/TRUNCATE on each table. It confirms the four expected RESTRICT foreign keys and avoids organizational permissions/assignments.

Synthetic fixtures prove arbitrary data-defined types, whitespace rejection (`23514`), duplicate code rejection (`23505`), multiple versions for stable units, unchanged selected historical fields after a later version, three-level parent-version chains, and re-parenting to alternate parent snapshots. Missing unit/type/actor/parent references require `23503`. Cycle attempts and immutable update/delete attempts require both trigger SQLSTATE and exact message. Referenced stable unit deletion requires `23503`. The test transaction ends with `ROLLBACK`.

**Limit:** The historical snapshot immutability comparison enumerates its current snapshot fields rather than comparing `to_jsonb(row)` wholesale. Separate immutable UPDATE/DELETE trigger probes are also present. This provides meaningful coverage for the current B1 schema, but if that schema gains fields, its preservation assertion should be updated alongside the schema; unlike the PO test, there is no exact-column-set guard.

## Confirmed defect: post-test PO cleanup evidence mismatch

The final closure report states that post-test verification found zero synthetic PO rows. The recorded query used `WHERE po_number LIKE 'TEST-%'`, while the PO regression's actual synthetic order numbers begin `LOCAL-PO-` (for example `LOCAL-PO-DRAFT-DEFAULT`, `LOCAL-PO-USD-CURRENCY`, and the denied-attempt labels). That count is therefore not evidence that those PO fixtures were absent after the test. The SQL script ending in `ROLLBACK` is strong evidence that the transaction was rolled back, but the separate residual-row check claimed in the report did not test the matching identifiers.

**Required evidence correction:** Re-run only a read-only count on the same disposable database if it is available, matching the exact `LOCAL-PO-*` synthetic PO numbers (or a safely scoped `po_number LIKE 'LOCAL-PO-%'`), and update the closure report with the actual result. If that database is no longer available, revise the report to say the residual PO count was not validated; do not claim the incorrect `TEST-%` count as proof. No implementation change is indicated by this discrepancy.

## Optional improvements

- Add an explicit role-context assertion (`current_user = 'postgres'`) for the privileged immutable-trigger block if the script is intended to be run only as postgres. The existing privilege gate and behavior checks already fail closed under other unsuitable roles.
- Add a full-row JSONB comparison or exact column-set guard for B1 historical snapshot preservation to make future schema additions fail visibly.
- Add post-rollback residual checks using exact fixture identifiers for every test script in the disposable database runner/report workflow. These should remain outside the transaction and must not delete anything.

## Overall verdict

**CHANGES REQUIRED** for evidence reconciliation: correct or qualify the claimed post-test PO residual-row count because its filter does not match the test fixtures. The inspected audit, PO, and B1 SQL assertions otherwise support the stated regression behavior; no confirmed migration/security defect or policy-dependent issue was found. No database execution or hosted environment claim is made by this independent review.
