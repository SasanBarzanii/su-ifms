# SU-IFMS Phase 5 — Current Repository Assessment

## Executive summary

Phase 5 has a working supplier/draft purchase-order register, currency/exchange-rate recording foundation, B1 organizational identity schema, existing accounting/budget foundations, and audit-log access hardening. The additive PO draft-status hardening and its SQL regression are present in the worktree, including a recent service-role column-privilege assertion. **Phase 5 is not complete:** membership, unit-owned requisitions, procurement/review lifecycles, budget events, receiving, invoices/liabilities, payment, and procurement/accounting integration are absent or gated by unresolved institutional rules.

The tree has no tracked changes and no staged changes, but contains important untracked Phase 5 artifacts that are not committed in Git and must be preserved. The current review is read-only; no database or hosted project was accessed.

## Git and worktree state

- Repository: `/home/codespace/su-ifms`
- Branch: `dev/phase-5-procurement-expenses`
- HEAD: `90fdc96ea0720341a9242e4c0acf0561f337afdc`; upstream reports 0 ahead / 0 behind.
- Tracked modifications: none.
- Staged files: none.
- Current untracked files: 16 paths, listed below, including this assessment report. Git status alone cannot distinguish older user artifacts from newly created files, so do not treat untracked status as proof that a file is disposable.
- No files were deleted, renamed, staged, committed, pushed, or modified for this assessment except creation of this report.

### Important untracked files to preserve

**Phase 5 implementation and regression files:**

- `supabase/migrations/20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`
- `supabase/tests/purchase_order_draft_status_hardening.sql`
- `supabase/tests/organizational_identity_foundation.sql`

**Master plan and implementation/status reports:**

- `docs/agent-reports/phase-5-complete-master-plan.md`
- `docs/agent-reports/phase-5-complete-implementation-report.md`
- `docs/agent-reports/phase-5-comprehensive-implementation-report.md`
- `docs/agent-reports/phase-5-completion-and-deferral-assessment.md`
- `docs/agent-reports/phase-5-next-stage-architecture-review.md`
- `docs/agent-reports/purchase-order-service-role-privilege-review.md`
- `docs/agent-reports/purchase-order-service-role-column-test-strengthening.md`
- `docs/agent-reports/purchase-order-service-role-final-independent-verification.md`
- `docs/agent-reports/audit-implementation-independent-review.md`
- `docs/agent-reports/local-test-user-setup-guide.md`
- `docs/agent-reports/local-login-failure-investigation.md`
- `docs/agent-reports/phase-5-current-repository-assessment.md` (this report)

The first three SQL files and the listed Phase 5 reports are current implementation evidence, not scratch files. The local login and test-user reports are operational troubleshooting context. Preserve them when switching branches or cleaning the worktree.

### Ignored and local-only artifacts

Git reports these ignored paths: `.env.local`, `.next/`, `next-env.d.ts`, `node_modules/`, and `tsconfig.tsbuildinfo`. `.env.local` is relevant to the local login issue but was not read; keep it private and do not stage it. The remaining paths are local dependencies/build/type-generation artifacts.

`supabase/.temp/` contains an untracked six-byte `cli-latest` file and an empty `start-secrets` directory. They are local Supabase CLI/runtime artifacts, not Phase 5 source. Leave them in place and uncommitted; do not inspect secret-named content if it appears later. The status output lists `supabase/.temp/cli-latest` as untracked.

## Current Phase 5 inventory

| Capability | Current state | Evidence and remaining boundary |
|---|---|---|
| Supplier register | **Implemented** | Existing supplier table, forced RLS, permission-gated GET/POST API, validator, Procurement UI and tests. No supplier lifecycle beyond the register is established. |
| PO register and draft creation | **Implemented; hardening present in untracked worktree files** | Existing PO table/API/UI. API rejects client status and uses session-bound Supabase access. Additive migration enforces draft-only initial insertion, and the SQL test covers direct database behavior. Preserve both untracked files. |
| PO privileges and status | **Implemented and regression-tested per prior reports** | Authenticated insert limited to five business columns; creator and `procurement.create` checks retained; restrictive draft-only policy. The PO regression now also checks service-role table privileges and all 40 combinations of 10 columns × 4 column privilege types. Earlier reports document local disposable database passes; this assessment did not rerun tests. |
| Currency and exchange-rate registry | **Implemented** | IQD/USD currency catalog, append-only rate-source entries, audit-on-insert, API/UI. No automatic latest-rate selection, transaction snapshot, approval, rounding, or FX posting policy. |
| B1 organizational identity | **Implemented** | Three generic, empty, forced-RLS tables for types, stable units and immutable versions; no client access or institutional data. Current untracked SQL test strengthens regression coverage. |
| B2 membership | **Deferred** | No authoritative identity source, user/employee crosswalk, effective-time semantics, multiple/acting assignment, correction authority, or unit-scoped access contract. No membership table or access inference exists. |
| Purchase requisitions and review | **Not implemented; deliberately deferred** | Plan exists, but unit ownership, requester/on-behalf rules, visibility/editing, line semantics, submission/review/approval authority and PR-to-PO lineage remain unresolved. No PR tables/API/UI. Do not substitute creator-private requests or arbitrary unit selection. |
| Budget | **Partially implemented** | `budget_lines` records planned amount by financial year and COA account. There is no organizational allocation/owner, availability calculation, reservation, commitment, release, utilization or year-end ledger. Do not repurpose `planned_amount`. |
| Accounting, periods, COA, journal and GL | **Existing foundation implemented** | Existing tables, permission checks, APIs and UI remain. No procurement-originated journal posting or operational liability/payment integration. Prior reports document tests; no validation was rerun here. |
| Audit logs | **Privilege hardening implemented; extra regression coverage remains implementable** | Client read access is permission-filtered; client write/truncate grants were hardened. Independent review found the SQL test does not assert immutable-trigger target/rejection or execute the exchange-rate audit trigger. It also omits column ACL checks and full-row sentinel comparison. These are safe test-only follow-ups against established contracts. |
| Procurement lifecycle, sourcing and award | **Not implemented / deferred** | No PO lines/totals, transition authority, sourcing methods, thresholds, evaluation/award or contract workflow. Do not infer policy from status labels or external thresholds. |
| Receiving, invoices and liabilities | **Not implemented / deferred** | No receipt/acceptance, invoice match, duplicate protection, liability recognition or related accounting event. A PO or draft invoice must not be treated as liability. |
| Payments | **Not implemented / deferred** | No authorization/execution/confirmation/settlement workflow or bank integration. Creating a payment record must not imply payment execution. |
| Procurement reporting | **Not implemented** | No lifecycle data or approved event definitions support truthful end-to-end reports. Avoid totals that collapse draft, approved, committed, invoiced, or paid states. |

## Existing Phase 5 artifacts

### Database migrations and tests

The repository contains these migration files relevant to the foundations:

- `20261206113100_phase_1_3_schema_baseline.sql` — RBAC, profiles, audit logs, COA, journal, accounting period and other baseline structures.
- `20261206113200_create_budget_lines.sql` — existing planned budget-line table.
- `20261207120000_phase_5a_suppliers_procurement.sql` — suppliers and purchase orders.
- `20261208120000_phase_5_currency_exchange_foundation.sql` — currencies, exchange rates, rate audit trigger and PO currency.
- `20261208130000_phase_5b1_organizational_identity_foundation.sql` — B1 types, stable units and versioned snapshots.
- `20261209120000_audit_logs_client_privilege_hardening.sql` — restricts client audit-log privileges.
- `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql` — additive PO draft-only grant/RLS correction; currently untracked.

Database regression scripts present: `supabase/tests/audit_logs_privilege_hardening.sql` (tracked), plus the untracked PO hardening and B1 organizational identity tests. Tests use rollback-oriented synthetic fixtures. No database test was executed for this assessment.

### APIs, UI and authorization

- Supplier API: `app/api/procurement/suppliers/route.ts`.
- PO API: `app/api/procurement/purchase-orders/route.ts`.
- Procurement UI: `components/procurement-panel.tsx`.
- Exchange-rate API/UI: `app/api/exchange-rates/route.ts`, `components/exchange-rates-panel.tsx`.
- Accounting APIs include accounting periods, journal entries, audit-history routes, posting/submission/close/lock actions, journal options and general ledger; tests exist for these workflows.
- Authorization uses the existing `requirePermission` and session-bound Supabase client patterns. No organizational identity API/UI or PR, budget-allocation, receiving, invoice, payment, or procurement-reporting API/UI was found in the inspected inventory.

### Plans and reports

Relevant agent reports present:

- `audit-implementation-independent-review.md` (untracked), `audit-logs-privilege-hardening-implementation.md` and `audit-logs-privilege-remediation-plan.md` (tracked).
- `phase-5-complete-master-plan.md`, `phase-5-complete-implementation-report.md`, `phase-5-comprehensive-implementation-report.md`, `phase-5-completion-and-deferral-assessment.md`, and `phase-5-next-stage-architecture-review.md` (untracked).
- `phase-5-currency-exchange-foundation-implementation.md`, `phase-5-currency-exchange-local-db-validation.md`, `phase-5-procurement-register-implementation.md`, `phase-5b1-organizational-identity-foundation-implementation.md`, and `phase-5a-existing-work-review.md` (tracked).
- `phase-5-krg-current-authority-research.md`, `phase-5-krg-procurement-regulation-assessment.md`, `phase-5-official-source-evidence-review.md`, `phase-5-public-institutional-evidence-review.md`, `phase-5-reduced-human-evidence-package-report.md`, and `phase-5a-organizational-units-plan.md` (tracked).
- `purchase-order-service-role-privilege-review.md`, `purchase-order-service-role-column-test-strengthening.md`, `purchase-order-service-role-final-independent-verification.md`, `local-test-user-setup-guide.md`, and `local-login-failure-investigation.md` (untracked).

Relevant implementation plans present: `phase-5-after-procurement-register.md`, `phase-5-currency-exchange-foundation.md`, `phase-5-next-scope.md`, `phase-5-organizational-units-foundation.md`, `phase-5-post-evidence-decision-reassessment.md`, `phase-5-purchase-requisitions-foundation.md`, `phase-5b1-organizational-identity-foundation.md`, and `phase-5b2-organizational-membership-foundation.md`.

The previous `phase-5-completion-and-deferral-assessment.md` correctly says Phase 5 is not complete and keeps policy-dependent areas deferred. It predates the latest PO service-role column test addition and audit independent review; reconcile future documentation with those more recent artifacts. Treat reports as evidence snapshots, and verify current SQL/source before relying on historical claims.

## Remaining implementable work

1. **Audit SQL regression strengthening (safe, source-backed):** assert that `audit_logs_immutable` invokes `prevent_audit_log_changes()` and prove privileged UPDATE/DELETE attempts fail with the expected trigger behavior; exercise `exchange_rates_audit_insert` by inserting a synthetic rate in an isolated rollback transaction and verifying the resulting audit row; assert effective audit column privileges; and strengthen the synthetic sentinel comparison to the complete row. The independent review report details the gaps. Preserve the existing hardening migration and service-role grants.
2. **Validation and report reconciliation:** when a safe disposable local database is available, run the current PO/B1/audit scripts and application suite together, record actual results, and align the older completion assessment with the newly strengthened PO test and audit findings. Do not use hosted Supabase or reset a shared database.
3. **Local UI login diagnosis:** the separate `local-login-failure-investigation.md` reports that the login UI collapses Supabase Auth errors to a generic credential message and that stale/mismatched public environment values are hypotheses. This is a local development usability blocker, not a missing Phase 5 business capability; follow the report's no-secret, user-controlled diagnostic before proposing code changes.

No additional operational Phase 5 feature can be safely added from repository evidence alone. Avoid adding apparently “configurable” workflow defaults where the source, authority and semantics are unknown.

## Deferred work and prerequisites

The previous assessment and current plans support these gates:

- **Organizational data/membership:** authoritative source and custodian, identity crosswalk, effective time, assignment multiplicity/acting cases, correction/provenance and access semantics.
- **Unit-owned PR and review:** owner versus requester/funder, eligibility/on-behalf, audience/edit rights, required line fields, submission/return/rejection/resubmission meaning, reviewer/approver authority, delegation and audit evidence.
- **Budget control:** allocation ownership/cardinality, financial-year rules, availability formula, reservation/commitment point, release/reversal, partial fulfillment and year-end treatment.
- **Procurement:** sourcing applicability/methods, threshold and delegation rules, evaluation/award evidence, PO lifecycle transitions, line/totals design and PR-to-PO lineage.
- **Receiving/invoice/liability/payment:** acceptance evidence, match/duplicate rules, tax/accounting basis, recognition and correction, payment authorization/execution/settlement and posting triggers.
- **FX/accounting:** rate authority and stage selection, provenance, transaction/functional currency, precision/rounding, FX difference treatment and journal mapping.

Do not invent these rules, units, employees, approval chains, thresholds, or financial events. Any further progress on these capabilities requires authoritative evidence or user-provided decisions that settle the relevant semantics. No university personnel were contacted as part of this assessment.

## Risks and recommended next mission

### Risks and dependencies

- **Untracked implementation risk:** core PO hardening and the two key database tests are not tracked by Git. They can be lost by careless cleanup, branch changes or a fresh checkout. Preserve them explicitly; do not assume the existence of a report makes the SQL tracked.
- **Local-only artifacts:** `supabase/.temp/cli-latest` and `start-secrets/` should remain local and uncommitted. Do not stage `.env.local` or reveal its values.
- **Evidence drift:** multiple reports reflect different checkpoints. Current code and migrations, then the newest test/independent review evidence, take precedence over stale summaries.
- **Security validation scope:** documented disposable local tests do not establish hosted grants, hosted schema, production role assignments, or production readiness.
- **Business-rule dependencies:** downstream PR, budget, procurement, liability and payment work can create costly ownership/RLS/accounting retrofits if implemented before semantics are settled.
- **Audit regression gap:** source-level compatibility was reviewed, but the exchange-rate trigger runtime path and immutable-trigger behavior are not directly asserted in the existing audit test.

### Recommended next comprehensive implementation mission

Run a bounded **Phase 5 regression closure and repository reconciliation** mission:

1. Preserve the current branch and all untracked implementation files; first capture exact checksums/status without staging.
2. Strengthen only `supabase/tests/audit_logs_privilege_hardening.sql` for immutable-trigger target/behavior, exchange-rate-trigger audit insertion, effective column grants and full sentinel preservation.
3. Validate the current PO, B1 and audit tests on a new disposable local Supabase project, plus focused application tests, lint/typecheck/build and final diff checks. Do not reset or reuse a non-disposable database.
4. Update the Phase 5 completion/deferral assessment and implementation report to include the current service-role column assertions and audit-test findings.
5. Stop before operational membership, PR, budget-control or procurement lifecycle coding unless their required policy/source decisions are provided.

This mission would close the independently implementable test and documentation gaps while keeping Phase 5's institutional gates explicit. It would not declare the whole Phase 5 complete or production-ready.

## Review limits

This was a read-only repository assessment plus creation of this report. Tests and SQL were not run. No hosted/local Supabase connection or database change was made. `.env.local` and any file content under the secret-named temp directory were not read.
