# Phase 6 handoff to the original operating environment

**Purpose:** controlled transfer instructions from Development Environment A to Original Operating Environment B. This document does not transfer code, apply migrations, deploy, or authorize a hosted change.

## Current transfer state

- Development repository: `/home/codespace/su-ifms`
- Development branch: `dev/phase-6-inspection`
- Starting HEAD: `360642c20714332a710cebe7dad3f9d96754e7ef`
- Current PR state verified read-only on 2026-12-12: [PR #6](https://github.com/SasanBarzanii/su-ifms/pull/6) is open, base `main` at `c558328dcb7e5877261be6c06eec45edc19c7d82`, head `dev/phase-6-inspection` at `5c67148338abb81ba36b4b56e19e2177ec9aebac`. An earlier push attempt was rejected with HTTP 403; that historical result is superseded by the current published PR branch. Environment B was not accessed and has not been shown to contain these changes.
- GitHub Actions `application` and `database-migrations` checks succeeded in [run 49027190643](https://github.com/SasanBarzanii/su-ifms/actions/runs/49027190643) and [run 49027198324](https://github.com/SasanBarzanii/su-ifms/actions/runs/49027198324). CodeRabbit was **SKIPPED**; the green Actions jobs are automated validation, not independent review or acceptance. The repository-rulesets API returned zero rulesets; the branch-protection endpoint returned 403, so required checks/effective branch protection remain unknown.
- Supabase CLI project listing in Environment A was unauthenticated. The hosted project, migration ledger, backup settings, and role assignments were not inspected. No hosted database was contacted.
- Environment B was not accessed or changed. Its current branch, code revision, environment file contents, and hosted migration state remain unknown.

The development branch and PR are available on GitHub. The owner must still confirm the approved application transfer and separately authorize any hosted database change before Environment B can use this version. This report does not establish that Environment B has received the source or that any hosted migration has run.

## What needs to transfer

### Application and dependency updates

- `README.md`, `package.json`, `package-lock.json`, `.env.example` (placeholders only), `.github/workflows/ci.yml`, `proxy.ts`, and `instrumentation.ts`.
- Accounting, Chart of Accounts, journal, period, and health routes under `app/api/`; accounting pages under `app/`; accounting workflow components under `components/`.
- Shared Supabase configuration, server/client initialization, and General Ledger code under `src/lib/`.
- New reversal and reopen API routes and their tests; new health endpoint; route, component, proxy, configuration, logging, and SQL regression tests.
- `scripts/disposable-database-check.mjs`, `scripts/r1-concurrency-check.mjs`, `scripts/secret-scan*.mjs`, and `scripts/local-performance-check.mjs`.
- `docs/operations/` and the six final reports, including this handoff.

Do not stage everything from the current worktree without reviewing it. It also contains pre-existing owner files and artifacts. Do not transfer `supabase/.temp/`, `.env*` files (except the placeholder `.env.example`), build outputs, dependency folders, or review ZIP archives. Do not copy any current Environment B configuration into Environment A or vice versa.

### Ordered database migrations

If the hosted project is confirmed to be at the end of the existing nine-migration chain (through `20261210160000_phase_5_budget_planned_read_support.sql`), the four later migrations in this exact order are:

1. `20261211100000_r1_accounting_authorization_closure.sql`
2. `20261212100000_r1_bounded_general_ledger.sql`
3. `20261213100000_phase_6_correction_and_period_controls.sql`
4. `20261213110000_r1_reversal_idempotency_concurrency.sql`

The disposable fresh-database run verified all 13 repository migrations in order. It does **not** prove Environment B has the expected nine prior versions or an unmodified schema. Before any hosted migration, verify the remote ledger and schema against the full checked-in chain. If a version is missing, unexpected, or already beyond this sequence, stop and investigate; never reset or mark migrations applied just to force agreement.

### Compatibility and rollout order

The six-argument journal RPC is introduced while a five-argument compatibility wrapper is retained. The later period-controls migration revokes direct client `UPDATE` on accounting-period status and requires the new atomic transition RPC. The new application routes call that RPC. Consequently, the new app cannot perform close/lock/reopen before the period-controls migration; the older app's direct period status updates will stop working after that migration. A rolling, mixed-version rollout is not established as safe. Plan a coordinated maintenance window with a reviewed application/migration sequence and a tested recovery path.

The migrations are forward-only release artifacts. Do not edit them in Environment B or attempt to reverse them with hand-written SQL. If an application or migration failure occurs, stop further writes, preserve sanitized error details and timestamps, verify the ledger, and use a separately reviewed forward-repair or recovery procedure.

## Before any transfer or hosted change

1. In Environment A, review the changes in the Codespaces Source Control view. Do not use **Stage All**: the tree contains unrelated pre-existing reports and archives. Review the exact source, tests, migrations, CI file, and six final reports.
2. Review PR #6 at the exact head SHA recorded above. Merge only into the branch that Environment B already uses, after applicable release gates and approvals. Do not switch Environment B's branch. The earlier 403 push result does not describe the current remote PR state.
3. Before a hosted database change, inspect the provider dashboard for project identity, database version, current migration ledger, backup status and restore options. This was not available from Environment A during this mission.
4. Confirm a recoverable backup and any separate Storage-object coverage. Supabase documents that database backups do not contain Storage API object contents. Its restore-to-new-project procedure has plan/physical-backup prerequisites and does not carry every project setting; verify current provider terms and costs before using it. Prefer a separate restore destination for a recovery test. See [Supabase Database Backups](https://supabase.com/docs/guides/platform/backups) and [Restore to a new project](https://supabase.com/docs/guides/platform/clone-project).
5. Review and explicitly authorize a separate hosted migration plan and maintenance window. This handoff is not that authorization. No migration command is provided here for automatic execution against the hosted project.

## Updating and running Environment B (only after approved transfer)

1. Open the original Codespace. Do not edit application files, switch branches, commit, push, reset, clean, or change its Supabase configuration.
2. Confirm it is on the expected existing branch and has no local changes to overwrite. If the working tree is not clean or the approved changes are not merged into that same branch, stop; do not discard or switch anything.
3. Only after the database and application rollout has been separately approved and completed, fast-forward the current branch from its configured upstream (`git pull --ff-only`). This updates its tip without changing the branch name. If fast-forward is not possible, stop and preserve the worktree.
4. Install the reviewed lockfile dependencies with `npm ci`, then start the application with `npm run dev`. Keep the existing `.env.local` in Environment B untouched and unopened; do not print it, copy it, or send its values anywhere.
5. Sign in with the existing Super Admin account. Do not reset, recreate, or modify that account or its roles.

## Safe Super Admin smoke test

Use read-only checks only against the existing hosted project:

1. Confirm the application loads and the existing account can sign in and sign out. This checks the active browser flow only; it does not prove that an unexpired token from another device is revoked immediately.
2. View the dashboard, Chart of Accounts list/search/detail, journal list/detail, accounting-period list, and General Ledger filters. Confirm pages show data or a clear sanitized error.
3. While signed out, try opening a protected page and a read API; confirm the app redirects or denies access without showing financial data.
4. Do **not** create, edit, delete, submit, approve, post, reverse, close, lock, or reopen financial records as a smoke test. Do not grant `accounting.reverse` or `accounting.reopen_period` to the Super Admin or another role by guess. The current mission has no approved real-role mapping or hosted test fixtures. Use the already-passing synthetic disposable PostgreSQL tests for write-path evidence.
5. If any unexpected financial mutation occurs, stop using the app and do not retry it. Preserve the time and sanitized error/status only; never include tokens, environment values, or unnecessary financial data in a report.

## Provider and governance references

- Supabase backup documentation states that database backups exclude Storage API object contents; project-specific plan, configuration, retention, and actual backup availability remain to be checked in the dashboard.
- PostgreSQL documents that `SELECT ... FOR UPDATE` blocks conflicting row lockers and writers until the transaction ends; this supports the tested row-lock serialization design: [PostgreSQL 17 explicit locking](https://www.postgresql.org/docs/17/explicit-locking.html).
- GAO's 2025 Green Book §§10.21–10.22 recommends considering separation of incompatible duties and alternative controls where separation is impractical. It is U.S. federal guidance and is cited as an engineering reference only, not as Soran University policy or binding authority: [GAO Green Book](https://www.gao.gov/products/gao-25-107721).
- Supabase documents that `getClaims()` verifies token signature/expiry, while a still-unexpired JWT may remain valid after server-side session revocation. Decide whether the system requires immediate cross-device revocation before treating sign-out as a global session invalidation guarantee: [Supabase `getClaims`](https://supabase.com/docs/reference/javascript/auth-getclaims), [Supabase SSR session guide](https://supabase.com/docs/guides/auth/server-side/advanced-guide).

## Current disposition

Phase 6 is **CONDITIONALLY READY — EXTERNAL EVIDENCE OUTSTANDING**. R10 is not accepted, Environment B has not received these changes, no hosted migration has run, and production deployment is not authorized by this mission. The external evidence and release gates are itemized in `R10_FINAL_CLOSURE_READINESS_ASSESSMENT.md`.
