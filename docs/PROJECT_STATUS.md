> Owner update for Development Batch 1: Budget Management development and integration are authorized. Soran University is development/test only, contains no real operational data, and compatible development changes are authorized. Mandatory development backup and recovery rehearsal is waived. Production remains separate and requires explicit authorization. Payroll implementation is batch 2 and comprehensive UAT preparation is batch 3. This update supersedes conflicting earlier text below.

# SU-IFMS — current verified state and handoff

**Snapshot:** 22 December 2026. Source baseline: [main e8d95e8](https://github.com/SasanBarzanii/su-ifms/commit/e8d95e8dc8c5880e15fef644fe3079a00af64f47). This is a dated reconciliation of the owner-supplied progress, current repository inventory and earlier read-only development database inspection in the same session. It is not a complete independent workflow audit.


## December 29 final independent review remediation

See [the final PR #94 review remediation candidate](operations/december-29-final-review-remediation.md) for the seven reported defects, additional source-review corrections and verification boundary. The protected board preview remains the frozen release until a corrected successor passes all required checks.

## AI-S.I.B live institution-compatible candidate

See [AI-S.I.B operating guide](operations/ai-sib-pilot.md) for free-model integration, live effective policy and authorized record retrieval, per-user/shared quotas, deployment modes and review-only journal drafting. Production configuration is explicit, with no demo-only requirement in live mode. The designated development database remains synthetic; real production deployment and inference require separate operational verification. The verified board preview remains unchanged.

## December 29 review remediation candidate

See [HR context and requisition remediation](operations/december-29-review-remediation.md) for the 11 independent findings, safeguards and required browser regression evidence. No schema, institutional policy or production changes are included. Verify the exact candidate and protected preview before using it for the board.

## December 28 review remediation

See [December 28 review remediation](operations/december-28-review-remediation.md) for the seven confirmed findings and additional register-context safeguards. Verify the exact candidate and native checks before integration; no database or production changes are authorized. The board preview remains separate from the source release.

## December 26 targeted independent verification follow-up

The independent PR #81 verification found seven passed and three incomplete items, plus two new issues. See [targeted follow-up](operations/december-26-post-remediation-verification.md) for the five corrections and validation scope. Verify exact merged checks and development migration/preview before acceptance; no production change is authorized.

## December 26 Codex review remediation candidate

See [December 26 review remediation](operations/december-26-codex-review-remediation.md) for the ten new findings against merged PR #80, exact loaded financial contexts, date-specific policy requests, precision, searchable completeness and verified access/error states. Verify integrated checks, development migration compatibility and the protected preview separately. No institutional policy or production changes are authorized.

## December 25 independent review remediation candidate

The nine new confirmed review findings are addressed in the feature-branch candidate. See [review remediation and evidence boundaries](operations/december-25-review-remediation.md). The prior December synthetic demonstration remains distinct from institutional production. Native CI, migration and protected preview compatibility require separate verification of the candidate before a development cutover; do not infer official university acceptance or production authorization from this record.


## Post-acceptance integrity follow-up

See [the post-acceptance corrections](operations/post-acceptance-integrity.md) for the owner-authorized remedies to the independent end-to-end retest at main `5c3a673a`, including transaction consistency, factual receipt evidence, supported policy values, attendance and searchable registers. Verify final CI and development rollout separately; no production rollout is authorized.

## Whole-system acceptance remediation

See [the acceptance remediation checkpoint](operations/acceptance-remediation.md) for the fixes following whole-system testing at merged baseline `5c08cd4`. It records the independently approved manual/biometric modes and the separate board/device decision, financial controls, authorization and administrative improvements, and the remaining release gates. Verify the exact candidate and deployment separately; no production rollout is authorized.

## Staff-managed financial reporting

The five remaining named financial reports use independently reviewed, dated input packages under [Financial report setup](operations/staff-financial-report-setup.md). No University settings, opening balances, classifications, obligations or thresholds are supplied. Applicability and completeness of institutional inputs require University confirmation.

## Development acceptance follow-up

The [mobile, localization, and branding follow-up](operations/owner-acceptance-polish.md) records changes on `dev/uat-polish`, with the original development preview retained. Check the exact branch head and preview protection before retesting. Neither source changes nor synthetic browser evidence imply owner acceptance or production readiness.

See [report and money-workflow acceptance](operations/report-acceptance-closure.md). It reconciles the recovered 63-report catalogue with the current verified data sources, documents which institutional prerequisites prevent five named reports, and records the independently controlled historical supplier-invoice remediation.

## Final development verification

Batches 1 and 2 are on main via [PR #72](https://github.com/SasanBarzanii/su-ifms/pull/72). The final development review adds the posted-activity dashboard, scoped financial registers and authorized CSV/print export; fixes Chart of Accounts navigation and the localized workspace shell; and hardens auth profile provisioning and private API caching. Keep prior dated planning tables as historical context, not active instructions.

Use the [owner acceptance checklist](operations/owner-acceptance-checklist.md) for the next acceptance pass. Test cases and request history distinguish posted ledger movements, provisional comparisons, and official statements. Historical institutional inputs, owner acceptance, hardware, and the production release remain separate.

## Development Batch 2 checkpoint

The [Payroll development handoff](operations/payroll-implementation-handoff.md) covers the operator setup and the remaining financial workflows. Batch 1 and Batch 2 subsequently merged into main together in PR #72.

- Restores the HR prerequisites and Attendance policies, approvals and versioned Payroll handoff without changing the manual/device operating mode decision. Approved Attendance rounding is applied before export; an approved no-impact period provides coverage without creating a deduction.
- Adds scoped, effective-dated Payroll configuration and compensation, calculations, approvals, installment recovery, settlement, corrective runs and authorized reports/exports. Payroll links to Budget Management and originates traceable Accounting drafts without replacing independent posting.
- Adds independently approved settled Expense corrections and linked recoveries/reissues, plus Procurement invoice-line allocations against accepted receipt lines. An order with legacy approved invoices missing allocation evidence requires reconciliation rather than inferred quantities.
- An isolated PostgreSQL 17.5 run applied 89 migrations and passed all 51 SQL suites in both canonical and late-workforce order. GitHub CI separately checks the branch against a disposable Supabase PostgreSQL instance, including concurrent settlement. Synthetic mobile checks are not hosted transactions or physical biometric validation.

Development rollout and merge status must be checked against the current pull request and provider migration ledger, not inferred from these isolated results. No institutional values or real records are seeded. Production remains outside scope; comprehensive verification and the owner's acceptance testing stay in Prompt 3.

## Development Batch 1 checkpoint

**Verified application head:** [e879c7d](https://github.com/SasanBarzanii/su-ifms/commit/e879c7df2a3740d419c8bc6270e418e7e3634991) on `dev/batch-1-authorization`. [CI run 51171548030](https://github.com/SasanBarzanii/su-ifms/actions/runs/51171548030) passed application and staged disposable database jobs. Vitest passed 491 tests. Chromium exercised the financial workflows at 390 px in English, Sorani Kurdish and Arabic using synthetic API responses. PostgreSQL tests covered actual source journal posting, independent approvals, invalid requests, budget use and release, purchase quantity limits, settlement and asset disposal arithmetic.

| Area | Implemented and verified in scope |
|---|---|
| General Ledger | Effective account mappings, exact and auditable source drafts, independent journal posting, links and reconciliation. Includes Tuition cash and accrual events, University grant disbursements, Expenses and Fixed Assets. |
| Budget Management | Currency-specific allocations, revisions, transfers, carry-forward, close and approval levels. Procurement and Expenses record reserved, committed, released and spent amounts against approved allocations. Legacy planned figures remain available. |
| Procurement | Scoped requisitions, independent decisions, order linkage, exact order lines and tax totals, budget commitment, partial/full receiving and invoice checks against received value. |
| Expenses | Effective approval thresholds, tax and fee calculation, reimbursement bounds, evidence, invoice and budget checks, independent settlement confirmation, cash/accrual source journals. Failed settlements release the pending amount for a new payment attempt. |
| Fixed Assets | Independent capitalization, custody transfers, monthly depreciation and disposal. Source journals include historical-cost depreciation and a disposal gain or loss based on posted carrying values. |

All eight Batch 1 migrations and the previously missing Procurement, Expenses, Fixed Assets and Student Grants prerequisites were applied to the designated hosted development project. Hosted checks confirmed forced RLS on the inspected workflow tables, denial of anonymous execution on the inspected RPCs, and denial of direct budget and settlement writes and the former disposal bypass. Hosted catalog checks were read-only. Transactional scenarios used isolated synthetic data. Hosted migration versions below reflect the provider ledger timestamps.

| Migration | Hosted version |
|---|---|
| Source journal reconciliation | `20261222204650` |
| Budget workflow and commitments | `20261222205229` |
| Purchase order execution | `20261222210619` |
| Expense policy and accounting | `20261222210633` |
| Fixed asset posting and lifecycle | `20261222211102` |
| Student Grants source journals | `20261222211117` |
| Purchase requisitions workflow | `20261222211626` |
| Tuition accrual source events | `20261222211631` |

Institutional values and permission assignments require authorized configuration. Supplier invoice matching currently caps invoice totals against received order value. A separate source correction workflow for payments already confirmed as settled remains outstanding. Payroll and comprehensive verification/UAT retain their separately authorized batches.

## Development rollout update — 22 December 2026

Both Tuition settlement migrations applied successfully to the owner-designated disposable development database. Hosted ledger now 45 records; versions `20261222155815` and `20261222155831`. Settlement table exists with forced RLS and two enabled guards; anonymous SELECT and authenticated INSERT denied. Pre/post payment, installment and correction counts zero. Owner explicitly waived mandatory development backup; separate clean production database and production recovery gate remain required. Full synthetic workflow and application integration testing are next; historical ledger drift remains unresolved. See [rollout evidence](operations/tuition-development-reconciliation.md#development-rollout-update--22-december-2026). Earlier snapshots below are historical.

## Tuition settlement review • 22 December 2026

PR #69 was synchronized with main `98d7f52454c0c65f14f16cc55d1e03917855c960`. Implementation reviewed through `5f8ac25dbbe2ecc3dd755b99c0210c95366898f9`. The earlier resume point below records the pre-review state.

- Restored Sorani and corrected English settlement text, translated panel feedback, and added dictionary coverage checks. Headless Chromium exercised the correction panel with two synthetic receipts at 390 px in English, Sorani and Arabic. Direction was LTR/RTL/RTL and each execution submitted its own reference. This check used a mocked API.
- The settlement migration preserves the balance effect of pre-upgrade approvals, keeps receipt voids out of settlement, reads evidence requirements from the request's policy version, and rejects reused execution references. Added disposable SQL assertions for historical balances, receipt voids, failure and retry.
- Application and disposable database jobs passed on the [first repair commit](https://github.com/SasanBarzanii/su-ifms/actions/runs/51092939633). Use the [current PR checks](https://github.com/SasanBarzanii/su-ifms/pull/69/checks) for the final reviewed head. Local Vitest ran 468 tests; the local production build was blocked by Turbopack's port-binding restriction.
- Read-only development catalog inspection confirmed 43 ledger entries, the original correction event table and approval RPC. The settlement table and execution RPC are absent. Eleven existing Tuition function bodies matched the pre-PR main definitions after whitespace normalization, including approval, request, receipt, balance and policy helpers. Of the 43 hosted ledger entries, four matched source name and version, 32 shared a name at a different version, and seven had hosted-only names. The PR has 74 source migrations. Verify table constraints, triggers, privileges and a recoverable development snapshot before applying the two settlement migrations. A matching function body does not establish a matching ledger or backup.

## Development reconciliation • 22 December 2026

At merged source `2c56519`, 34 hosted SQL records matched current files and two matched historical Git blobs. Both effective-date entries match the same file. Seven records lack a byte-level match. Catalog checks confirmed the current Tuition adjustment requests and provenance controls, and ten routine bodies matched source. The settlement table is still absent. The connected provider tools could not verify a recovery snapshot. The mapping and two-file rollout plan are recorded in the [development reconciliation](operations/tuition-development-reconciliation.md).

## Earlier resume point

- [PR #69](https://github.com/SasanBarzanii/su-ifms/pull/69) — merged as `2c56519a82619fd27d00db6cd5c3f52b467f6685`. Application and disposable database CI passed on the reviewed head and merged main. See the review checkpoint above.
- [PR #53](https://github.com/SasanBarzanii/su-ifms/pull/53) — budget enforcement readiness documentation, open; reconcile with current source.
- [PR #21](https://github.com/SasanBarzanii/su-ifms/pull/21) — HR employee editing/job-title policy, draft. Reconcile with subsequently merged HR work before resuming or closing.
- Main CI `51094638596` passed after the PR #69 merge. PR #68 had previously merged the base Tuition correction interface and safeguards.
- Inventory at baseline: 112 API routes, 72 migration SQL files, 58 application/script test files. Counts demonstrate scope, not test execution or completion.

## Historical module position before Batches 1 and 2

| Module | Repository position / remaining verification |
|---|---|
| Dashboard | Core exists; validate metrics against underlying module data. |
| Chart of Accounts | Types, hierarchy, validation, CRUD foundation; previously reported main/development edit-controls inconsistency warrants inspection. |
| Journal Entries / Accounting | Draft/submit/post/reverse and audit foundations plus decimal safeguards; verify entire lifecycle, period controls and integration. |
| Accounting Periods | Open/close/lock/reopen controls and history; integrated testing remains. |
| General Ledger | Bounded posted-only ledger foundation; reconcile with journals and future source events. |
| Financial Reports | Foundation and Tuition report routes present. Earlier 63-report catalogue split 15 feasible, 14 partial, 28 blocked by modules, 6 by policy; historical planning counts, not updated verification. Empty data is not a completed report. |
| Tuition & Installments | Fee schedules/approvals, versioned plans, assessments, receipts and adjustments with policy provenance, base correction workflow merged; correction execution and settlement merged in PR #69. Automatic GL mapping/posting deliberately not enabled without approved rules. |
| Student Grants & Financial Assistance | Repository program/award/disbursement surfaces and policy foundations exist; full lifecycle and development schema compatibility unverified. |
| Procurement | Supplier/order register and policy validations; complete purchasing lifecycle/enforcement remains. |
| Expenses | Expense/payment routes and configurable policy foundation; complete claims/reimbursement/enforcement/reconciliation remains. |
| Human Resources | Repository has substantially more than employee register: organization, professional records, leave workflow/balances/accrual/carry-forward/expiry, separation and performance foundations. Not proven complete/deployed; reconcile HR draft PR. |
| Attendance & Scheduling | Repository has schedule, shared assignment/group, holidays, corrections, operating modes, biometric, calculation, financial policy/period and Payroll handoff implementation artifacts. Detailed agreed requirements still require conformance and end-to-end/development DB verification. |
| Payroll | Attendance export contract does not implement Payroll; separate operational module remains. |
| Fixed Assets | Register/disposal controls and policy readiness exist; complete lifecycle, depreciation and accounting integration unverified. |
| Budget Management | Existing foundations retained; active development and integration authorized. |
| Audit | Audit register and coverage foundations; system-wide immutable audit/permissions verification remains. |
| Settings & Users | Permission/role and institutional policy foundations; complete access governance and effective policy enforcement remain. |

See module [requirements](REQUIREMENTS.md) and the existing [historical agent reports](agent-reports/) for implementation evidence and detailed designs, particularly [Tuition plan versioning](agent-reports/tuition-installment-plan-versioning.md), [Tuition correction/GL readiness (historical)](agent-reports/tuition-refund-and-general-ledger-readiness.md), [Attendance delivery review](agent-reports/attendance-scheduling-delivery-review.md) and [Payroll handoff](agent-reports/attendance-payroll-handoff-contract.md). Reconcile old report assertions against current source rather than treating them as live status.

## Development database and security

The connected **Soran University** Supabase project is owner-designated development/test. Prior read-only connectivity and SQL inspection: active healthy, PostgreSQL 17, 35 public tables, all 35 RLS enabled; linked DB execution role had read and DML/schema privileges. Read connectivity and recorded write capability are distinct from a performed write. No need to modify records to prove permission.

- 72 repository migrations vs 43 hosted development migration ledger entries at earlier inspection. 37 repo filenames have no exact name match; 31 shared names have a differing recorded version; seven hosted entries use names not present in repo. These are name/version comparisons, not proof of exact missing schema: some hosted migrations have alignment/reconstructed names, including Tuition. Most HR, Attendance and Student Grants migration names are absent from the hosted ledger; table inventory also lacks those module tables. Inspect actual SQL, schema, policies, RPCs and history; reconcile equivalence and order before applying anything. Never blindly replay, mark applied or reset.
- Supabase warning-level findings in the prior inspection: one anonymous-executable SECURITY DEFINER function (`handle_new_user()`), compromised-password protection disabled, seven RLS initialization-plan warnings and 39 signed-in-executable SECURITY DEFINER functions. Review actual authorization/intent and remediation separately; these are advisor findings, not blanket proven exploits. RLS enabled alone does not establish correctness.
- Original operating Codespace remains untouched. Production is not authorized. No Supabase migration, deployment, financial transaction or configuration change was performed by the documentation handoff.

## Status maintenance

After every material task update snapshot date, exact main/branch SHA, PR state and current-head checks, implementation/evidence scope, dev ledger compatibility, outstanding defects/policy blockers and next action. Distinguish repo presence / merged / migrated / tested / integrated / production accepted. Do not calculate a completion percentage from screens, counts or CI. Production gate remains closed until [roadmap](ROADMAP.md) acceptance criteria and explicit owner release authorization.

## 28 December 2026 — presentation UAT correction candidate

See [live UAT corrections](agent-reports/2026-12-28-live-uat-corrections.md) for the seven findings, regression scope and remaining live acceptance gates. No policy or database migration changes.
