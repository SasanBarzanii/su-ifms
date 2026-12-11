# Independent Review: Audit Implementation

## Verdict: ACCEPT WITH LIMITATIONS

The checked-in migration chain is internally compatible for the accounting audit writer and the Phase 5 exchange-rate audit trigger: each is a `SECURITY DEFINER` function owned by `postgres`, while the audit table continues to grant `postgres` INSERT and is not forced through RLS. The hardening migration removes the excessive `anon` and `authenticated` table-level grants and restores authenticated SELECT behind the existing permission policy. The review does not establish hosted state or production readiness. The existing regression test does not exercise the exchange-rate audit trigger or prove the immutable trigger's target function and behavior.

## Verified facts from source

### Original `audit_logs` table

`20261206113100_phase_1_3_schema_baseline.sql` creates `public.audit_logs` with:

| Column | Definition |
|---|---|
| `id` | `uuid NOT NULL DEFAULT gen_random_uuid()`; primary key |
| `user_id` | nullable `uuid`; FK to `auth.users(id) ON DELETE SET NULL` |
| `action` | `varchar(50) NOT NULL` |
| `module` | `varchar(50) NOT NULL` |
| `table_name` | nullable `varchar(100)` |
| `record_id` | nullable `uuid` |
| `description` | nullable `text` |
| `old_values` | nullable `jsonb` |
| `new_values` | nullable `jsonb` |
| `ip_address` | nullable `inet` |
| `created_at` | `timestamptz NOT NULL DEFAULT now()` |

The baseline also creates indexes on `created_at DESC`, `module`, `(table_name, record_id)`, and `user_id`.

### Original table privileges and RLS

The baseline first revokes all table privileges from `PUBLIC`, `postgres`, `anon`, `authenticated`, and `service_role`. It then grants:

| Principal | Original table-level grants |
|---|---|
| `PUBLIC` | none |
| `postgres` | `INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN` |
| `anon` | `SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN` |
| `authenticated` | `SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN` |
| `service_role` | `INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN` |

No column-level grants on `audit_logs` appear in the baseline or any later checked-in migration. The baseline RLS policy is the single authenticated SELECT policy `audit_logs_select_permission`, with `USING (has_permission('audit','view'))`. Thus an authenticated principal needs both table SELECT and that permission to see matching rows. `anon` has no applicable policy, so its original SELECT grant alone did not yield rows under RLS. RLS is enabled and **not forced**. `postgres` owns the table; the role's owner/bypass behavior is relevant to the trigger writers. `service_role` retains broad table access and is a trusted privileged role, not an ordinary client boundary.

### Immutable trigger

The baseline creates `public.prevent_audit_log_changes()`, a PL/pgSQL trigger function with an empty `search_path`; its body raises `Audit records cannot be modified or deleted.` The function is owned by `postgres`. The `audit_logs_immutable` trigger runs it `BEFORE DELETE OR UPDATE` for each row and is enabled in origin mode. It does not cover `TRUNCATE`; client TRUNCATE must be denied by ACLs. The trigger is not declared `SECURITY DEFINER`, and it does not need to be for its simple exception behavior.

### `record_accounting_audit()`

The baseline defines `public.record_accounting_audit()` as a PL/pgSQL trigger function with `SECURITY DEFINER` and `SET search_path TO ''`; owner is explicitly `postgres`. Its function ACL is revoked from `PUBLIC`, `postgres`, `anon`, `authenticated`, and `service_role`, then EXECUTE is granted to `postgres` (the owner retains owner rights). The baseline attaches it to AFTER INSERT/UPDATE/DELETE row triggers on `accounting_periods`, `chart_of_accounts`, `journal_entries`, and `journal_entry_lines`.

It writes `user_id = auth.uid()`, action, hard-coded module `accounting`, source table name, source row UUID, a description, and old/new row JSON as applicable. The table and function names are schema-qualified; `auth.uid()` is also schema-qualified. The security-definer owner has audit-table INSERT. As these are trigger invocations created by the migration owner, client EXECUTE on the trigger function is not needed for normal source-table writes.

### Hardening and exchange-rate writer compatibility

`20261209120000_audit_logs_client_privilege_hardening.sql` revokes all **table-level** privileges from `anon` and `authenticated`, then grants authenticated SELECT. It does not alter the SELECT policy, `postgres` or `service_role` ACLs, table ownership, RLS mode, audit data, writer function ACLs, or source triggers. The effective authenticated read rule therefore remains table SELECT plus `audit.view`; `anon` has neither SELECT nor a granting policy after this migration.

`20261208120000_phase_5_currency_exchange_foundation.sql` creates `audit_exchange_rate_insert()` as `SECURITY DEFINER`, fixes its search path to empty, sets owner to `postgres`, and revokes EXECUTE from `PUBLIC`, `anon`, `authenticated`, and `service_role`. Its AFTER INSERT trigger writes a single audit row, identifying module/table as `exchange_rates`, `NEW.id`, actor `auth.uid()`, description, and `to_jsonb(NEW)`. The original baseline grants `postgres` INSERT on `audit_logs`; hardening does not revoke it. `audit_logs` is `NO FORCE ROW LEVEL SECURITY`, so the `postgres` table owner is not constrained by the authenticated-only SELECT policy when executing this insert. This is a source-level compatibility conclusion, not a runtime verification in this review.

Repository-wide migration search found no later `audit_logs` grants, policies, triggers, or writer definitions beyond the baseline, currency migration, and audit hardening migration. The budget migration only notes that the accounting writer is not a general budget audit function.

## Regression-test review and evidence

`supabase/tests/audit_logs_privilege_hardening.sql` checks effective table-level privileges, role-context anon/authenticated read/write denials, service-role table grants, RLS mode, presence of the permission SELECT policy, presence/enabled status of the immutable trigger, and the owner/security/search-path/owner INSERT contract for `record_accounting_audit()`. It performs source-table INSERT/UPDATE/DELETE as authenticated with synthetic accounting permissions and asserts three resulting audit rows with the expected actor. It checks a pre-migration sentinel's ID, action, module, and description, but not every column. Fixtures are enclosed in a transaction and rolled back.

The repository's existing implementation report records that this SQL test passed on a disposable local Supabase database with real `anon` and `authenticated` role contexts, and that the accounting trigger produced the three asserted rows. This independent review did not rerun SQL because the request is read-only. No hosted database was inspected.

Material test gaps and limits:

- The test checks that `audit_logs_immutable` exists and is enabled, but does not assert its `tgfoid` points to `prevent_audit_log_changes()` or exercise UPDATE/DELETE as a role that has those table privileges. Its authenticated UPDATE/DELETE attempts are denied at the ACL boundary, so they do not prove the trigger itself rejects changes.
- It does not test the Phase 5 `exchange_rates_audit_insert` trigger, its function owner/security/search path/ACL, or the resulting audit row. Source privileges support the path, but runtime behavior remains unverified by this regression.
- Privilege assertions use `has_table_privilege()` and table-level execution attempts. Those checks do not establish the absence of column-level grants. No such grants occur in the checked-in migration chain, so this is a future-regression hardening gap rather than evidence of a current chain defect. `REVOKE ALL PRIVILEGES ON TABLE` does not itself revoke separate column ACLs.
- The sentinel comparison checks only four fields, not the full row. The hardening migration contains only ACL statements and cannot mutate audit rows, but the preservation assertion is not a byte-for-byte row check.
- The test does not verify the exact immutable-trigger error message/SQLSTATE, nor that the exchange-rate row contents are fully represented in its audit `new_values`.

## Findings and recommendations

**No source-level compatibility defect was confirmed** in the hardening migration's effect on the accounting or exchange-rate trigger writer paths. The checked-in chain has no conflicting later audit ACL/policy/trigger migration. The broad `service_role` rights are present in the original baseline and are intentionally left unchanged by the hardening migration; this review does not evaluate service-role operational controls.

For stronger regression evidence, extend the SQL test in a future authorized change to: assert the immutable trigger's function OID and exact error behavior under a privileged test context; insert a synthetic `exchange_rates` row as authenticated and assert its corresponding audit record; check `has_column_privilege()` across all audit columns and relevant write privileges; and compare the complete sentinel row. These are test improvements justified by the existing schema contracts, not prerequisites indicating a confirmed runtime failure in the current checked-in chain.

## Unverified assumptions and scope

- Current hosted/local deployed grants, role membership, object ownership, migration state, and actual trigger behavior are not established by source inspection.
- Exchange-rate trigger execution compatibility is inferred from its `postgres` owner, SECURITY DEFINER setting, explicit `public.audit_logs` insert, original `postgres` INSERT grant, and non-forced RLS; it was not executed in this read-only review.
- No SQL, database command, migration, or application test was run for this review. No file other than this report was changed. No hosted database was accessed; no database was modified, and no commit, push, or deployment occurred.
