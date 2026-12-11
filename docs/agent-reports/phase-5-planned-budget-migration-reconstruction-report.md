# Phase 5 Planned Budget Migration Reconstruction Report

**Date:** 2026-12-10
**Target reconstructed:** `supabase/migrations/20261210160000_phase_5_budget_planned_read_support.sql`

## 1. Evidence reviewed

The migration was reconstructed from current repository contracts, not presented as the lost original. The reviewed sources were:

* `docs/agent-reports/phase-5-safe-scope-implementation-report.md` and `docs/agent-reports/phase-5-planned-budget-migration-recovery.md`.
* The complete `supabase/tests/planned_budget_read_security.sql`.
* `app/api/budget/planned/route.ts`, its route test, and `components/planned-budget-panel.tsx`.
* `supabase/migrations/20261206113200_create_budget_lines.sql`.
* `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` for `chart_of_accounts`, `public.has_permission`, its security configuration, grants, and RLS policies.
* The current overwritten contents of the target before reconstruction and the adjacent procurement-audit migration.

The schema establishes `budget_lines.account_id` as a foreign key to `chart_of_accounts.id`; `budget_lines` has forced RLS with a SELECT policy using `public.has_permission('budget','view')`. The COA SELECT policy uses `accounting.view`, and authenticated users have direct SELECT privileges. The budget test requires a budget-only user to read budget lines but not query COA directly, while a restricted RPC returns labels only for accounts referenced in budget lines. The application calls the no-argument RPC `list_planned_budget_account_labels` through its session-bound Supabase client.

## 2. Reconstructed migration design

The target now defines `public.list_planned_budget_account_labels()` as a stable PL/pgSQL table-returning function with exactly `account_id`, `account_code`, and `account_name` outputs. It:

* Is `SECURITY DEFINER`, owned by `postgres`, and configured with `SET search_path = ''`.
* Checks `public.has_permission('budget', 'view')`; a caller without that permission receives SQLSTATE `42501` (`insufficient_privilege`).
* Selects only the three label fields from `chart_of_accounts`, and only rows referenced by `budget_lines`.
* Uses schema-qualified relations/function calls and deterministic label ordering.
* Revokes all function privileges from `PUBLIC`, `anon`, `authenticated`, and `service_role`, then grants `EXECUTE` only to `authenticated`.

The migration does not change table privileges, RLS, existing policies, accounting permissions, or application access patterns. It adds no writes, triggers, or unrelated schema objects. As the second timestamped migration after the procurement audit migration, its current contents no longer duplicate that prior migration’s function/triggers.

The helper deliberately preserves the existing permission split: it does not grant direct COA access to a budget-only user. `SECURITY DEFINER` allows the function to retrieve the minimal referenced labels while the explicit permission check remains mandatory. The existing budget SELECT remains subject to its own authenticated session and forced RLS policy.

## 3. Files changed

* Modified only `supabase/migrations/20261210160000_phase_5_budget_planned_read_support.sql` among existing files.
* Created this report at `docs/agent-reports/phase-5-planned-budget-migration-reconstruction-report.md`.
* No API, UI, test, procurement audit migration, other migration, configuration, or database content was changed.

This is a reconstructed implementation based on the current contract; it is **not claimed to be byte-for-byte identical to the unrecoverable original**.

## 4. Validation results

Executed:

| Command | Result |
|---|---|
| `npm test -- app/api/budget/planned/route.test.ts components/planned-budget-panel.test.tsx` | Passed: 2 files, 8 tests |
| `npm run lint` | Passed |
| `npx tsc --noEmit` | Passed |
| `git diff --check` | Passed |

The SQL regression `supabase/tests/planned_budget_read_security.sql` was **not run**. `supabase` is unavailable as a command in this environment. Docker inspection showed a pre-existing local Supabase project running (`su-ifms-po-privcheck-20261210`); it was not used or modified, because it was not created as a fresh disposable environment for this reconstruction. No new disposable local Supabase environment could be established with the available CLI tooling.

Accordingly, migration parsing/application, role-context behavior, function privilege behavior, RLS interaction, and the SQL test assertions still require execution in a newly created disposable local Supabase project. No hosted database was accessed.

## 5. Limitations and final status

Static inspection shows the function signature, permission check, output fields, referenced-account constraint, owner, `SECURITY DEFINER`, empty search path, and grants match the repository’s test and application contract. Application tests and quality checks pass. Database execution remains unverified in this turn, so the migration is **reconstructed and statically reviewed, but not yet SQL-validated**. The earlier reports’ migration-chain validation claim cannot be treated as validation of these reconstructed contents.

No staging, commit, push, deployment, hosted database access, or database modification occurred.
