# SU-IFMS R1 — Accounting Controls and Authorization Closure

**Document type:** Comprehensive master implementation plan; planning only\
**Inspection baseline:** `dev/phase-6-inspection` at `360642c20714332a710cebe7dad3f9d96754e7ef`\
**Planning status:** Proposed for owner and reviewer approval. This report does not authorize implementation or establish University policy.

## 1. Executive summary and proposed R1 completion boundary

R1 should close the accounting control and authorization gaps in the existing Chart of Accounts (COA), journal, period, audit, and General Ledger foundations. The current checkout has substantial implementation: Supabase session authentication, server-side permission checks in accounting API routes, database permission functions and row-level security (RLS), COA lifecycle checks, decimal-aware journal input validation, database journal transition triggers, period locking/closure, audit triggers, and a posted-only General Ledger (GL) query. Those are real foundations, but route, migration, and unit-test presence do not establish effective least privilege, direct-database parity, complete reversal support, or full end-to-end correctness.

Static review identifies several issues that R1 planning must treat as material:

* `proxy.ts` redirects unauthenticated requests to `/login`, including API paths under its broad matcher. The JSON API behavior for unauthenticated requests is therefore not reliably established as 401.
* The baseline migration grants broad mutation and `TRUNCATE` privileges on role/permission/profile tables to `anon` and `authenticated`, while their RLS policies are narrower. RLS does not neutralize table-level `TRUNCATE`. This is a high-priority static privilege finding requiring carefully scoped ACL hardening and role-based verification. It is not a claim that a hosted database has those effective grants today.
* `create_journal_entry` is a session-authorized invoker function, but direct table writes are also granted. The baseline journal INSERT policy checks `accounting.create`; the insert trigger constrains initial status and approval/post metadata but does not visibly bind `created_by` to `auth.uid()` or protect generated identifiers and all system fields from direct inserts.
* The submission route checks `accounting.create`, while the journal table UPDATE policy permits `accounting.edit` or, for a submitted old row, `accounting.approve`. A create-only caller can pass the API check yet fail the database update; a user with edit permission may have a database path to submit without the API’s intended action check. The exact effective outcomes require database integration tests, but the policy mismatch is clear in migration source.
* Reversal is explicitly rejected by the journal trigger (“Use the authorized reversal workflow”), and no reversal route or function was found in the inspected application/migrations. A `reversed` status value is not a reversal workflow.
* COA deletion checks children and journal lines in the API, with FK `ON DELETE RESTRICT` for relevant references. Deactivation exists, but its policy consequences and protections against future postings or historical report changes need approved lifecycle rules and database-parity tests.
* Period lifecycle triggers protect close/lock transitions and draft/submitted pending entries, but open-to-open updates permit period field changes, the schema allows no overlap constraint, and direct period inserts can supply caller-controlled metadata under broad table insert grants unless the effective constraints/trigger prevent it. No approved fiscal calendar, overlap rule, or reopen authority was identified.
* Accounting audit triggers snapshot full row JSON for accounting changes. Actor attribution, event completeness, privacy minimization, audit access, and retention must be explicitly verified; audit logs are not an operational monitoring system.

**Recommended completion boundary:** R1 delivers technically enforced, tested accounting authorization and data-integrity behavior for the approved existing accounting model; aligns API and database privilege semantics; secures accounting authority data; verifies COA and period invariants; validates draft, submission and posting controls under direct and concurrent paths; closes audit event coverage for R1-sensitive changes; and verifies posted journal-to-GL consistency at the control level. Reversal/correction behavior, account retirement semantics, fiscal calendar/period reopening, required supporting references, approval separation/delegation, and retention remain blocked wherever they require institutional policy. R1 must not pretend those policies were approved. Where blocked, R1 must preserve safe denial and produce an explicit acceptance limitation rather than silently implementing an assumed workflow.

R1 does **not** implement R3 trial balance or full reporting, R2 operational controls, R4 organizational master data, R5 operational budget, R6 procurement lifecycle, R7 payables/payment/banking, R8 receivables, R9 fixed assets, or R10 production release. Existing Phase 5 supplier, draft purchase-order, Planned Budget and register surfaces remain preserved unless a concrete R1 accounting security or integrity dependency is separately identified and approved.

## 2. Repository inspection baseline

| Item | Inspection result |
|---|---|
| Working directory | `/home/codespace/su-ifms` |
| Current branch | `dev/phase-6-inspection` |
| HEAD | `360642c20714332a710cebe7dad3f9d96754e7ef` (`feat(phase-5): complete audited procurement and planned budget surfaces`) |
| Phase 5 branch | `dev/phase-5-procurement-expenses`, same commit; its `origin/dev/phase-5-procurement-expenses` tracking ref also points to that commit (local view only; no fetch performed) |
| Main branch | Local `main` at `c558328` tracking `origin/main`; not used as an implementation baseline |
| Initial worktree | No tracked modifications. Existing untracked reports and `supabase/.temp/` were present and preserved. No unexpected tracked source change was observed. |
| Target report | Confirmed absent before creation. |

Untracked files present before this mission:

* `docs/agent-reports/local-login-failure-investigation.md`
* `docs/agent-reports/local-test-user-setup-guide.md`
* `docs/agent-reports/phase-5-final-staged-diff-review.md`
* `docs/agent-reports/phase-5-selective-staging-verification.md`
* `docs/agent-reports/phase-6-comprehensive-master-plan-and-scope-reconciliation.md`
* `docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md`
* `docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md`
* `docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md`
* `supabase/.temp/`

No branches, remotes, commits, migrations, tests, databases, or hosted services were changed or accessed for this mission. The final post-creation Git status is recorded in §26.

## 3. Evidence sources and confidence limitations

### 3.1 Current repository evidence inspected

* Application layout and APIs: `app/`, `components/`, `src/lib/`, `proxy.ts`, and route/test inventory under `app/api/`.
* Accounting migration: `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` (schema, functions, triggers, RLS, policies and grants).
* Audit client privilege change: `supabase/migrations/20261209120000_audit_logs_client_privilege_hardening.sql`.
* Phase 5 migrations and SQL regressions, especially `supabase/migrations/20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`, `20261210150000_phase_5a_procurement_creation_audit.sql`, `20261210160000_phase_5_budget_planned_read_support.sql`, and `supabase/tests/`.
* Current accounting source: `src/lib/authorization.ts`, `src/lib/journal-entry-validation.ts`, `src/lib/chart-of-accounts-validation.ts`, `src/lib/general-ledger.ts`; COA, journal, period, GL, audit-history and journal-options API routes; pages and components under `app/` and `components/`.
* Current tests: accounting core API, journal submit/post, periods and period audit, GL, COA and journal validation, GL library, workflow actions and period UI components.
* `README.md` is the generic Next.js starter readme, not a project charter. Repository-local `AGENTS.md` contains the Next.js-specific instruction to consult local Next docs before code changes; no code was changed, so no framework code was written.

### 3.2 Planning records reconciled

The following required records exist and were inspected, together with relevant audit/security/implementation reports discovered under `docs/agent-reports/`:

1. `su-ifms-r0-roadmap-authority-and-requirements-baseline.md`
2. `su-ifms-revised-master-roadmap-and-development-strategy.md`
3. `phase-6-original-roadmap-and-project-history-reconciliation.md`
4. `phase-5-final-scope-reconciliation-and-implementation-plan.md`
5. `phase-5-safe-scope-implementation-report.md`
6. `phase-5-final-independent-scope-closure-audit.md`
7. `phase-5-final-isolated-database-validation-report.md`
8. `phase-5-planned-budget-migration-reconstruction-report.md`
9. `audit-logs-privilege-remediation-plan.md`
10. `audit-logs-privilege-hardening-implementation.md`
11. `audit-implementation-independent-review.md`
12. Accounting- and period-related Phase 5 reports discovered in the report inventory.

R0 is the project-owner-approved working roadmap baseline, not University policy or implementation authorization. It defines R1 as intended; R2 planning alongside R1; R3 after accounting-control foundations; R4–R9 conditional; R10 as the final gate if production release is pursued. Institutional decisions remain unresolved unless an approved source is linked.

### 3.3 Limitations

This is static repository inspection. No local database was started or queried; no tests, build, migrations or scripts were run; no `EXPLAIN`, effective ACL query, catalog query, hosted Supabase, or production system was accessed. Consequently:

* Migration grants and policies are evidence of what repository SQL declares, not proof of currently deployed/effective hosted grants, ownership, migration ledger, role inheritance or configuration.
* Mocked application tests are not evidence of effective Postgres/RLS behavior.
* Historical Phase 5 test and isolated-database results below are attributed to their reports and were not rerun here.
* Security outcomes described as risks or mismatches are derived from source definitions; exploitability and effective behavior require isolated local database tests under real database roles.
* No institutional accounting, access, period, reversal, audit retention, or approval policy was supplied as an approved decision artifact.

## 4. Current accounting architecture and data flow

### 4.1 Application and data access

The repository is a Next.js App Router application with TypeScript, React, Supabase SSR/JS and Vitest. The route structure includes COA, journal-entry, period, audit-history and GL APIs; pages include the dashboard, COA list/detail, journal creation and journal detail. Accounting UI uses client-side permission presentation in some screens, while API handlers make server-side checks through `requirePermission`. Server access uses the session-bound Supabase client (`src/lib/supabase-server.ts`), not a service role in the inspected accounting paths.

Typical data path:

```mermaid
flowchart LR
  UI[Accounting page/component] --> API[Next.js route handler]
  API --> AUTH[requirePermission / session user]
  API -->|session-bound client| PG[Postgres tables and RLS]
  API -->|journal creation RPC| FN[create_journal_entry]
  PG --> TR[Constraints and trigger functions]
  TR --> AUD[Audit log trigger]
  PG --> GL[Posted-only GL query]
```

UI permission checks control visibility and user feedback; they are not security boundaries. API checks are stronger but do not replace RLS, ACL and database invariant enforcement. Security-definer functions and role/permission tables form part of the trusted authorization boundary and need a complete effective privilege review.

### 4.2 Accounting data objects

The baseline migration defines:

* `chart_of_accounts`: unique account code; account name/translated labels; type constrained to asset, liability, equity, revenue or expense; normal balance constrained to debit/credit; self-referencing parent with delete restrict; `is_postable`, `is_active`, creator and timestamps.
* `journal_entries`: unique entry number, date, description, reference, status (`draft`, `submitted`, `posted`, `reversed`), creator, approver, posting time and nullable period FK with delete restrict.
* `journal_entry_lines`: FK to journal and account with delete restrict; line number uniqueness per journal; `numeric(20,2)` debit/credit, nonnegative constraints and exactly one positive side per line.
* `accounting_periods`: name/year/type/start/end/status (`open`, `closed`, `locked`), close actor/time and creator/timestamps; unique `(period_name, financial_year)` and end date not before start; no declared overlap exclusion was found.
* `audit_logs`: actor FK `ON DELETE SET NULL`, event/action/module/table/record, old/new JSON snapshots, IP field and timestamp.
* `permissions`, `roles`, `role_permissions`, `user_roles`, and `profiles` for permission resolution.

There is no separate materialized ledger table in the inspected schema. The GL is assembled from posted journal headers and lines. Do not treat the existence of the `reversed` status as evidence that correction support exists.

## 5. Current-state capability inventory

| Capability | Current source evidence | Status and limitation |
|---|---|---|
| Authentication | `proxy.ts` calls Supabase `getClaims`; `src/lib/authorization.ts` calls `auth.getUser`; `supabase-server.ts` creates SSR client. | Implemented at application boundary; API JSON behavior, expired/invalid session behavior and exhaustive route coverage remain unverified. |
| Permission resolution | `getUserAuthorization` reads profile and role/permission relations; `has_permission(module,action)` is SECURITY DEFINER and uses `auth.uid()` with empty search path. | Implemented but effective permission-table integrity and ACLs are not secure by static migration declaration; runtime database verification absent. |
| COA read/create/edit/delete | `app/api/chart-of-accounts/*`, COA pages and validation helpers. List requires `accounting.view`, create `accounting.create`, patch `accounting.edit`, delete `accounting.delete`; API has input allowlist, hierarchy checks and usage checks. | App-side controls exist. Direct database parity and race conditions are incomplete. List is capped at 500 without pagination; invalid filters are silently ignored. |
| COA integrity | Unique account code, type/normal balance constraints, hierarchy triggers, self/parent FK; journal-line FK uses RESTRICT. | Some invariants are database-enforced. Deactivation policy, effects on historic reports, other-reference inventory, cycle/concurrency coverage and hard delete behavior need closure. |
| Journal create | UI and `POST /api/accounting/journal-entries`; shared decimal validation and account/period lookup; RPC `create_journal_entry` inserts header and lines in a DB transaction and validates balance/account/period if supplied. | Stronger supported path exists; direct table INSERT grants create a bypass surface requiring closure; required context and optional period/reference policy are unresolved. |
| Journal submit/post | API validates persisted rows then conditional state update; DB trigger validates transition, period and balance, sets approver/post timestamps on posting, prevents posted/reversed header changes. | Significant control foundation. API/RLS action mismatch, direct-write metadata/transition paths, line race behavior and concurrency/replay need actual DB verification. |
| Journal correction/reversal | Trigger rejects setting `reversed`; search found no reversal API or function. | Missing. Safe denial exists; policy-dependent workflow is blocked. |
| Periods | API lists/creates; separate close/lock handlers; trigger prevents locked modification, close with draft/submitted journals, and invalid status transition. | Partial. Open-to-open field changes are permitted by trigger; overlap/fiscal policy/reopen behavior and direct DB metadata boundaries are unresolved. |
| GL | `GET /api/accounting/general-ledger` requires accounting.view; fetches posted entries, date filters, deterministic ordering and pagination; `src/lib/general-ledger.ts` aggregates. | Read-only posted-only account activity foundation. No full trial balance or R3 reports. Date filtering is not a substitute for approved period semantics. |
| Audit | Baseline row triggers use `record_accounting_audit` (SECURITY DEFINER, empty search_path); audit log RLS requires `audit.view`; Phase 5 migration revokes client audit write privileges and grants SELECT to authenticated. | Event foundation and Phase 5 privilege hardening exist. Coverage, actor survival, snapshot minimization, direct truncate/effective access and retention remain unresolved or unverified. |
| Automated tests | Unit tests for journal validation, COA hierarchy, GL, workflow action UI; route tests for journal submit/post, periods, GL and accounting core; SQL tests for Phase 5 audit/procurement/B1/budget. | No inspected end-to-end auth tests or SQL accounting RLS/transition/concurrency suite establishing full R1. Historical totals are not R1 coverage evidence. |

## 6. Authentication and authorization findings

### 6.1 Authentication surface

`proxy.ts` applies to almost all paths except static/image/assets and redirects requests without claims to `/login`. Its matcher includes `/api/*`. Accounting route handlers also call `requirePermission`, which calls `auth.getUser()` through the session client and resolves permission. The API routes generally return a JSON 403 when permission is absent, but authentication failure is represented by the same false permission result unless the proxy intercepts first. Since proxy redirect is global, direct API clients can receive a redirect/HTML login path rather than a stable JSON 401 contract. Proxy uses `getClaims()` while authorization separately uses `getUser()`; expired/invalid token and refresh interactions require direct tests.

Required R1 closure: maintain page redirects for interactive navigation if appropriate, but establish a consistent API unauthenticated response contract; enumerate all protected page/API routes and test unauthenticated, expired, invalid, authenticated-without-permission, and permitted paths. Add object-level tests for guessed IDs to ensure 404/403 behavior does not disclose protected records beyond approved behavior.

### 6.2 Permission and database authorization surface

Permission strings in the app include `accounting.view`, `create`, `edit`, `delete`, `approve`, `close_period`; audit-history reads use `audit.view`. RLS calls `has_permission`. Baseline policy definitions and table grants must be reconciled rather than relying on route guards.

**High-priority static finding:** the baseline explicitly grants extensive DML and administrative table privileges (including `TRUNCATE`) on `permissions`, `profiles`, `roles`, `role_permissions` and `user_roles` to `anon` and/or `authenticated`, while policies are SELECT-only for most relationship/role tables and own-profile insert/update. Because `TRUNCATE` is not governed by row-level policies, row policies alone do not make these grants safe. The exact effective privileges after migration history and Supabase defaults are not verified. R1 must include a least-privilege ACL remediation for the authorization source tables, function EXECUTE privileges, sequence privileges if applicable, inherited role paths and PUBLIC defaults, plus integration assertions using actual `anon`/`authenticated` roles. Keep legitimate administrative provisioning outside end-user access and document its controlled path.

Table RLS is enabled but not forced in the baseline for the accounting and authorization tables. Table owners/service roles can bypass ordinary RLS; that is expected in some operations but must be explicit and limited. The baseline grants broad write privileges to `service_role`, which is privileged by design; user-facing accounting handlers inspected use session clients. No hosted configuration was queried.

`has_permission` is SECURITY DEFINER, owned by postgres and uses empty `search_path`; these are positive controls. Inventory all function owners, security-definer flags, search paths, execute grants and called objects in the implementation migration tests. Revoke client EXECUTE where a function is trigger-only or privileged and direct invocation is not part of an approved API. Avoid assuming that trigger function EXECUTE grants create a trigger bypass; assess actual callable signatures and behavior.

### 6.3 Action map to close

| Surface/action | Current app permission | DB enforcement evidence | Required R1 review |
|---|---|---|---|
| COA list/detail/search | `accounting.view` | COA SELECT RLS with `has_permission` | Pagination/filter contract, API auth status, direct PostgREST read. |
| COA create | `accounting.create` | INSERT RLS; broad authenticated table INSERT | Bind immutable/system fields, validate DB invariants and creator. |
| COA edit/deactivate | `accounting.edit` | UPDATE RLS; triggers cover hierarchy rules | Field-level permissions, database parity, history/lifecycle decision. |
| COA delete | `accounting.delete` | DELETE RLS; parent and journal FKs restrict some use | Other references, race-safe DB guard, policy decision. |
| Journal create | `accounting.create` | RPC check plus direct INSERT policy; lines insert policy | Eliminate/close direct bypass, exact RPC ACL, caller-owned metadata. |
| Journal draft edit/line changes | route/page path; `accounting.edit` for header edits, lines policy includes edit/create + draft | Header trigger only draft edits; line trigger locks parent status | Ensure coherent required permissions and prevent spoofed ownership or cross-entry line edits. |
| Journal submit | API checks `accounting.create` | Header UPDATE policy does not clearly permit create-only; edit can satisfy RLS; trigger validates | Align permission action and DB policy without inventing maker/checker role assignments. |
| Journal post | `accounting.approve` | RLS approve submitted->posted plus trigger checks approve | Verify all direct paths, identity, atomicity, permission separation policy. |
| Period create | `accounting.create` | INSERT policy; broad authenticated insert | Bind creator/system fields; validate direct insertion and overlap policy. |
| Period close/lock | `accounting.close_period` | UPDATE RLS; transition trigger guards close/lock | Restrict columns/transitions, authorize effective direct path, concurrency. |
| GL / audit history | `accounting.view` / `audit.view` | SELECT RLS | Object-level behavior, direct API/DB and privacy. |

Permission assignment to real staff roles and separation of duties are **UNRESOLVED — institutional confirmation required**. Technical implementation must use approved permission identifiers without inventing job titles or authority.

## 7. Chart of Accounts findings

### 7.1 Existing behavior

`app/api/chart-of-accounts/route.ts` lists accounts, filters by search/type/status, sorts by account code and limits results to 500. It requires `accounting.view`. POST validates an allowlist, required code/name/type/normal balance, parent UUID, optional fields and invokes shared normal-balance/parent rules before insert under `accounting.create`. The `[id]` API provides detail with parent/children and optional audit history if `audit.view`; PATCH checks `accounting.edit` and validates merged hierarchy; DELETE checks `accounting.delete`, children, journal lines, then deletes. COA UI conditionally renders create/edit/delete controls based on `/api/me` permissions and exposes search/type/status filters.

Migration constraints enforce unique code, allowed account type and normal balance values, no self-parent, parent FK RESTRICT. Triggers validate parent type/postability and hierarchy cycles. `journal_entry_lines.account_id` has `ON DELETE RESTRICT`. Current tests cover shared validation helpers; route-level and SQL direct-path evidence is not enough to establish a consistent full lifecycle boundary.

### 7.2 Gaps and policy boundaries

* API read-before-write checks for parent/child transitions can race; DB triggers are the stronger enforcement point but do not establish every application lifecycle rule or approved history policy.
* A database client with table UPDATE privilege can attempt fields outside API allowlists unless column privileges/triggers constrain them. `created_by`, identifiers, and timestamps need protected treatment.
* Delete API checks child/journal usage, and FKs catch some concurrent/referenced deletes, but direct database protections must cover every financial-history relationship. It is not established whether additional future modules reference accounts.
* Deactivation is an editable field. The repository does not establish whether inactive accounts remain report-visible, whether a historical account can be reactivated, whether child accounts can be deactivated, or whether an account used in any journal may be retired.
* `validateAccountNormalBalance` encodes a conventional type-to-normal-balance mapping. It is an existing technical rule, not independently verified University accounting policy; R1 planning should preserve it only if the project owner/institution confirms the accounting model or records it as an explicitly accepted product assumption.
* Read list cap 500 without pagination can omit accounts from UI and parent choices at scale. R1 should make list/detail search complete and deterministic without expanding into general reporting.

Required institutional decision: `INST-ACC-02` (R0) — account deactivation/retirement/deletion and historic reference behavior. Until approved, R1 can safely preserve FK restrictions, prevent destructive removal when referenced, prevent editing protected system fields, and keep uncertain lifecycle transitions unavailable; it cannot claim complete ACC-03 policy acceptance.

## 8. Journal validation, lifecycle, posting and correction findings

### 8.1 Create and input validation

The UI (`app/journal-entries/new/page.tsx`) provides entry date, description/reference, period and lines; it uses JavaScript numeric totals for display and sends numeric amounts. Shared `src/lib/journal-entry-validation.ts` validates ISO date, nonempty header description, optional reference type/period UUID, at least two lines, account UUID, line description type, decimal format/precision, nonnegative and one-sided line values, safe JSON numeric amounts and exact cent totals. API then checks that accounts exist/active/postable and optional period is open/date-valid. `create_journal_entry` repeats permission/date/description/line/account/period and balance checks and inserts header/lines atomically.

Not established: whether period assignment is required at draft creation (the RPC allows null; submit requires a period); which references/documents are mandatory; minimum line/header context; duplicate/replay/idempotency semantics; precision/currency treatment; whether a draft may be created unbalanced (UI prevents it, database RPC currently requires balance at creation). These are business/accounting rules requiring confirmation where the source does not settle them. UI `number` parsing and `Math.round` should not be the authoritative arithmetic boundary; DB numeric and shared integer-cent logic should remain authoritative.

Direct header/line table grants make the RPC not the only possible data path. R1 should restrict direct insert/update/delete to what the supported lifecycle requires, bind creator and server-owned fields, and test malformed JSON/direct PostgREST or SQL paths. It should not remove needed supported draft editing.

### 8.2 State transition matrix from current source

| Current state | Requested transition | Source behavior | Required actor / current enforcement | Audit evidence | R1 plan / unresolved policy |
|---|---|---|---|---|---|
| none | create `draft` | RPC validates and creates; direct INSERT also appears granted/policy-enabled | API/RPC checks `accounting.create`; DB insert policy checks create; insert trigger validates initial fields | Header/line audit triggers on row changes | Make supported creation boundary authoritative; prevent forged creator/system metadata. |
| draft | edit draft | Header trigger allows business-field changes while protecting ID/creator/created/approval/post metadata; lines trigger locks parent and permits draft-only | API should require edit; DB policies include create/edit combinations on lines | Audit row snapshots | Verify permission mapping and scope; maker/creator ownership policy needs institutional decision. |
| draft | submitted | Trigger requires open period, in-range date, balance; preserves business fields | API checks `accounting.create`; RLS policy mismatch described above; trigger checks invariant but not clearly submit permission | Journal header audit event | Align action policy with approved submit authority. No review stage is assumed. |
| submitted | posted | Trigger checks `accounting.approve`, open period/date/balance, sets approver and timestamp; submitted details immutable during posting | API `accounting.approve`; RLS and trigger enforce approve | Header audit update snapshot | Verify direct API/DB, concurrency, maker/checker decision. |
| submitted | reject/return | No route/transition found | None | No event | Do not invent; decide whether required and authority if needed. |
| draft/submitted | cancel | No supported transition found | None | No event | Unresolved requirement; leave outside until approved. |
| posted | reverse/adjust | Header immutable; trigger rejects `reversed` transition and directs to absent workflow | No route/function found | No linked correction event | Missing JE-04. Policy decision required for correction type, period/date, full/partial, linkage and posting. Keep denial until approved. |
| posted/reversed | edit/delete | Trigger rejects header update; FKs restrict delete; line trigger only permits draft | DB protections in source; effective ACL still needs test | Audit trigger would record permitted updates, but blocked action has no committed audit event | Preserve immutability; verify every direct path and role. |

Database trigger `enforce_journal_entry_balance` revalidates balance and period on submit/post, which is a stronger boundary than preflight route checks. It selects the accounting period `FOR UPDATE`; create RPC also locks a specified period. Application update is conditional on old status, reducing repeated-request races. Still required: transaction-bound integration tests for concurrent submit/post/period close, request replay, line modification race, rollback and audit cardinality. The migration’s exact locking interaction with line writes and period updates must be verified with reproducible local SQL tests, not inferred from source alone.

### 8.3 Correction and reversal

There is no implemented correction/reversal workflow in the inspected routes or migration function set. The `reversed` enum/check is only a representable value; the trigger explicitly refuses the transition. R1 can technically preserve immutability and denial while defining extension points and tests, but cannot finish the institutional behavior of JE-04 without `INST-ACC-01` approval. Any later-approved design must establish original-entry immutability, correction linkage, actor/time/audit linkage, full or partial amount treatment, date/period rules, double-correction prevention, atomicity, and GL representation. Do not mark JE-04 complete until approved path is implemented and evidence reconciles both original and correcting entries.

## 9. Fiscal-period findings

The schema supports monthly, quarterly and annual period labels, arbitrary financial-year text, dates, and open/closed/locked status. It enforces unique name/year and end >= start, but not period non-overlap, sequence completeness or approved fiscal-year boundaries. Period API validates input shape and date ordering; create uses `accounting.create`. Close API checks for draft/submitted journals before conditional status change; the database trigger repeats the pending-journal guard, binds `closed_by`/`closed_at` to the authenticated user and blocks closing if pending entries remain. Locking is closed-to-locked and protects fields; locked rows cannot be modified. The trigger allows open-to-open updates and does not restrict changes to dates/name/type/financial year. Table grants/policies should be evaluated for direct mutation and column protection.

No reopen transition is implemented. No approved fiscal-year calendar, closing schedule, overlap rule, reopen authority, or behavior for posted correction in a closed/locked period was found. These decisions are **UNRESOLVED — institutional confirmation required** under R0 `INST-PER-02` and `INST-ACC-01`. R1 may enforce mechanically valid dates and safe monotonic state transitions once policy is approved; it must not invent calendar values or silently prohibit/allow overlaps as policy.

## 10. General Ledger findings

`app/api/accounting/general-ledger/route.ts` requires `accounting.view`, validates optional start/end dates, selects only `journal_entries.status='posted'`, includes lines and COA data, pages at 500 entries with deterministic ordering by entry date/created time/id, then calls `buildGeneralLedger`. `src/lib/general-ledger.ts` aggregates exact decimal strings and attaches hierarchy parents. Library tests cover date ranges, posted-only behavior, hierarchy and reversed/draft/submitted exclusions. Dashboard shows account activity and explicitly excludes non-posted states.

This is a read-only account activity/ledger foundation, not a complete R3 trial balance, financial statement, close report or export suite. R1 verification should prove every posted line appears once with exact debit/credit in the proper account/date range; aggregate totals reconcile to posted journal totals; stable ordering and account-history visibility remain correct for inactive accounts. The query’s date interval behavior, completeness beyond 500-entry pages, unusual equal timestamps and performance need tests. Period filtering is not currently an explicit period ID filter, and policy-defined opening/closing balance semantics are not established. Reversal is not supported; therefore no correcting-entry representation is currently validated.

R1’s GL scope is consistency and authorization foundations only. Full trial balance and reports are R3.

## 11. Auditability findings

The baseline `record_accounting_audit()` SECURITY DEFINER trigger function (postgres-owned, empty search path) writes `auth.uid()`, operation, `accounting` module, table, record ID, description, and full OLD/NEW row JSON. Relevant triggers cover accounting periods, COA, journal entries and journal lines. Audit SELECT RLS requires `audit.view`. The Phase 5 audit-hardening migration revokes `anon`/`authenticated` table privileges and re-grants authenticated SELECT; its historical SQL regression checks privilege and append-only behavior. Audit row actor FK uses `ON DELETE SET NULL`, so deleting an auth user can remove direct actor identity. Full-row snapshots can include fields that should be minimized or redacted based on approved policy. `ip_address` exists but the inspected trigger does not populate it.

R1 must enumerate all sensitive R1 events (COA create/update/deactivation/delete; journal create/edit/submit/post; line mutation; period create/close/lock and any approved reopen/correction), establish exactly-once event behavior for successful committed actions, reliable actor/time, old/new scope, event linkage and read authorization, and prove no caller can forge, alter or truncate audit history. Failed-attempt/security monitoring is not currently established by accounting row triggers and belongs with R2 unless specifically approved for R1 transaction audit. Retention, purge, user deletion handling and event-content policy remain `UNRESOLVED — institutional confirmation required` under `INST-AUD-01`; no retention duration may be invented.

## 12. Complete R1 requirement traceability matrix

Original sources are the supplied historical project report **Appendix B** and its related **Appendix C** suggested acceptance criteria, preserved by `docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md` and the R0 baseline. They are proposals, not automatic University approvals. R0 associates these requirements with R1/R2/R3/R10 as appropriate.

| ID and requirement | Original source | Current implementation evidence | Status and gap | Proposed R1 work / layers | Dependencies and decision | Acceptance and verification evidence | Can fully implement without unresolved institutional decision? |
|---|---|---|---|---|---|---|---|
| **AUTH-01** Protected financial areas require authentication. | Appendix B AUTH-01; Appendix C authentication criterion. | `proxy.ts` checks claims broadly; API handlers separately use `requirePermission`; all accounting pages/API listed in §6.1. | **Partially implemented; full behavior unverified.** API requests may be redirected; expired/invalid session and route coverage absent. | WP1: explicit protected route inventory; API JSON 401 behavior; page auth behavior; server session checks and object-level responses. Impacts proxy, auth helper, all accounting APIs/pages and E2E tests. | Technical: Supabase session contract. Owner confirms protected area boundary. No University business policy needed. | Every accounting page and endpoint has unauthenticated/invalid/expired negative tests; permitted session still works; API returns documented JSON status; no data side effect. | **Yes**, subject to agreed product auth behavior and test environment. |
| **AUTH-02** Server-side permission enforcement for every privileged financial action. | Appendix B AUTH-02; Appendix C server-side authorization criterion. | API permission checks; `has_permission` SECURITY DEFINER; RLS policies. Baseline grants expose broad role/permission/profile privileges; journal submit API/RLS mismatch; direct table paths exist. | **Partially implemented; serious static ACL concerns; effective hosted state unverified.** | WP2: action-object matrix, least-privilege grants/RLS/function ACL, permission-source hardening, API/database parity, actual-role tests and direct PostgREST attempts. | `INST-PER-01` delegation/separation is unresolved; exact mappings need institutional approval. R2 coordinates operations/security. | For each action and object: actual permitted actor succeeds; anon/no-permission/adjacent permission/forged ID/direct API/direct DB fail with no side effect; effective grants and RLS proven. | **Partly.** Technical boundaries can be closed; real role/action mapping and segregation cannot. |
| **ACC-01** Authorized users can view/search COA. | Appendix B ACC-01; Appendix C auth/account criteria. | COA GET/detail APIs, page filters, ordered list, `accounting.view`; query limit 500. | **Implemented at app surface; insufficiently validated.** Pagination/completeness and DB direct-access tests missing. | WP3: complete paginated search/filter contract, deterministic result details, auth/RLS tests and user states. | WP2 authorization. Owner decides supported product search behavior; no accounting policy required. | Authorized full dataset search/detail; unauthorized UI/API/direct DB denied; deterministic pages and complete dataset proof. | **Yes** technically. |
| **ACC-02** Restrict COA creation/editing to authorized roles. | Appendix B ACC-02; Appendix C authorization criterion. | API checks create/edit; UI permission gating; RLS policies and constraints. Broad authenticated grants; creator/system columns not clearly restricted at DB. | **Partial; app path exists, DB enforcement incomplete/unverified.** | WP2/WP3: column ACL or DB guards, caller ownership, field allowlist parity, actual role/direct API/database tests. | Role mapping/stewardship `INST-PER-01` and account stewardship authority need institutional confirmation. | No-permission cannot create/edit via UI, API or direct client DB; authorized actor can; protected fields cannot be spoofed. | **Technical restriction yes; authoritative role assignment no.** |
| **ACC-03** Prevent destructive removal of historically referenced accounts absent approved rules. | Appendix B ACC-03; Appendix C account-history integrity. | API refuses child/journal-line use; COA parent and JE line FKs use RESTRICT; inactive status exists. | **Partial; institutional lifecycle unresolved; direct race/history inventory incomplete.** | WP3: DB-level reference guards and test all references; preserve history; define technical deactivate/delete controls consistent with approved policy. | `INST-ACC-02` account lifecycle and `INST-ACC-01` accounting/history treatment. | Approved policy attached; account referenced in every relevant history category cannot be destroyed contrary to policy; old posted GL remains stable; direct database path fails. | **No** for full criterion until institution approves lifecycle and history semantics. Safe destructive prevention can be implemented. |
| **JE-01** Require valid accounts and contextual journal information. | Appendix B JE-01; Appendix C journal validation. | UI/shared validator/API/RPC check date, description, lines, active/postable accounts, decimal formats, optional period. DB enforces line side/amount and FKs. | **Partial.** Optional period at creation, references optional, minimum context/attachments and account rules are not approved; direct inserts bypass parts. | WP4: centralize contract; secure RPC/table path; DB revalidation for all critical account/period/line conditions; UI clear validation. | `INST-ACC-01`, required supporting reference decision, accounting basis, account policy. | Invalid account/state/date/amount/context rejected consistently at UI, API, RPC and direct DB; approved context rules documented; no partial header/lines on failure. | **No** for required context until approved. Technical hardening of known constraints can proceed. |
| **JE-02** Debits equal credits before submission/posting. | Appendix B JE-02; Appendix C journal balance criterion. | Shared cent arithmetic; RPC validates create; DB `validate_journal_entry_balance` and transition trigger recheck on submit/post; route prechecks. | **Partially implemented with strong database checks; direct path/concurrency/atomicity insufficiently verified.** | WP4/WP5: enforce precision and aggregate invariants on authoritative DB path; permission parity; replay/concurrency/rollback SQL tests; clear API validation mapping. | Accounting precision/tolerance is unresolved if anything other than exact cents. `INST-ACC-01`. | An unbalanced persisted draft cannot submit/post by UI/API/direct DB; clear error before posting; exact decimal totals; concurrent attempts yield one valid transition; no partial side effects. | **Exact-cent invariant can be closed technically; tolerance/business accounting treatment requires approval.** |
| **JE-03** Controlled journal status transitions. | Appendix B JE-03; supplied original accounting-process stages are proposals; Appendix C lifecycle related. | Status check and transition trigger support draft→submitted→posted, with immutability for posted/reversed; period close guards pending entries. No rejection/return/cancel. | **Partial.** State permission mismatch; no review/reject/return/cancel semantics; separation of creator/poster unknown; direct update paths need testing. | WP5: align authorized transitions and DB policy, immutable system metadata, atomic transitions and audit, concurrency/replay tests. Implement only approved stages. | `INST-ACC-01`, `INST-PER-01`, period policy. | Approved transition table and action matrix; every valid transition works exactly once; all invalid/unauthorized transitions fail at direct DB/API; actors/timestamps immutable and audited. | **No** for final workflow if approval/return/delegation stages unresolved. Minimal existing transitions can be hardened. |
| **JE-04** Correct posted journals through controlled reversal/adjustment. | Appendix B JE-04; Appendix C ledger consistency/reversal implication. | Status label exists; trigger forbids posted/reversed edits and explicitly rejects `reversed` transition; no route/function found. | **Missing; policy-blocked.** | WP6: after decision, build linked immutable correcting entry and approved full/partial/period behavior, permissions, atomic posting, audit and GL effects. Before decision preserve denial and tests. | `INST-ACC-01`, `INST-PER-01`, `INST-PER-02`. | Approved correction policy; original remains unchanged; correction linked and posted once; financial/GL totals reconcile; duplicate/concurrent correction prevented; authorized actor and audit chain proven. | **No.** Must not implement assumed accounting treatment. |
| **GL-01** Authorized users inspect ledger activity by account and period. | Appendix B GL-01; Appendix C ledger consistency. | GL route requires accounting.view; only posted entries; deterministic date/time/id pagination; exact string aggregation helper; tests cover status exclusion and date validation. | **Implemented foundation; insufficiently validated as complete ledger consistency.** It is date-range not period-ID semantics; no full R3 reports. | WP7: reconcile every posted journal line to account/date view; inactive history; complete pagination/performance/auth; correction representation after JE-04 decision. | WP4/WP5 posting invariant; `INST-PER-02` period semantics; reversal policy. | Independent SQL expected totals match GL exact amounts/counts; all posted lines appear once, no unposted lines; direct unauthorized access denied; deterministic multi-page results. | **Core activity reconciliation yes; period-specific/correction semantics may be blocked.** |
| **AUD-01** Record actor, timestamp, action and relevant before/after for sensitive changes. | Appendix B AUD-01; Appendix C auditability. | Row trigger full snapshots for accounting tables; actor `auth.uid`; audit view RLS; Phase 5 client privilege migration. | **Partial; coverage/cardinality/identity retention/privacy/effective ACL unverified.** | WP8: event inventory, actor provenance, event cardinality, snapshot minimization, protected audit writes/immutability/read access, direct path and audit tests. | `INST-AUD-01` event categories, access, retention/user deletion; `INST-PER-01` attribution. R2 monitoring distinct. | Successful sensitive change has exactly one committed event with actor/time/action/approved before-after; failures have no false success event; clients cannot alter/truncate; approved reviewer can read. | **Technical event capture yes; policy completeness/retention no.** |

## 13. Appendix C acceptance mapping

The eight criteria are suggested project acceptance criteria, not institutional approvals. Sources: original Appendix C as preserved in the Phase 6 reconciliation and R0 report.

| Criterion | Related IDs | Current evidence/status | Required eventual evidence and gate |
|---|---|---|---|
| **AC-AUTH — Authentication:** unauthenticated user cannot open protected finance pages or call protected finance APIs. | AUTH-01 | Proxy claim check and server API checks exist; broad proxy redirects API; no complete E2E route matrix inspected. **Partial/unverified.** | Browser and raw HTTP tests for all protected pages/API, invalid/expired sessions, consistent API JSON 401; independent route inventory review. |
| **AC-AZ — Authorization:** user without account-management permission cannot create/edit/delete via UI or direct API. | AUTH-02, ACC-02 | UI/API checks and COA RLS exist; migration grants and direct database paths raise concerns; no effective current DB verification. **Partial/unverified.** | Actual-role UI, direct HTTP and PostgREST/database negative/positive tests; effective ACL/RLS assertions and zero side effects. |
| **AC-JE — Journal validation:** unbalanced journal rejected with clear validation before posting. | JE-01, JE-02 | Shared/API/RPC and trigger checks exist; tests include route/unit paths, not proven full direct/concurrent DB boundary. **Partial.** | SQL-backed unbalanced draft, direct mutation, submit/post, error propagation, exact decimal and concurrency tests; user-visible clear conflict/validation message. |
| **AC-ACC — Account history:** account referenced by financial history follows approved deactivation/deletion policy. | ACC-03 | API checks child/journal line; FKs restrict deletion; inactive flag. **Partial; policy unresolved.** | Institutional lifecycle approval plus test matrix for all current/future references and historical GL/report stability. |
| **AC-AUD — Auditability:** reviewer identifies who performed sensitive action and when. | AUD-01 | Trigger stores auth.uid and created_at; audit history route/UI for some records; actor deletion sets user_id null; event set/permissions not fully verified. **Partial.** | Role-based reviewer scenario for each event; actor/time/action and approved before/after evidence, immutability test, identity handling policy. |
| **AC-GL — Ledger consistency:** posted transaction consistent in journal and ledger views. | JE-02, GL-01, JE-04 | Posted-only GL and tests exist; no direct DB reconciliation report or reversal coverage. **Implemented foundation, acceptance unverified.** | Independent expected-data reconciliation across journal/lines/GL, every page, totals and correction behavior after policy approval. |
| **AC-RECOVERY — Recovery:** documented backup restored in controlled environment. | Operational dependency, principally R2/OPS-01 | No R1 evidence. R0 says R2 operational controls required before production; historical reports say hosted validation absent. **Deferred to R2/R10.** | Approved service objectives and R2 controlled restore evidence, reviewed independently. R1 must provide reproducible schema/migration assumptions. |
| **AC-UAT — User acceptance:** authorized finance representatives confirm end-to-end scenarios. | R1, R3 and R10 | No institutional UAT/sign-off evidence in current records. **Outstanding.** | Approved tester authority/scenarios and recorded sign-off; R10 gate. Names and roles unknown. |

## 14. Institutional decision register

Every row below remains **UNRESOLVED — institutional confirmation required** unless a future approved decision artifact is linked. R0 identifiers are preserved. The responsible owner is unknown and intentionally not inferred.

| Decision ID | Exact question | Why it matters / affected R1 requirements | Technical alternatives that can be prepared without choosing policy | Consequence of proceeding without decision | Evidence / approval required; owner |
|---|---|---|---|---|---|
| **INST-ACC-01 — Accounting basis and journal policy** | What accounting basis and approved journal context, review, approval, posting, correction and reversal rules apply? | JE-01–04, GL-01, AUD-01; determines lifecycle and ledger meaning. | Model configurable transition and linkage structures; retain immutable posted entries and deny unsupported transitions. | Cannot claim complete journal lifecycle, correction, or dependable correction-aware reporting. | Approved University accounting procedure with effective date and authorized approver. Owner unknown. |
| **INST-PER-01 — Delegation and segregation** | Which approved actors/actions may create, edit, submit, review, approve/post, correct, maintain COA/periods and review audit? Must maker and poster differ? | AUTH-02, ACC-02, JE-03/04, AUD-01. | Permission/action matrix, separate permission keys, configurable assignment schema; no job-title assignment. | Cannot validate real authority or segregation; only technical permissions can be tested. | Authorized role/action/delegation and separation matrix; owner unknown. |
| **INST-ACC-02 — COA lifecycle** | When may accounts be deactivated, retired, reactivated, edited or deleted, especially after historical use? | ACC-01–03, JE-01, GL-01. | FK protection, immutable identifiers, soft-state technical model, historical references; do not decide allowed lifecycle. | ACC-03 cannot receive full acceptance; reports/posting treatment at risk. | Approved COA lifecycle and historical treatment policy. Owner unknown. |
| **INST-PER-02 — Fiscal periods** | What fiscal calendar, period naming, overlap/completeness rules, close/lock/reopen authority and correction-date behavior apply? | JE-01–04, GL-01. | Schema supports validated ranges/status; tests can enforce basic start<=end and transition safety while policy is absent. | Cannot assert full posting date/period correctness or report-by-period meaning. | Approved fiscal calendar and period operation policy. Owner unknown. |
| **INST-REF-01 — Supporting context** | Which references, supporting documents, descriptions or source identifiers are mandatory at header/line and at which stage? | JE-01, AUD-01. | Extend nullable reference/document metadata only after data classification and requirements; preserve current fields pending decision. | Cannot define “contextually complete” acceptance; adding arbitrary fields risks collecting excess data. | Approved journal evidence/context catalogue and classification. Owner unknown. |
| **INST-DEC-01 — Amount precision/tolerance** | Is exact two-decimal equality required, and what currency/rounding/tolerance treatment is approved? | JE-01/02, GL-01. | Preserve numeric(20,2) and exact integer-cent comparison as current baseline; isolate decimal logic. | Currency/rounding edge cases cannot be accepted for all intended uses. | Approved accounting precision and currency treatment. Owner unknown. |
| **INST-AUD-01 — Audit/records** | Which actions/fields must be audited, who may review, how actor identity survives account deletion, and what retention/purge rules apply? | AUD-01; affects privacy and audit controls. | Immutable append-only technical log, event metadata minimization, no invented retention. | Cannot claim complete auditability or retention compliance. | Approved event/access/records/retention policy. Owner unknown. |
| **INST-AUD-02 — Audit snapshots/privacy** | Which row fields may appear in before/after snapshots, and what sensitive data must be excluded or masked? | AUD-01. | Use event allowlists and minimize stored data; defer sensitive fields pending classification. | Full-row JSON can over-collect or expose fields; sparse events may omit needed evidence. | Approved data classification and audit evidence requirements. Owner unknown. |
| **INST-UAT-01 — Finance acceptance** | Who is authorized to validate agreed accounting scenarios and sign acceptance? | AUTH-01/02, ACC, JE, GL and R10. | Prepare evidence matrix with role placeholders; no person or office named. | Developer and automated test results cannot establish institutional acceptance. | Approved UAT authority/scenarios/sign-off record. Owner unknown. |

R0 also registers operational decisions `INST-OPS-01/02` for recovery objectives and hosting/operations. They are not R1 implementation scope, but R1 must coordinate with R2 on audit/monitoring distinction, migrations, reproducibility and evidence. Do not set backup frequency, retention, RPO/RTO or hosting assumptions here.

## 15. Dependency-ordered implementation work packages

This is a proposed sequence for the later approved implementation mission. Any work package that encodes an unresolved institutional rule must stop at its decision gate; it must not substitute a technical default. Likely file paths identify inspected current locations, not an authorization to change them now.

### WP0 — Approved rules and repeatable security test harness

**Purpose:** turn approved institutional decisions into a traceable action/state matrix and prepare reproducible local database fixtures using the repository migration history.

* **Scope:** map actor categories to permission names only from approved authority; catalog route/table/function/object operations; record R1 rules and unresolved status; establish clean disposable local database setup and migration assumptions.
* **Likely areas:** `docs/` decision records; `supabase/tests/`; existing `app/api/accounting/*` tests and test support.
* **Tests/evidence:** migration-chain reproducibility; test-role setup for anon/authenticated and supported privileged roles without secrets in repository; no production/hosted test.
* **Dependencies:** owner approval of R1 plan; institutional decisions may be placeholders but policy-dependent acceptance cannot be claimed.
* **Risk/rollback:** avoid seeding invented staff/role mappings; use synthetic test actors and transaction rollback.
* **Acceptance:** each R1 requirement maps to a specific route/object/grant/policy/function/test and has a decision status; a fresh local database can reproduce the baseline without touching unrelated local projects.

### WP1 — Authentication boundary and API response contract (AUTH-01)

**Purpose:** ensure protected accounting pages and APIs have deliberate behavior across missing, expired and invalid sessions.

* **Scope:** page/API route inventory; preserve interactive redirect if desired; ensure API requests yield JSON 401; remove accidental bypasses; verify session refresh and invalid token; object-ID authorization response policy.
* **Likely areas:** `proxy.ts`, `src/lib/authorization.ts`, `src/lib/supabase-server.ts`, accounting APIs under `app/api/`, auth tests and browser E2E if configured.
* **Database:** no required schema change unless identity policy review finds it necessary.
* **Tests:** every route unauthenticated and invalid/expired; permitted authenticated path; direct raw HTTP (not only mocked handler); no redirects/HTML on API contract; guessed/foreign object IDs.
* **Dependencies:** WP0 and access to safe test identity setup; project owner confirms protected route scope.
* **Risks:** matcher changes could accidentally open a page; test allowlist and fail-closed defaults.
* **Acceptance:** complete route inventory with positive/negative evidence; pages protected; APIs return stable JSON auth status; no privileged query/write before auth.

### WP2 — Authorization authority-store and least-privilege closure (AUTH-02)

**Purpose:** make role/permission data and database grants trustworthy, and align API, Postgres and UI authorization.

* **Scope:** effective ACL inventory for every accounting and authorization table, column, sequence and function including PUBLIC, anon, authenticated, service role, owner and inherited roles; revoke unnecessary mutation/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN rights; restrict authority-table provisioning; assess RLS enabled/forced behavior, SECURITY DEFINER owner/search_path and EXECUTE grants; resolve journal submit permission mismatch in coordination with approved action matrix; restrict system metadata and direct table operations.
* **Likely areas:** additive `supabase/migrations/*` hardening migrations; SQL tests; `src/lib/authorization.ts`; all accounting route handlers; permission-loading/UI tests.
* **Schema strategy:** prefer additive, forward-only grants/policies/triggers with explicit role cleanup and comments; avoid editing historical migrations. Revoke broad grants before narrowly regranting needed SELECT/insert/update rights. Account for existing deployed drift by testing fresh chain and documented upgrade state. Exact SQL awaits later implementation review.
* **Tests:** effective privilege checks via catalog/`has_table_privilege`, `has_column_privilege`, function EXECUTE and role inheritance; transaction-level attempts as anon/authenticated; direct PostgREST and API; positive access for approved actions; authority-table tampering and truncate denial.
* **Decisions:** `INST-PER-01` needed for real actor mapping/separation; technical least privilege can proceed independently.
* **Acceptance:** no ordinary client can mutate role/permission assignments or bypass RLS; each action has consistent UI/API/DB permission; function-only paths cannot be invoked outside intended role; all outcomes evidence-backed.

### WP3 — COA data boundary, full read behavior and lifecycle protection (ACC-01/02/03)

**Purpose:** preserve accurate COA discovery and make creation/edit/removal rules consistent across application and database paths.

* **Scope:** pagination beyond 500, deterministic filtering/search; account create/edit field allowlists and creator/system fields; enforce hierarchy/type/postability invariants at authoritative DB boundary; race-safe child/parent checks; protect all historically referenced accounts; deactivate behavior only as approved; keep historical accounts visible as required by policy.
* **Likely areas:** `app/api/chart-of-accounts/route.ts`, `[id]/route.ts`, `app/chart-of-accounts/*`, `src/lib/chart-of-accounts-validation.ts`, baseline trigger semantics via additive migrations, COA unit/API/SQL tests.
* **Tests:** direct inserts/updates/deletes; code uniqueness; invalid type/normal balance; parent cycle/race; referenced account delete; inactive account in journal and historic GL; UI pagination/search; authorized and unauthorized role matrix.
* **Decision gate:** `INST-ACC-02`, plus `INST-ACC-01` for historical accounting behavior. Until approved, preserve restrictive delete, do not add irreversible lifecycle actions.
* **Acceptance:** no direct path bypasses approved invariants; complete list is discoverable; protected historical references remain stable; documented institutional policy drives every lifecycle transition.

### WP4 — Journal context, amount and draft integrity (JE-01/02)

**Purpose:** ensure every supported creation/edit path persists valid, internally consistent journal drafts.

* **Scope:** reconcile UI and shared/API/SQL validation; use exact numeric handling; enforce date, account eligibility, line counts, one-sided positive lines, max decimal precision and approved reference/context; decide whether unbalanced drafts may exist (current RPC does not allow); make period requirement consistent; restrict direct table writes or route them through trusted DB function; protect creator, entry number and timestamps; make header+line operation atomic.
* **Likely areas:** `src/lib/journal-entry-validation.ts`, `app/journal-entries/new/page.tsx`, `app/api/accounting/journal-entries/route.ts`, `create_journal_entry` migration behavior, journal/line RLS and grants, unit/API/SQL tests.
* **Tests:** malformed direct RPC/JSON/table operations; numeric limits and exact cents; invalid/inactive/non-postable account; invalid/missing period; duplicate/replay semantics; rollback leaves no orphan lines/audit event; required context per approved catalogue.
* **Decisions:** `INST-ACC-01`, `INST-REF-01`, `INST-DEC-01`.
* **Acceptance:** the same approved contract is enforced in UI, route, RPC and direct DB boundary; clear messages; transaction atomicity proven; no policy-dependent requirement silently assumed.

### WP5 — Journal state transitions, posting and fiscal period concurrency (JE-02/03)

**Purpose:** close every supported transition under database authority and prevent unauthorized, repeated or concurrent posting.

* **Scope:** approved state-transition matrix; permission/action parity for submit and post; validate persisted lines and period inside DB transaction; bind approver/post time to authenticated actor; protect all fields for submitted/posted; lock/recheck period; race-safe close-vs-submit/post; explicit idempotent conflict behavior; reject unsupported stages.
* **Likely areas:** journal submit/post routes, workflow action component, migration trigger and RLS policies, period create/close/lock routes and migration functions, SQL integration tests and route tests.
* **Period scope:** ensure start/end and status integrity; restrict open-to-open changes and metadata fields technically; test lock, close, duplicate requests and races. Overlap, fiscal calendar, reopen and posted correction rules are enabled only after decision.
* **Tests:** all transition matrix edges, unauthorized direct UPDATE, stale status, concurrent calls, period close/post race, pending journal close rejection, atomic rollback and audit exactly once.
* **Decisions:** `INST-PER-01`, `INST-PER-02`, `INST-ACC-01`.
* **Acceptance:** only approved transitions can occur by API or direct DB; one transition wins under replay/concurrency; journal data/actor metadata correct; no post in invalid/closed/locked/out-of-range period.

### WP6 — Correction/reversal capability decision and implementation boundary (JE-04)

**Purpose:** resolve the absent correction workflow without mutating posted history or inventing accounting treatment.

* **Pre-decision scope:** retain current denial of direct reversed status; document missing capability and implementation contracts; build regression proving posted entries and lines cannot be changed/deleted and direct setting `reversed` is rejected.
* **Post-decision conditional scope:** approved full/partial correction model; linkage to original; immutable correction records; idempotence; period/date rules; permissions/segregation; atomic posting; audit chain; GL representation and reconciliation.
* **Likely areas:** new additive schema/function/API/UI only after decision; journal detail, workflow actions, GL aggregation; SQL/API/UI tests.
* **Decision:** `INST-ACC-01`, `INST-PER-01`, `INST-PER-02`.
* **Acceptance:** cannot pass JE-04 as complete before approved workflow exists and all correcting amounts, links, actors, periods, audit and GL totals reconcile.
* **Risk/rollback:** irreversible posted data; correction posting needs transaction-backed integration tests and independent accounting review. Until all gates pass, maintain safe denial.

### WP7 — Posted-only GL reconciliation foundation (GL-01)

**Purpose:** verify that the existing account activity view faithfully represents the authoritative posted journal set, without taking on R3 reporting.

* **Scope:** stable complete pagination; exact aggregation; account/date selection; inactive/historical account visibility; period filtering only according to approved semantics; correction effects only after WP6 policy approval; index/query performance review.
* **Likely areas:** `app/api/accounting/general-ledger/route.ts`, `src/lib/general-ledger.ts`, dashboard ledger components, `src/lib/general-ledger.test.ts`, route/SQL integration tests.
* **Tests:** generated known journals; SQL source versus GL exact totals, line cardinality and ordering; large (>500 header) fixtures; boundary dates; duplicate timestamps; permission failures; inactive account history.
* **Dependencies:** WP2, WP4, WP5; correction coverage depends on WP6 decision.
* **Exclusions:** trial balance, statements, export suite and full R3 reconciliation workflows.
* **Acceptance:** every posted line is represented once and only once with exact amounts; totals tie back to persisted posted journals; filter and access contracts pass.

### WP8 — R1 audit event completeness and audit-read boundary (AUD-01)

**Purpose:** establish reliable audit evidence for successful accounting-sensitive changes.

* **Scope:** event inventory and exactly-once semantics; actor binding; timestamp and event/action; approved before/after fields; audit read permission; append-only grants/triggers; failure and rollback semantics; account/user deletion actor retention design after policy decision; prevent client truncate/write.
* **Likely areas:** accounting `record_accounting_audit` triggers and audit-history endpoints/components; additive audit migration and SQL tests; `supabase/migrations/20261209120000_audit_logs_client_privilege_hardening.sql` retained as historical baseline, not edited.
* **Tests:** each create/edit/submit/post/close/lock/approved correction; exact event cardinality; actor/time; before/after fields; no audit on rolled-back operation; no forged insert/update/delete/truncate; read roles; sensitive data exclusion.
* **Decisions:** `INST-AUD-01`, `INST-AUD-02`, `INST-PER-01`.
* **Exclusion:** continuous security monitoring, alerting and retention operations belong to R2; row-level audit logs are not the monitoring system.
* **Acceptance:** approved events have tamper-resistant, actor-attributed evidence available to approved reviewer; no retention claim until decision.

### WP9 — Consolidated regression, migration review and independent closure audit

**Purpose:** demonstrate end-to-end R1 closure and preserve R0/R1 scope boundaries.

* **Scope:** rerun the complete supported suite after changes; fresh migration chain, upgrade path, ACL/RLS tests, route/UI tests, regression existing Phase 5 surfaces; reconcile report findings against all approved requirement IDs; independent reviewer inspects diff, SQL and evidence.
* **Likely areas:** all WP files; `supabase/tests/`; Vitest; documented migration instructions and reports.
* **Tests/evidence:** unit, route/API, DB, integration, browser E2E, auth/security, exact decimal, concurrency, audit, GL reconciliation, regression and nonfunctional security checks as defined in §18. Never use hosted production as a test target absent separate explicit authorization.
* **Acceptance:** all unblocked approved R1 criteria pass; blocked criteria list their institutional dependency and are not labeled complete; Phase 5 safe-scope behavior remains intact; independent audit finds no silent omission.

## 16. Database migration and schema strategy

1. Use additive, timestamp-ordered migrations; do not rewrite historic baseline migrations. New SQL must be safe both on a fresh database and on a database that has the documented existing migration chain, with explicit duplicate/idempotency assumptions.
2. Before changing grants, test the complete effective ACL and inheritance matrix. Use explicit `REVOKE` before least-privilege `GRANT`; address table, column, function, sequence, PUBLIC, anon, authenticated, service-role and owner paths. RLS policies cannot compensate for `TRUNCATE` or broad administrative grants.
3. Treat `create_journal_entry` as the supported transactional create boundary unless a reviewed design establishes an equivalent secure path. Revoke direct privileges that are unnecessary, but preserve draft editing capabilities through explicitly secured operations.
4. Encode database invariants at the strongest transactional boundary: account and period eligibility; caller/system metadata; status transitions; journal balance; posted immutability; period close/lock consistency; audit event coupling. Keep UI/API checks for clear errors, but do not rely on them as authoritative.
5. For invariants needing multiple rows, use transaction/locking strategies and concurrent tests. Document lock order across period, journal header and lines to avoid deadlocks and race conditions.
6. Prefer schema constraints and triggers over application-only preflight checks for race-sensitive protections. Do not add constraints that encode unapproved overlap, hierarchy classification or accounting policy.
7. Add SQL regression tests that assert effective privileges and policies through catalog/effective privilege functions under the actual test roles. Test SECURITY DEFINER owner, `search_path`, RLS bypass assumptions and execute privileges.
8. Preserve migrations as auditable, reproducible project history. R2 must coordinate migration-ledger governance and environment separation; R1 cannot assert hosted application or migration-ledger state.
9. Reconstructed Phase 5 Planned Budget SQL is a reconstructed artifact, not recovered original provenance. Any R1 migration must not alter that functionality absent an evidenced dependency and explicit scope approval.

## 17. API, UI and security implementation strategy

### API/shared logic

* Define a single authorization contract that distinguishes unauthenticated (401) from authenticated unauthorized (403), without confusing proxy page redirects with API response behavior.
* Keep route checks for useful response messages and enforce final permissions in RLS/grants/functions. Document action-to-object map and reject unsupported fields.
* Avoid service-role clients for end-user accounting actions. Ensure session identity propagates into DB and audit triggers; review all functions called by session clients.
* Return stable client-safe errors; keep detailed diagnostics server-side without logging secrets or sensitive financial content.
* Centralize equivalent validation where possible but retain independent DB enforcement for critical invariants. Ensure error mappings identify validation vs conflict vs internal error.

### UI

* Permission-aware controls remain usability features; server denial remains mandatory.
* Make load, empty, validation, permission, conflict, network, stale-state and success states explicit for COA, journals, periods and GL.
* Do not suggest submit/approve/reverse roles or workflow stages beyond approved decision matrix.
* COA results need complete discoverability and pagination; current 500 cap must not silently hide data.
* Use exact decimal strings in display and payload boundary where possible; client arithmetic is preview only.
* Existing journal status labels/actions must match actually supported transitions and clearly communicate that reversal is not available until approved and implemented.

### Security boundaries

* Verify authentication and permission before sensitive object lookups where appropriate; test object enumeration behavior.
* Protect request forgery/replay as applicable to cookie-authenticated APIs, rate/size limits, malformed JSON, UUIDs, SQL/PostgREST filters and query bounds.
* Ensure permission configuration is not mutable by ordinary clients; review self-profile updates to prevent changes to authorization-bearing fields.
* Verify audit content does not disclose fields beyond approved review purposes.
* All findings remain repository-level until effective isolated DB tests are run in the later implementation mission; hosted configuration remains out of scope absent authorization.

## 18. Comprehensive verification and evidence matrix

No tests were run during this planning mission. The following is the required later verification plan.

| Layer | Required verification |
|---|---|
| Unit | Decimal parser/cent aggregation boundary and numeric limits; journal context and dates; COA hierarchy/lifecycle decision logic; GL exact aggregation, sorting, pagination keys and historical accounts. |
| API | Positive/negative permission for every accounting handler; malformed body, unknown fields, object ID and response status; consistent 401/403/404/409/400 behavior; no database access before auth where required. |
| UI | Permission rendering and direct navigation; loading/empty/error/conflict/success; journal field validation and exact amount display; COA full pagination/search; supported workflow actions only. |
| Authentication E2E | Anonymous, invalid, expired, refresh and authenticated requests for every protected page and API; API requests must not receive unintended login HTML redirect. |
| Actual-role authorization | Approved synthetic role/permission combinations; positive and negative action tests; maker/checker scenarios only after institutional delegation decision. |
| Database constraints/triggers | Direct SQL/PostgREST insert/update/delete attempts for COA/journal/line/period/audit; malformed fields; system metadata spoof; status transition; posted immutability; FK/history restrictions. |
| RLS/effective privileges | Catalog assertions for grants, column grants, sequences, functions, PUBLIC and inherited roles; test `anon`, `authenticated`, function owner and service-role boundaries; prove ordinary clients cannot change permission assignments or truncate audit/authority tables. |
| Lifecycle | Every allowed and forbidden state edge; duplicate transition; missing/stale row; submit/edit/post cross-permission mismatch; no invented reject/cancel transition. |
| Decimal/balance | Exact cents, max `numeric(20,2)`, API-safe values, precision rejection, aggregate overflow, debit/credit equality, unbalanced rejection before post with clear response. |
| Atomicity/rollback | Failure after header insert, during line insert, audit trigger, or posting leaves no partial state; rolled-back transaction leaves no committed audit event. |
| Concurrency/replay | Simultaneous submit/post; duplicate requests; line edit vs submit; period close vs submit/post; account deactivation/delete vs journal create; verify transaction locks and one valid outcome. |
| Account history | Referenced and unreferenced account lifecycle cases per approved decision; child relationships; direct SQL attempts; old journal/GL visibility after allowed lifecycle action. |
| Audit | Cardinality per event, auth.uid actor, timestamp, action/table/record, relevant before/after allowlist, immutability, direct write/truncate denied, reader permissions and user deletion handling per decision. |
| Journal-to-GL reconciliation | Seed known posted/unposted entries in disposable DB; independently query posted line totals; compare every line/account/date filter to API; deterministic pagination >500 entries; inactive historical accounts. |
| Migration | Fresh database full ordered chain; upgrade from documented prior state; migration ledger records each migration; replay protection, grants/policies/functions/triggers; rollback/recovery procedure where supported. |
| Regression | Re-run existing application suite and SQL tests, specifically Phase 5 PO draft restrictions, B1 empty identity foundation, supplier/PO insertion audit, read-only Planned Budget and factual registers. No accidental redesign or weakened grants. |
| Security/performance | Injection/filter bounds, IDOR/object scope, session behavior, brute/replay considerations, query plan/index review and realistic ledger volume. Targets require owner/institutional definition where unavailable. |
| Acceptance | Finance representatives execute approved scenarios and record sign-off. Operational restore/security/release evidence is R2/R10, not replaced by R1 test results. |

Use a fresh disposable local Supabase/Postgres project with unique project identity/ports and preserve existing local projects/resources. Do not assume current migration ledger is correct: historical Phase 5 validation applied migrations via manual `psql` and did not demonstrate Supabase ledger tracking. Implementation must explicitly verify migration-history state in an isolated environment. No hosted/production database validation is authorized by this plan.

## 19. R2, R3 and R10 coordination

### R2 — Operational Safety Foundations (parallel planning)

R1 depends on R2 planning for reproducible migrations, migration ledger governance, environment separation, secret handling, controlled local validation, security review and incident/monitoring boundaries. R1 produces evidence R2/R10 need: migration chain and ACL assertions; security-negative test matrix; database integrity results; known limitations; accounting data reconciliation; and exact unsupported workflow/policy decisions. R2 operational implementation remains separate from R1.

Historical limitations remain visible: Phase 5 safe scope was **conditionally complete within its agreed boundary only**; its Planned Budget migration was reconstructed from API/schema/test contracts and original provenance was not recovered; hosted database validation was not demonstrated; manual `psql` validation did not demonstrate Supabase migration ledger entries; historical default Turbopack production build encountered a worker-port permission failure and earlier Webpack fallback passed with warnings; the final isolated mission did not rerun build. Its reported application/SQL tests are historical results and not R1 or production readiness evidence.

### R3 — Financial Reporting and Reconciliation

R3 follows stable R1 posting, correction and period semantics. R1 verifies the existing posted-only account activity foundation and exact journal-to-GL consistency, but does not implement trial balance, financial statements, exports, close reports or institution-defined reporting layouts. R3 requires approved account classifications, accounting basis, period definitions, correction treatment and report acceptance criteria.

### R10 — Integrated Acceptance and Production Release Gate

R10 depends on R1 requirement-level evidence in every production-release scope, regardless of whether any optional downstream workstreams are included. R10 must also consume R4 evidence whenever R4 is included in the approved production scope. It additionally requires independent security audit, migration reproducibility, accepted unresolved-risk register, applicable R2 operations controls and authorized UAT. Production release remains blocked until applicable R2 controls and R10 acceptance evidence pass and the separate authorized deployment decision is recorded. Passing R1 tests does not establish production readiness.

R1 may become a technical prerequisite for R4–R9 because these workstreams depend on trustworthy accounts, posting, periods, permissions, audit and reporting. Their conditional status remains unchanged; no R1 plan pre-approves their modules.

## 20. Risks, assumptions, exclusions and unresolved matters

| Risk | Evidence / impact | Control in the plan |
|---|---|---|
| Broad authorization-table ACLs | Baseline grants excessive client privileges, including TRUNCATE; could undermine permission authority if effective. | Treat as high-priority WP2; effective privilege SQL tests; no hosted conclusion. |
| API/database authorization divergence | Submit permission mismatch and direct-table grants. | WP2 aligns action matrix and DB constraints; direct path tests. |
| Posted ledger corruption | UI/API-only validation or races can undermine persisted totals. | DB transactional validation, lock review, concurrency and GL reconciliation. |
| Policy invented in code | Journal stages, correction, period, account lifecycle and role delegation unresolved. | Decision gates; preserve safe denial where needed; no fabricated values. |
| Audit over-collection or incomplete actor history | Full row snapshots; actor FK nulls on user deletion; retention unknown. | Event allowlist, data classification, actor-retention decision, audit tests. |
| Local evidence overstated | Static SQL and historical reports are not hosted verification. | Clearly label evidence, isolated repeatable tests later, no production claims. |
| Scope creep into reporting or procurement | R1 interfaces touch accounts and Phase 5 modules. | Explicit exclusions; preserve Phase 5 functionality and R3+ boundaries. |
| Migration chain drift | Phase 5 migration reconstruction and manual-psql history limitation. | Additive migrations, fresh/upgrade chain tests and ledger verification in R2/WP9. |

### Assumptions

* R0 R1 label and owner-approved working roadmap remain current.
* Existing session-bound Supabase access pattern is the technical baseline unless implementation evidence requires a reviewed change.
* Exact two-decimal arithmetic is current schema behavior, not a fully approved institutional accounting precision policy.
* No role name, authority, threshold, fiscal date, retention duration, recovery objective or hosting property is assumed.

### Explicit exclusions

R3 complete reporting/trial balance; R2 operations implementation; R4 organization/staff master data; R5 operational budget/availability/reservations/commitments; R6 procurement; R7 payables/payment/banking; R8 receivables; R9 assets; R10 production deployment/release. Also excluded: changing supplier, PO, exchange-rate, Planned Budget or procurement register behavior absent demonstrated R1 dependency; hosted Supabase/production inspection; institutional UAT or signoff claim.

### Items unresolved for this plan

The system’s effective current database ACLs, migration ledger, hosted RLS, current environment, actual role assignments and any institutional policies cannot be established from repository source. R1 reversal behavior and account/period lifecycle cannot reach full acceptance until approved decisions are provided. The precise route behavior for unauthenticated API fetches and effective cross-role SQL outcomes requires tests in the approved isolated environment.

## 21. Exact recommended implementation sequence

1. **Owner/reviewer gate:** review this report, correct scope or evidence, and approve the complete R1 implementation plan. In parallel, approve/continue R2 planning as R0 directs; do not start implementation without its own plan approval.
2. **WP0:** capture approved policy inputs and build repeatable isolated test fixture/migration baseline.
3. **WP1:** close authentication boundary and API 401 behavior (AUTH-01).
4. **WP2:** secure authority data and all effective privilege/action boundaries (AUTH-02); settle technical permission-action mapping only from institutional approval.
5. **WP3:** harden and complete COA view/create/edit/delete/deactivation boundary (ACC-01/02/03), stopping policy-dependent lifecycle behavior at decision gate.
6. **WP4:** close journal draft/context/amount integrity and supported creation boundary (JE-01/02), stopping required-context/precision questions at decision gate.
7. **WP5:** close submission/posting state, fiscal period transactional and concurrency invariants (JE-02/03), implementing only approved transitions/calendar rules.
8. **WP6:** implement JE-04 correction/reversal only after explicit accounting, delegation and period decisions; if unavailable, retain safe denial and mark JE-04 blocked, not complete.
9. **WP7:** verify posted-only GL consistency and account activity authorization (GL-01); full R3 remains out of scope.
10. **WP8:** close R1 audit event inventory, attribution, immutability, access and approved before/after evidence (AUD-01); retention/operations stays with R2 decisions.
11. **WP9:** complete migration, security, regression, integration and independent scope-closure audit. Produce an evidence bundle for every R1 ID and AC. Do not declare complete while an approved/unblocked requirement is missing; disclose policy-blocked criteria individually.

Dependency map:

```mermaid
flowchart TD
  APPROVE[Owner/reviewer approve R1 plan] --> WP0[WP0 rules and isolated test baseline]
  WP0 --> WP1[WP1 authentication]
  WP1 --> WP2[WP2 permissions and least privilege]
  WP2 --> WP3[WP3 Chart of Accounts]
  WP2 --> WP4[WP4 journal draft integrity]
  WP3 --> WP4
  WP4 --> WP5[WP5 transitions, posting and periods]
  WP5 --> WP6[WP6 correction only after policy decision]
  WP5 --> WP7[WP7 posted ledger reconciliation]
  WP6 --> WP7
  WP2 --> WP8[WP8 audit closure]
  WP3 --> WP8
  WP5 --> WP8
  WP7 --> WP9[WP9 integrated regression and independent audit]
  WP8 --> WP9
  R2[R2 operational safety planning in parallel] -. migration/security evidence coordination .-> WP0
  WP9 --> R3[R3 reporting prerequisite evidence]
  WP9 --> R10[R10 final acceptance input]
  R4 -. if included in approved release scope .-> R10
```

Stages do not reduce scope. Policy-dependent work must remain listed as blocked, with its decision owner unknown until evidence establishes one.

## 22. Proposed R1 completion and independent audit criteria

R1 may be declared complete only when all of the following are true:

1. Every approved R1 requirement AUTH-01/02, ACC-01/02/03, JE-01/02/03/04, GL-01 and AUD-01 has a requirement-level outcome and attached evidence.
2. Every Appendix C criterion is either satisfied with evidence or explicitly blocked/deferred by a named institutional decision requirement; no blocked criterion is represented as complete.
3. Route, action, object, database policy/grant/function and UI permission matrices reconcile; effective privilege tests prove least privilege for supported roles.
4. Accounting database invariants survive direct API/database access, rollback, duplicate requests and tested concurrency in an isolated repeatable environment.
5. All posted data remains immutable; correction workflow is implemented and independently reconciled only if institutionally approved. Otherwise JE-04 is transparently blocked and the project owner decides whether R1 can close with that policy block; no scope closure may call the requirement delivered.
6. COA historical integrity follows an approved lifecycle rule; if no rule exists, destructive operations remain restricted and ACC-03 is not fully accepted.
7. GL output reconciles exactly to persisted posted journal lines; full reporting remains R3.
8. R1 audit events show approved actor/time/action/before-after fields, appropriate access and immutability; retention is not claimed without approved policy.
9. Fresh migration and documented upgrade tests pass with migration ledger state verified in an isolated environment; no hosted state is inferred.
10. Existing Phase 5 safe-scope regressions remain intact; no unrelated modules were altered without an approved dependency.
11. Independent reviewer verifies source diff, migrations, security model, test evidence, residual decisions and scope closure. The report records limitations, not just pass counts.
12. Owner approves scope closure separately. Institutional policy approvals and R10 production release approval remain distinct.

## 23. Explicit planning status and limitations

This report is a comprehensive **planning document**, not University policy approval, institutional sign-off, implementation authorization, or production authorization. It establishes a proposed complete R1 work sequence grounded in current repository evidence and identifies where policy decisions block implementation or acceptance. No implementation work package has been started. No tests, migrations, database commands, hosted access, deployments, commits, pushes or Git history changes occurred during this mission.

The original Appendix B/C requirements are historical proposals carried forward by the owner-approved R0 working baseline. They are retained for traceability; R1 technical closure does not itself approve their underlying institutional rules.

## 24. Recommended next mission

Project owner and reviewer should review this master plan and its static privilege findings, confirm the R1 boundary, and supply/route the relevant institutional decisions—especially permission delegation/separation, journal context and correction treatment, COA lifecycle, and fiscal-period policy. R2 operational-safety planning should proceed alongside R1 as established in R0. Only after the complete R1 plan is reviewed and explicitly approved should the separate second R1 prompt direct end-to-end implementation in the sequence above. Do not prepare that implementation prompt before approval.

## 25. Final conclusion

The current repository contains meaningful accounting foundations, but R1 remains necessary to close authorization and invariant parity and to prove the accounting path end to end. The most urgent technical planning issue is effective authorization privilege hardening, especially the broad baseline grants on authority tables, followed by database/API parity for journal and period operations. The most important acceptance blockers are institutional decisions about account lifecycle, journal authority/correction, period policy and audit requirements. The R1 plan includes all owner-approved workstream requirements and clearly separates technical controls from policy choices.

No capability is represented as fully R1-complete based solely on a page, route, migration or mock test. Repository implementation evidence, historical Phase 5 report claims and unverified hosted behavior are kept distinct. Phase 5 remains conditionally closed only within its narrow agreed safe scope; its reconstructed Planned Budget migration provenance and historical validation limitations remain visible. R1 must be reviewed and approved before any implementation begins.

## 26. Final handoff and repository status

Post-creation inspection confirms:

* **Branch:** `dev/phase-6-inspection`
* **HEAD:** `360642c20714332a710cebe7dad3f9d96754e7ef`
* **`git status --short`:**

  ```text
  ?? docs/agent-reports/local-login-failure-investigation.md
  ?? docs/agent-reports/local-test-user-setup-guide.md
  ?? docs/agent-reports/phase-5-final-staged-diff-review.md
  ?? docs/agent-reports/phase-5-selective-staging-verification.md
  ?? docs/agent-reports/phase-6-comprehensive-master-plan-and-scope-reconciliation.md
  ?? docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md
  ?? docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md
  ?? docs/agent-reports/su-ifms-r1-accounting-controls-and-authorization-closure-master-plan.md
  ?? docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md
  ?? supabase/.temp/
  ```

The R1 master plan report was the only file created by the planning mission. No other file was modified by that mission; the other untracked entries above predated it and were preserved. This correction likewise changes only this report. No application code, migrations, tests, database state, branches, Git history or remote state were changed.
