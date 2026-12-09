# Audit Logs Privilege Hardening Implementation Report

## Files created or modified

Created:

- `supabase/migrations/20261209120000_audit_logs_client_privilege_hardening.sql`
- `supabase/tests/audit_logs_privilege_hardening.sql`
- `docs/agent-reports/audit-logs-privilege-hardening-implementation.md` (this report)

No historical migration or application file was modified. Three unrelated untracked Phase 5A/audit planning reports were present before this task and remain unchanged.

## Migration behavior

The new additive migration contains only:

```sql
REVOKE ALL PRIVILEGES ON TABLE public.audit_logs
  FROM anon, authenticated;

GRANT SELECT ON TABLE public.audit_logs
  TO authenticated;
```

It preserves the existing `audit_logs_select_permission` policy, RLS mode, immutable trigger, `record_accounting_audit()` function and source-table triggers. It does not modify service-role grants, audit rows, permissions, role assignments, or accounting/organizational behavior. The migration was applied only to the disposable local Supabase database.

## Before-and-after privilege findings

### Before: local database after the checked-in migration chain

Read-only catalog inspection showed:

- `anon`: effective `SELECT`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN`.
- `authenticated`: effective `SELECT`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN`.
- Neither client role had effective `INSERT`, `UPDATE`, or `DELETE` table privileges.
- `service_role`: all eight checked privileges (`SELECT`, `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, `MAINTAIN`).
- `audit_logs` relation ACL had no PUBLIC grant entry. `has_table_privilege()` checks included effective PUBLIC and inherited privileges, not only direct ACL entries.
- Role membership inspection found the expected local Supabase `authenticator` membership in request roles. It found no role membership that added privileges to `anon` or `authenticated` beyond the ACLs reported by effective privilege checks.

Before migration, the disposable local table had zero rows. A clearly labeled synthetic preservation sentinel was inserted before migration application.

### After: disposable local database

Post-migration effective checks returned:

| Role | SELECT | INSERT | UPDATE | DELETE | TRUNCATE | REFERENCES | TRIGGER | MAINTAIN |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `anon` | No | No | No | No | No | No | No | No |
| `authenticated` | Yes | No | No | No | No | No | No | No |
| `service_role` | Yes | Yes | Yes | Yes | Yes | Yes | Yes | Yes |

These are effective privilege results from `has_table_privilege()` on the disposable database, so they include PUBLIC/inherited privilege paths applicable to each checked role. Service-role effective privileges match the pre-migration snapshot. The migration does not mention or alter `service_role`.

The relation remains owned by `postgres`, with RLS enabled and not forced. The existing authenticated SELECT policy remains present with `has_permission('audit','view')`. The post-migration table contained the pre-migration synthetic sentinel, and the validation confirmed its expected ID, action, module, and description. The migration has no data-changing statement.

## Audit-trigger verification

Local catalog inspection confirmed `record_accounting_audit()` remains owned by `postgres`, is `SECURITY DEFINER`, uses an empty fixed search path, and retains its existing function ACL. The table owner is `postgres`; `audit_logs` remains `NO FORCE ROW LEVEL SECURITY`. The migration did not change any of these conditions.

The focused SQL regression script ran source-table INSERT, UPDATE, and DELETE operations as the actual `authenticated` database role with temporary synthetic permission assignments. It asserted three corresponding `chart_of_accounts` audit rows, with the expected source table, record ID, actions, and actor. The synthetic user, permission rows, role assignment, accounting record operations, and resulting trigger rows were inside a transaction and rolled back. This verified the SECURITY DEFINER audit writer could still insert despite clients having no `audit_logs` INSERT privilege.

The synthetic test role also had `accounting.view`. The local chart hierarchy validation triggers issue reads against `chart_of_accounts`, whose SELECT policy requires that capability; including it allowed the source-table operation to meet existing database rules. No production permission or assignment was added.

## RLS and client-role test results

`supabase/tests/audit_logs_privilege_hardening.sql` was run through `psql` against the disposable local database. It uses `SET LOCAL ROLE anon` and `SET LOCAL ROLE authenticated` for command checks and asserts `current_user` inside those blocks. The result was successful.

Verified in actual request-role contexts:

- `anon` SELECT was denied and `anon` TRUNCATE was denied.
- Authenticated SELECT without `audit.view` returned zero visible rows.
- Authenticated SELECT with a temporary synthetic `audit.view` assignment could read the permitted sentinel row.
- Authenticated INSERT, UPDATE, DELETE, and TRUNCATE attempts were denied by table privileges.
- Authenticated effective `REFERENCES`, `TRIGGER`, and `MAINTAIN` privileges were absent.
- The existing SELECT policy and immutable trigger remained enabled.
- Trigger-generated rows were successfully recorded by INSERT/UPDATE/DELETE operations on the audited accounting table.
- Service-role privileges remained equal to the pre-migration effective snapshot.
- The pre-migration sentinel retained its expected ID, action, module, and description.

Catalog/ACL checks were run as local database administrator only to inspect effective privileges, role membership, policy/trigger definitions, function ownership, and preserved fixture state. Those checks were not presented as substitutes for the actual role-context tests above.

## Commands and actual results

- `git branch --show-current` — `dev/phase-5-procurement-expenses`.
- `git status --short` before work — showed only the three pre-existing untracked planning reports; no tracked modifications.
- `npx --yes supabase start -x studio` — started disposable local Supabase services; no remote target was used.
- `npx --yes supabase migration list --local` — confirmed the five repository migrations were applied locally and the new migration was pending.
- Read-only local catalog queries — confirmed initial role memberships, direct ACL entries, effective privileges, zero existing audit rows, RLS policy, immutable trigger, function owner/security/search path, and local auth test fixture requirements.
- Inserted one synthetic sentinel audit row before applying the migration; confirmed its ID, action, module, and description afterward.
- `npx --yes supabase migration up` — passed; applied only `20261209120000_audit_logs_client_privilege_hardening.sql` to the local stack.
- `docker exec -i supabase_db_su-ifms psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f - < supabase/tests/audit_logs_privilege_hardening.sql` — passed after test-fixture correction.
- `npm test -- app/api/accounting/journal-entries/[id]/audit-history/route.test.ts app/api/accounting/periods/[id]/audit-history/route.test.ts` — passed, 2 files / 12 tests.
- `npm test` — passed, 23 files / 302 tests.
- `npx tsc --noEmit` — passed.
- `git diff --check` — passed after implementation and final report creation.

### Validation attempts that failed before correction

The first SQL regression attempt failed because its synthetic chart account code exceeded the existing 30-character column. After shortening the fixture value, the next attempt correctly exposed that the chart hierarchy triggers also require `accounting.view` to inspect chart rows. The test fixture was updated to include that temporary capability. The final SQL test run passed. Both failed runs used transactions that rolled back; the pre-migration sentinel retained the expected ID, action, module, and description.

No application regression test or TypeScript check failed. No test was skipped due to unavailable infrastructure.

## Remaining risks and limits

- The local database was a fresh disposable migration-chain instance. It had no pre-existing audit rows, so the synthetic sentinel was used to verify that its ID, action, module, and description still matched after migration. This was not a byte-for-byte comparison of the complete row. Hosted grants, role memberships, migration history, and audit data remain unverified.
- The test verifies current local role inheritance/effective privileges. Any future role membership or PUBLIC grant change could alter effective access; the SQL regression checks should remain part of database validation.
- `service_role` remains broadly privileged by design in this patch, as required. Its use must continue to be restricted to trusted server-side contexts.
- Existing audit history API tests mock Supabase and do not validate database RLS or grants; the local SQL script supplies that database-level coverage.
- `pgTAP` was not installed in the local database. The focused test is a plain `psql` SQL validation script, not a pgTAP suite.
- The first local CLI invocation produced the normal local development keys in tool output; no key was used to contact a hosted project, and no credential/configuration file was changed.
- Supabase CLI runtime files under `supabase/.branches/` and `supabase/.temp/` were created during local startup and removed after stopping the stack.

## Scope confirmation

The local stack was the only database target. No hosted Supabase, production data, deployment, credentials, or `main` was accessed or modified. No accounting or organizational behavior was changed. No commit, push, merge, or deployment was performed.
