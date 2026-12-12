# SU-IFMS Phase 5 — Safe-Scope Implementation Report

**Date:** 2026-12-10<br>
**Branch:** `dev/phase-5-procurement-expenses`<br>
**HEAD:** `90fdc96ea0720341a9242e4c0acf0561f337afdc` (unchanged)<br>
**Scope authority:** `docs/agent-reports/phase-5-final-scope-reconciliation-and-implementation-plan.md`

## 1. Executive summary and completion boundary

This mission implemented the repository-supported additions agreed in the scope reconciliation:

1. Preserved and ran the existing PO draft-status, B1 organizational identity, and audit-log SQL regressions in isolated disposable local Supabase projects.
2. Added one append-only audit event for each successful supplier and purchase-order insert, with actor attribution from `auth.uid()` when available and deliberately limited metadata.
3. Added a session-bound, `budget.view`-protected read-only Planned Budget register using existing budget lines and a narrow account-label function.
4. Improved factual search/filter controls and deterministic ordering in supplier, PO, and exchange-rate source registers.

These changes do **not** complete Phase 5. Organizational membership, unit-owned requisitions, approval authority, sourcing, PO lines and financial lifecycle, budget events, receiving, invoices/liabilities, payments, and operational FX/accounting integrations remain absent or gated by authoritative business semantics. No policy defaults or institutional records were invented. Institutional approval, hosted-environment behavior, and production readiness are not established.

## 2. Initial repository state, preservation, and final Git state

### Initial checkpoint

* Branch `dev/phase-5-procurement-expenses`, HEAD `90fdc96ea0720341a9242e4c0acf0561f337afdc`, tracking `origin/dev/phase-5-procurement-expenses`; no ahead/behind indication.
* No staged changes. The pre-existing tracked modification was `supabase/tests/audit_logs_privilege_hardening.sql`; this mission did not edit it.
* Important untracked Phase 5 migrations, SQL tests, reports, and `supabase/.temp/` were preserved. No historical migration was modified.
* The following preserved-file checksums were captured before work and matched at the final checkpoint:

| File | SHA-256 |
|---|---|
| `supabase/migrations/20261210100000_phase_5a_purchase_order_draft_status_hardening.sql` | `bc10d4982a66fed5ab80a2daea9cce4a60cb612a031adea929573a21c826c02b` |
| `supabase/tests/purchase_order_draft_status_hardening.sql` | `ae1d5f2c7d31c925ca28c31c535dadbf9808bd0c959797f6d03c52baaed93510` |
| `supabase/tests/organizational_identity_foundation.sql` | `48923e0cecc8cfaa6ff9b765b6cdcf7485da97726072d1226592b4d2be82ac47` |
| `docs/agent-reports/phase-5-final-scope-reconciliation-and-implementation-plan.md` | `a50c2b0b51b1a9891dc6b973193be03479b71e57585e585e60f42ec44ff136b9` |
| `docs/agent-reports/phase-5-final-regression-closure-report.md` | `a6d9dfa3e64fe8b1ed9b7bbd463bf4aee2b7ff10458c29df91f4fde9ecb3bedb` |
| `docs/agent-reports/phase-5-final-regression-independent-review.md` | `289e1f8e98f10260ac4ece20c12806b8078fdbf5ee374c65f73d353e58a7c5a6` |
| `docs/agent-reports/phase-5-po-residual-evidence-correction.md` | `56e935987821c0251b4a469f4385781f01b0ee334c6afcb42b200f2af77b6fe3` |

### Final state

Branch and HEAD remain unchanged; nothing is staged. The final working tree contains the application changes and new files listed below, plus the pre-existing modified audit SQL test and pre-existing untracked Phase 5 deliverables. `git diff --check` passed. No commit, push, merge, branch switch, or deployment occurred.

## 3. Files created or modified

### Modified application files

* `app/api/exchange-rates/route.ts` and `route.test.ts`
* `app/api/procurement/purchase-orders/route.ts` and `route.test.ts`
* `app/api/procurement/suppliers/route.ts` and `route.test.ts`
* `app/page.tsx`
* `components/exchange-rates-panel.tsx` and `.test.tsx`
* `components/procurement-panel.tsx` and `.test.tsx`

### New application and test files

* `app/api/budget/planned/route.ts` and `route.test.ts`
* `components/planned-budget-panel.tsx` and `planned-budget-panel.test.tsx`
* `src/lib/procurement-register.ts` and `procurement-register.test.ts`

### New migrations and SQL tests

* `supabase/migrations/20261210150000_phase_5a_procurement_creation_audit.sql`
* `supabase/migrations/20261210160000_phase_5_budget_planned_read_support.sql`
* `supabase/tests/procurement_creation_audit.sql`
* `supabase/tests/planned_budget_read_security.sql`

No existing PO/B1 migrations or tests were changed. The already-modified `supabase/tests/audit_logs_privilege_hardening.sql` is not attributed to this mission.

## 4. Database and security changes

### 4.1 Supplier and PO creation audit

Migration `20261210150000_phase_5a_procurement_creation_audit.sql` adds a `SECURITY DEFINER` function owned by `postgres`, configured with an empty `search_path`, and revoked from direct execution by `PUBLIC`, `anon`, `authenticated`, and `service_role`. Two enabled `AFTER INSERT FOR EACH ROW` triggers use it for suppliers and purchase orders.

Each successful row insert writes one audit event. Actor attribution uses `auth.uid()` when present. A rejected insert produces no event; a transaction rollback also rolls back the inserted audit row. A new row created by a repeated request receives its own event; no idempotency behavior or API contract was changed.

Payloads are intentionally small:

* Supplier: supplier code only. Contact person, email, phone, address, tax ID, and supplier name are excluded.
* Purchase order: PO number, supplier ID, order date, currency, and stored initial status. Free-form description is excluded.

No client INSERT access to `audit_logs` was added. Audit immutability and existing accounting and exchange-rate audit paths remain covered by the existing audit regression.

`supabase/tests/procurement_creation_audit.sql` checks trigger bindings and security attributes, exactly one event per inserted supplier/PO, actor/action/module/table/record/timestamp, exact payload shape and PII exclusions, no event after rejected or rolled-back inserts, client inability to forge audit rows, and the expected initial draft status.

### 4.2 Planned Budget read support

Before implementation, the `budget_lines` grants, forced RLS and `budget.view` policy were inspected. Its authenticated read path is permission-scoped; anon and service-role effective SELECT are absent. COA has its existing RLS policy and `accounting.view` contract. Granting broad COA access to budget viewers would have violated that boundary.

Migration `20261210160000_phase_5_budget_planned_read_support.sql` therefore adds a no-argument, `SECURITY DEFINER` helper owned by `postgres`, with empty `search_path`. It checks `budget.view` and returns only account ID/code/name for COA rows already referenced by budget lines. Execution is granted only to `authenticated`. Existing COA grants and policies are unchanged; budget rows are read through the ordinary authenticated session client under RLS.

`supabase/tests/planned_budget_read_security.sql` exercises effective table/column privileges and role/RLS behavior for budget rows and COA, verifies that a budget-only user cannot query COA directly, confirms that the helper reveals only referenced labels, and denies a user without `budget.view`.

No budget allocation, ownership, availability formula, reservation, commitment, expenditure, liability, payment, or journal posting was introduced.

## 5. Planned Budget API and UI

`GET /api/budget/planned` uses the existing `requirePermission('budget', 'view')` pattern and a session-bound Supabase client. It validates optional financial-year and UUID account filters, selects only fields needed for the display, retains `planned_amount` as exact decimal text, orders deterministically, caps the result at 1,000 rows, and returns sanitized errors. It performs no writes and uses no service-role credentials.

The Planned Budget panel is integrated into the existing Budgets & Assets surface. It labels all values as planned amounts, supports year/account filtering, and includes loading, empty, error, and unauthorized states. It does not display or calculate “available,” “remaining,” “reserved,” “committed,” “spent,” “utilized,” or “payable” values and computes no total.

API and component tests cover authorization, unauthenticated/invalid requests, exact decimal rows and labels, filtering/order, sanitized failure, no mutation, and loading/empty/error/unauthorized UI states. The SQL test covers the RLS and label-disclosure boundary. Tests cannot establish hosted grants or policies.

## 6. Factual register improvements

* **Suppliers:** stable secondary ordering by supplier code; client-side search over loaded code/name and filtering by stored active flag. No eligibility, qualification, approval, onboarding, or deactivation interpretation is added.
* **Purchase orders:** stable secondary ordering by PO number; search over returned PO number, description, supplier label and currency; stored-status and inclusive date filters. Counts describe only the returned recent result set (up to 500). Draft is labeled “not approved”; other status values are presented as stored values. No status transitions, PO line/price/tax/rounding semantics, or monetary totals were added.
* **Exchange rates:** deterministic date/recorded-time ordering and filters for stored currency, provenance/search fields, and effective-date range. Creator is shown where available. The UI describes source records; it does not label rates current, approved, selected, or authoritative and does not convert transaction amounts.

Filtering is client-side over the existing permission-protected bounded result sets. No new indexes, broad API access, or service-role read path was added. Large-scale server-side search and pagination remain usability work if observed scale warrants them.

## 7. Local database validation

Existing local resources were inspected first. The pre-existing project `su-ifms-po-privcheck-20261210` was left untouched. Two newly named disposable local projects used distinct project IDs, ports, containers and volumes. The final complete evidence project was `su-ifms-phase5-audit-evidence-20261210`, using ports `55521–55529`. No hosted project was used.

The final project applied nine migration files in dependency/timestamp order. The first five were applied by `supabase start`; a synthetic audit sentinel was inserted before audit hardening; the remaining audit-hardening, PO-hardening, procurement-audit and planned-budget-read-support migrations were then applied with `psql`. No database reset was run. All SQL tests were run in transactions and ended with `ROLLBACK`:

| SQL regression | Result |
|---|---|
| `supabase/tests/audit_logs_privilege_hardening.sql` | Passed; audit sentinel remained intact |
| `supabase/tests/procurement_creation_audit.sql` | Passed |
| `supabase/tests/purchase_order_draft_status_hardening.sql` | Passed |
| `supabase/tests/organizational_identity_foundation.sql` | Passed |
| `supabase/tests/planned_budget_read_security.sql` | Passed |

Post-test residual verification was performed against the same final disposable project. Exact query:

```sql
SELECT count(*) FROM public.purchase_orders WHERE po_number LIKE 'LOCAL-PO-%';
```

Result: **0**. Procurement audit fixtures: **0**; B1 rows: **0**; budget test rows: **0**. The audit sentinel count was **1**, as expected, and its value was retained. This is local disposable-database evidence only, not a hosted result.

Both projects created for this mission were stopped without deleting their volumes or temporary project artifacts. Existing local project containers/resources were not reset or removed. Local projects are retained, not cleaned up.

## 8. Application validation and exact outcomes

Commands actually run after implementation:

| Command | Result |
|---|---|
| Baseline `npm test` | Passed before edits: 23 files, 302 tests |
| Focused Vitest suite | Passed after correcting one test expectation: 8 files, 37 tests |
| Final `npm run lint` | Passed; no diagnostics |
| `npx next typegen` | Passed |
| `npx tsc --noEmit` | Passed |
| Final `npm test` | Passed: 26 files, 313 tests |
| `git diff --check` | Passed |
| `npm run build` | Failed: Turbopack could not bind a worker port (`Operation not permitted`) in this environment |
| `npx next build --webpack` | Passed compilation, TypeScript, page generation and traces; emitted nonfatal existing prerender warnings for `cookies()` on `/api/accounting/general-ledger`, `/api/accounting/journal-entry-options`, and `/api/me` |

The default build failure is reported rather than concealed by the successful Webpack fallback. No browser E2E suite is configured in the repository scripts; browser end-to-end validation was not run. The local login investigation remains inconclusive and was not part of this implementation’s validation. Hosted database testing was not performed.

## 9. Complete Phase 5 requirements traceability

The original master plan uses roadmap sections rather than stable requirement IDs. The following trace IDs map to its §§2–17 and the reconciled stage plan. “Gated” means the missing semantics are necessary for safe operation; it is not a claim that the underlying roadmap requirement has been removed.

| Trace ID and capability | Current state and evidence | Missing work / dependency | Advancement or acceptance condition |
|---|---|---|---|
| MP §3, §12 5A — Supplier catalog and register | **Partially implemented, improved:** existing supplier schema/API/UI plus search, active filter, deterministic order, tests, and insert audit. | Supplier governance, edits/deactivation, onboarding, qualification and data stewardship are undefined. | Existing create/list remains permission/RLS protected; any later lifecycle requires defined stewardship and approved field/action semantics; tests cover PII and authorization. |
| MP §3, §11, §12 5A — PO draft-only security | **Implemented and locally validated:** additive hardening migration, API rejection of supplied status, role/column SQL tests. | Hosted grants/behavior not verified. | Authenticated authorized insert defaults to draft; non-draft and spoofed creator fail; no-create denied; intended columns only; SELECT unchanged; rollback and zero `LOCAL-PO-%` residual verified locally. |
| MP §3, §12 5A — PO register | **Partially implemented, improved:** header list/create, factual filters and bounded counts. | No PO lines, amounts, transitions or procurement completion semantics. | Factual display remains distinct from approval/award/completion; lifecycle requires explicit transition authority and financial field rules. |
| MP §3, §12 5A — Currency and exchange-rate source foundation | **Partially implemented, improved:** existing catalogs/source records and audit; factual filtering/display. | No approved/selected rate, transaction snapshot, conversion, precision/rounding or FX accounting policy. | Explicit rate provenance, selection authority, transaction-date rules, precision and accounting treatment defined and tested before conversion. |
| MP §3, §12 5B.1 — Organizational identity | **Implemented foundation, locally validated:** three generic immutable versioned tables, forced RLS and synthetic integrity tests; empty after test/migration. | No authoritative org dataset or administration interface. | Trusted source and governance, stable identity and correction/version procedures defined; client isolation remains verified. |
| MP §12 5B.2 — Organizational administration and real units | **Not implemented; gated.** B1 remains empty. | Authoritative hierarchy/type data, stewardship, effective-time and correction provenance. | Authoritative data source and governance contract; traceable imports/admin changes, immutable history and as-of integrity tests. |
| MP §12 5B.3 — Membership and identity mapping | **Not implemented; gated.** No membership tables or assignments. | Employee/auth-user source mapping; multiple, temporary and acting assignments; date boundaries, correction and unit-scoped visibility. | Authoritative identity source and explicit assignment semantics; membership is never itself permission or approval authority; RLS tests cover scope. |
| MP §10, §12 5C — Requisition headers/drafts | **Not implemented; gated.** No operational PR schema/API/UI. | Requesting-unit ownership, requester/on-behalf rights, edit/read scope and organizational source. | Ownership/authorization contract established; a draft remains non-reserving, non-posting, no FX and distinct from a PO. |
| MP §10, §12 5C — Requisition lines/validation | **Not implemented; gated.** | Item, quantity, units, precision, required dates/descriptions and line lifecycle contract. | Defined field/quantity contract, constraints and validation; atomic line operations tested; drafts do not mutate budget/accounting. |
| MP §10, §12 5C — Submission/review/return/rejection/resubmission | **Not implemented; gated.** Journal workflow is accounting-specific and not repurposed. | Reviewer scope, transition matrix, reasons/comments, separation of duties, resubmission history. | Approved actor/state matrix; API and DB deny skipped/unauthorized transitions; submission does not mean approval; append-only decision history. |
| MP §8–9, §12 5D — Budget ownership, funder and allocation | **Not implemented:** existing `budget_lines` stores planned amount by financial year/account; read-only view now exposes it. | Funding-unit meaning, ownership, allocation authority, financial-year rules. | Defined attribution/allocation semantics and authorized data source; requesting unit remains distinct from funding unit. |
| MP §8, §12 5D — Availability, reservation and commitment | **Not implemented:** no calculation or event ledger added. | Availability formula, eligible events, reservation/commitment creation, release and reversal semantics. | Explicit financial policy and atomic event lifecycle; planned amount remains distinct from available, reserved and committed; concurrency tests. |
| MP §12 5E — Sourcing/evaluation/award/contracts | **Not implemented; gated.** | Procurement methods, quotation/eligibility rules, evaluators and award authority, contract semantics. | Authoritative sourcing/award procedure and authorized actors; auditable decision history and no assumed threshold. |
| MP §12 5E — PO lines, totals, currency and lifecycle | **Partially implemented:** PO header only; draft insertion protected and audited. | Line fields, pricing/tax/discount, total arithmetic/rounding, transition authority, currency snapshot rules. | Defined commercial and financial contract, consistency constraints and lifecycle authority; no liability/journal on draft creation. |
| MP §12 5F — Receiving and quantity reconciliation | **Not implemented; gated.** | Receipt vs acceptance, partial/rejected/returned quantities, authority and correction rules. | Explicit receiving semantics and authorized actors; receipt does not imply invoice approval/payment; quantities reconcile under concurrency tests. |
| MP §12 5F — Supplier invoices/matching | **Not implemented; gated.** | Invoice identity/duplicate definition, line matching, tolerances, tax and invoice approval. | Defined invoice and matching contract; draft invoices create no liability; duplicates and PO/receipt links tested. |
| MP §8, §12 5F — Liability/accounting integration | **Not implemented.** Existing journals remain authoritative accounting path. | Liability recognition event, accounts, period and correction/reversal rules. | Explicit accounting policy and validated posting interface; only established event posts; balanced entries, valid accounts, periods and audit verified. |
| MP §12 5G — Payment authorization/execution/settlement | **Not implemented; gated.** No payment system added. | Authority, maker/checker, banking execution/confirmation, duplicate settlement and reversal semantics. | Approved payment procedure and external execution/confirmation evidence; record creation cannot mean paid or settled. |
| MP §12 5G — FX snapshots/conversion and accounting | **Not implemented beyond source rates.** No automatic latest-rate selection or calculation. | Rate source/selection authority, date rules, precision, rounding, gain/loss and accounting treatment. | Approved rate provenance and rules plus traceable snapshots; old transactions never recalculate from current rates; balanced FX postings tested if authorized. |
| MP §3, §12 5H — Audit controls and coverage | **Partially implemented, strengthened:** hardened append-only audit, existing accounting/rate audit and new supplier/PO insert audit. | Broader lifecycle events depend on workflows; retention/review policy not established. | Every implemented mutation has exactly one appropriate actor-attributed event; rejected/rolled-back mutations leave none; payload minimal; clients cannot forge events. |
| MP §12 5H — Reporting | **Partially implemented:** factual supplier/PO/rate registers and Planned Budget view. | No sourcing, commitment, receiving, invoice, liability, payment or utilization data exists for reports. | Reports derive only from real rows and label draft/planned/source states correctly; totals reconciled to source facts and policy events. |
| MP §6–7, §17 — RBAC/RLS and financial integrity | **Existing foundations preserved and locally tested for touched paths.** | Hosted configuration and end-to-end operational roles remain unverified; no lifecycle workflows to validate. | Effective grants/RLS and authorization tests for each future operation; no client privilege bypass; accounting invariants validated in disposable DB. |

## 10. Remaining limitations and future gates

### Safe software work completed in this mission

The narrow creation-audit path, read-only Planned Budget surface, and factual register improvements use extant schema and permission contracts. Existing PO/B1/audit regressions were preserved and rerun. The local database showed the intended role boundaries and rollback behavior for these paths.

### Software work still missing

The gated capabilities in the traceability matrix are not operationally implemented. Further safe work can proceed when it has repository evidence and does not imply undocumented rules—for example, accessibility refinement, pagination after scale assessment, or additional tests of existing contracts. A neutral configurable setting is not sufficient where the setting itself confers consequential authority or determines financial meaning.

### Institutional decisions and evidence still required

The exact dependencies include authoritative organizational data and stewardship; staff/auth-user identity mapping and assignment semantics; requisition ownership and quantity contract; reviewer and approver transition authority; funding ownership/allocation; budget availability and reservation/commitment lifecycle; sourcing and award rules; PO line/tax/discount/rounding semantics; receiving/acceptance authority; invoice matching and liability recognition; payment authorization/execution evidence; and exchange-rate selection, precision and accounting treatment. No institutional personnel were contacted and none of these rules were fabricated.

### Hosted validation and production readiness

No hosted Supabase database was accessed or modified. Local validation cannot establish hosted migration state, grants, secrets/configuration, network behavior, institutional acceptance, operational readiness, or production security. The failed default Turbopack build also remains a documented environment validation limitation despite a successful Webpack build.

## 11. Final disposition

* **Safe software work implemented:** Yes, for the bounded audit, Planned Budget read, and factual register scope described here.
* **Software work still missing:** Yes; substantial Phase 5 lifecycle requirements remain gated or unimplemented as identified above.
* **Phase 5 complete:** No.
* **Institutional approval:** Not established.
* **Hosted Supabase verification:** Not performed.
* **Production readiness:** Not established.
* **Git/deployment actions:** No staging, commit, push, merge, branch switch, hosted database operation, or deployment was performed.

The evidence supports the conclusion: **safe-scope implementation completed; policy-dependent Phase 5 capabilities remain explicitly gated; hosted validation and production readiness are not established.**
