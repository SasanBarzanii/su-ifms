# SU-IFMS Phase 5 Final Status and Remaining Work

**Assessment date:** 2026-12-10
**Repository:** `/home/codespace/su-ifms`
**Status:** Phase 5 is **not complete**. The implemented foundations and tested regression scope do **not** establish institutional approval, hosted-environment validity, or production readiness.

## A. Executive status

Phase 5's roadmap aims to extend SU-IFMS from existing accounting foundations to supplier/procurement records, organizational identity and membership, requisitions, budget attribution and control, procurement lifecycle, receiving/invoice/payment records, currency integration, audit coverage, reports, and usable permission-aware interfaces. The complete plan is present as `docs/agent-reports/phase-5-complete-master-plan.md`; the shorter requested name `phase-5-master-plan.md` is absent.

The repository now contains a supplier register and draft purchase-order register, a currency and exchange-rate source registry, an empty generic organizational identity foundation, previous-phase accounting and planned-budget foundations, audit-log client privilege hardening, and an additive database correction that enforces draft-only PO creation. The PO, B1, and audit SQL regressions have recorded successful execution on a fresh disposable local Supabase project. Application tests and checks also have recorded results, including a passing webpack build fallback and a failing default Turbopack build due to the environment's worker-port restriction.

These foundations are not the complete Phase 5 workflow. Operational requisitions, membership, approval authority, budget availability/reservation/commitment, sourcing, PO lines and lifecycle transitions, receiving, invoice/liability, payments, and procurement accounting/FX integration remain absent or gated. The database used for final SQL regression validation has since been stopped and its container is no longer available. The corrected PO residual count was not re-queried.

The latest consolidated disposition for the **tested regression scope** is **ACCEPTED WITH LIMITATIONS**: source-level independent review found the audit/PO/B1 assertions substantially support their stated behavior, and the residual-evidence problem was corrected by withdrawing the unsubstantiated zero-count claim. The independent review document itself recorded `CHANGES REQUIRED` for that evidence mismatch before the follow-up correction; no new independent review was issued after it. Current limitation: the historical PO residual count remains unknown. This neither invalidates the observed SQL `ROLLBACK` nor indicates a PO security defect.

**Phase 5 is not complete, and the system is not production-ready.** No official Soran University rules, authority, or organizational data have been approved or represented here. Hosted Supabase validation and hosted application login testing have not been performed.

## B. Implemented capabilities

The descriptions below distinguish implemented database foundations and current UI/API behavior from end-to-end business workflows.

### Supplier and purchase-order register

- `20261207120000_phase_5a_suppliers_procurement.sql` defines `suppliers` and `purchase_orders`, supplier and creator references, unique identifiers, PO status checks/default, updated-at triggers, forced RLS, and permission-checked SELECT/INSERT policies. The migration explicitly scopes out PO totals, update/delete policies, supplier invoices, and audit triggers.
- `20261208120000_phase_5_currency_exchange_foundation.sql` adds PO `currency_code` (IQD default) with a currency foreign key.
- `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql` is an additive, currently untracked migration. It removes table-level and all-column client INSERT paths for `PUBLIC`, `anon`, and `authenticated`, restores authenticated INSERT only on `po_number`, `supplier_id`, `order_date`, `description`, and `currency_code`, and enforces `status = 'draft'` in the original permissive policy plus a restrictive policy. It preserves `procurement.create` and creator identity requirements and does not change service-role privileges or existing PO rows.
- `app/api/procurement/suppliers/route.ts` and `app/api/procurement/purchase-orders/route.ts` provide permission-checked list/create endpoints. They use the session-bound Supabase server client and allowlist validation. PO creation rejects client-supplied status and omits status so the database default applies.
- `components/procurement-panel.tsx`, mounted in `app/page.tsx`, provides supplier and PO tables and create forms, loading/empty/error displays, and draft labeling. This is a basic register, not a supplier-governance or procurement workflow.
- No PO lines, line pricing, totals, sourcing, award, contracts, transition actions, or procurement audit triggers exist in the Phase 5A migration chain.

### Currency and exchange-rate source registry

- The currency migration defines `currencies` (with IQD/USD seeds) and append-only `exchange_rates`, including currency, rate value, type/source, effective date, creator, and timestamp. It adds `exchange_rates.view/manage` permission definitions without assigning those permissions to roles.
- `audit_exchange_rate_insert()` writes an audit record containing the authenticated actor, insert operation metadata, and complete `NEW` row. An append-only trigger blocks rate updates/deletes.
- `app/api/exchange-rates/route.ts`, `src/lib/exchange-rate-validation.ts`, and `components/exchange-rates-panel.tsx` record and display rate source data under existing server-side permissions. The UI labels these as source records and explicitly says it does not select a rate for transactions.
- There is no operational rate selector, transaction snapshot, approval state, rounding policy, stale-rate rule, FX gain/loss accounting, or automatic historical recalculation.

### Organizational identity B1

- `20261208130000_phase_5b1_organizational_identity_foundation.sql` defines `organizational_unit_types`, `organizational_units`, and `organizational_unit_versions`. Types are generic/data-defined; units have stable identities; versions hold immutable structural snapshots and generic parent-version links. Cycle prevention is implemented.
- The tables are empty by migration design, have forced RLS and no policies or client grants, and do not introduce organization permissions or real Soran unit data. `recorded_at` is provenance, not an effective date or current/as-of selector.
- No organizational admin API/UI, membership, employee mapping, effective-date semantics, or authorization relationship is implemented.

### Audit, accounting, and budget foundations

- The Phase 1–3 baseline includes `audit_logs`, `chart_of_accounts`, `accounting_periods`, `journal_entries`, and `journal_entry_lines`, plus journal creation/balance and lifecycle enforcement, accounting audit triggers, and the posted-journal general-ledger path. The ledger helper explicitly reports posted journal lines and does not provide opening balances.
- `20261209120000_audit_logs_client_privilege_hardening.sql` revokes audit table privileges from `anon` and `authenticated` and grants authenticated SELECT, leaving service-role grants and security-definer trigger paths intact. The audit.view RLS policy filters authenticated reads.
- `20261206113200_create_budget_lines.sql` defines planned amount by financial year and chart-of-accounts account. It does not define organizational ownership, available balance, reservations, commitments, actual expenditure, liabilities, or payment.
- Existing journal/audit infrastructure is not procurement accounting integration. No PO, requisition, invoice, liability, or payment currently creates a journal entry.

## C. Security and regression results

### PO draft-status hardening

The initial grant/policy mismatch has an additive correction. The PO SQL regression checks the current ten-column schema, captures and compares every pre-existing PO field including `currency_code`, checks effective authenticated/anon/service-role privileges, preserves service-role table checks and 40 service-role column checks (ten columns × four privileges), and verifies the five intended authenticated INSERT columns. It exercises an authorized insert with default draft, direct status and creator spoof attempts after temporary column grants, a no-create user, read behavior, RLS policy shape, and transaction rollback.

### Audit hardening

The regression test checks effective table privileges and per-live-column `SELECT`, `INSERT`, `UPDATE`, and `REFERENCES` privileges for `anon`, `authenticated`, and `service_role`. It validates the immutable trigger binding/timing/events and exact `P0001`/message for privileged UPDATE/DELETE, checks the exchange-rate trigger's SECURITY DEFINER contract and exercises a synthetic rate insert with actor, metadata, and complete `new_values` verification. It compares all eleven current `audit_logs` sentinel columns. Its fixtures and rate/audit writes are inside a transaction ending in `ROLLBACK`.

### B1 organizational identity

The B1 SQL test checks empty post-migration state, forced RLS, no policies/client privileges, PUBLIC ACLs, actual anon/authenticated access denial, foreign keys, unique/nonblank type definitions, multiple immutable versions, parent relationships/cycles, and expected SQLSTATEs/messages for trigger-based rejections. Synthetic records are rolled back. It adds no real unit data or membership assumption.

### PO residual evidence correction

The earlier post-test count queried `po_number LIKE 'TEST-%'`, but the PO test fixtures are named `LOCAL-PO-*`. The earlier query therefore did not verify residual PO records. The exact disposable project is no longer available for connection: its database container is absent, although a local Docker volume remains. Reconstructing the container was not permitted for this check and was not done. No fresh database verification occurred after the evidence correction.

The closure report now correctly states that the residual count is **not verified**. The SQL test's earlier recorded execution ending in `ROLLBACK` remains valid evidence that the test transaction rolled back. The residual-count gap is not evidence that the SQL test failed or that the PO security boundary is defective.

Some older sections in `phase-5-comprehensive-implementation-report.md` and `phase-5-completion-and-deferral-assessment.md` still summarize the PO residual count as zero or say all synthetic fixture counts were zero. Those statements predate, or were not fully reconciled with, the prefix mismatch. For the PO-specific residual result, use the corrected final closure report and the PO residual evidence correction: **not verified**. No new database check was performed after that correction.

### Review disposition

**ACCEPTED WITH LIMITATIONS for the tested regression scope.** This consolidated disposition accepts the inspected SQL test behavior with the unverified residual-count limitation. For chronology, `phase-5-final-regression-independent-review.md` recorded `CHANGES REQUIRED` specifically because of the incorrect cleanup-query evidence; `phase-5-po-residual-evidence-correction.md` then corrected the closure report to mark the count unverified because the database was unavailable. No post-correction independent report changed that historical verdict. There is no confirmed migration/security defect in these reviewed regression scripts.

## D. Validation evidence

The results below are recorded in `phase-5-final-regression-closure-report.md` and its supporting reports. This documentation mission did not rerun tests or connect to any database.

| Check | Recorded result | Evidence limit |
|---|---|---|
| Fresh local Supabase migration chain | Passed on a newly created isolated project; seven migrations were applied in timestamp order, with the sentinel seeded before audit hardening. The isolated project was then stopped. | Local-only result; no hosted schema or grants inspected. |
| PO SQL regression | Passed; completed with `ROLLBACK`. | Post-test `LOCAL-PO-*` residual count was not verified. |
| B1 SQL regression | Passed; completed with `ROLLBACK`; earlier follow-up query recorded B1 tables empty. | Does not validate institutional data/membership workflows. |
| Audit SQL regression | Passed; completed with `ROLLBACK`; exchange-rate insert audit path and sentinel check passed. | Local-only. Sentinel was synthetic and pre-seeded. |
| Focused procurement/accounting Vitest | 11 files, 150 tests passed. | Application mocks/tests do not establish hosted database behavior. |
| Full Vitest suite | 23 files, 302 tests passed. | Results are from the closure run, not this documentation task. |
| Lint | `npm run lint` passed with no diagnostics. | Recorded result. |
| Next route type generation | `npx next typegen` passed. | No Supabase schema type-generation result is claimed. |
| TypeScript | `npx tsc --noEmit` passed. | Recorded result. |
| Default production build | `npm run build` failed: Turbopack could not bind a worker port (`Operation not permitted`). | Environment/toolchain limitation remains a failed check. |
| Webpack production-build fallback | `npx next build --webpack` passed; emitted non-fatal `cookies()` prerender warnings for dynamic API routes. | Does not erase the default build failure or prove deployment readiness. |
| Git diff checks | `git diff --check` passed in the closure run. | Current status is described below; no checks were rerun for this document-only mission. |

Hosted Supabase migration, grant, data, and application integration tests have not been performed. No real-world procurement, organizational, accounting, or payment operation has been validated.

## E. Deferred and incomplete capabilities

Each item below remains incomplete. The repository contains plans or foundations in some areas, but a plan, permission label, status value, or table foundation is not a completed operational workflow.

1. **Purchase requisitions:** No requisition header/line schema, route, UI, validation, requester ownership, or lineage to PO exists. A unit-owned request requires a supported organizational owner, requester/on-behalf eligibility, access/edit rules, required fields, and submission semantics. An arbitrary unit selector or creator-private substitute would invent a different policy.
2. **Purchase-order lines, totals, and lifecycle:** Current PO is a header with supplier, date, status, description, currency, and identifiers. It has no lines/totals or status-transition API. Status values alone do not define who may submit, approve, complete, cancel, or correct a PO. These semantics and PR-to-PO relationships remain undecided.
3. **Approval and authority workflows:** No procurement approval engine or authorized approver map is present. Membership cannot imply approval. Approval authority, delegation, segregation, signing limits, reviewer scope, return/rejection reasons, and resubmission meaning must come from approved requirements.
4. **Supplier onboarding and governance:** The current supplier form/register captures basic identity/contact fields and an active flag. It does not implement qualification, due diligence, eligibility, conflict checks, banking governance, document lifecycle, approval, or ongoing monitoring. The applicable evidence and authority are not established.
5. **Sourcing, evaluation, award, and contracts:** No RFQ/quotation/tender/evaluation/award/contract workflow is implemented. Sourcing methods, required evidence, thresholds, legal rules, delegation, and award authority cannot be inferred or taken from unrelated jurisdictions.
6. **Receiving and acceptance:** No receipt records, quantity reconciliation, partial receipt, rejection/return, acceptance evidence, or responsible role exists. A PO is not evidence that goods/services were received or accepted.
7. **Invoices and matching:** No supplier invoice model, duplicate key, line matching, partial matching, tax treatment, or correction flow exists. Draft invoices and POs must not be represented as liabilities.
8. **Liability and procurement-to-accounting integration:** No recognition event or validated accounting mapping exists from procurement records to the existing journal architecture. A PO or draft invoice must not automatically create an accounting entry or liability.
9. **Payment authorization, execution, confirmation, and settlement:** No payment workflow or bank integration is present. Authority, execution evidence, confirmation, settlement, segregation, posting, and correction rules are missing. A payment record must not imply money was executed or settled.
10. **Budget ownership, allocation, availability, reservation, and commitment:** `budget_lines.planned_amount` is a plan input, not a balance. Funding-unit ownership and its relationship to requesting units are unresolved. Availability formula, reservation timing, commitment recognition, release/reversal, partial fulfilment, and year-end rules are absent. Planned budget, availability, reservation, accounting commitment, liability, and payment remain separate concepts.
11. **Operational exchange-rate selection and transaction snapshots:** The rate registry records source rows; it does not designate an approved rate or select one. Selection authority/date, provenance snapshot point, staleness, precision/rounding, transaction and functional currencies, FX differences, and accounting treatment are unresolved. No latest-rate auto-selection or historical recalculation is appropriate.
12. **Organizational administration and membership:** B1 is empty and intentionally client-inaccessible. There is no authoritative organization/member source, employee-to-authenticated-user mapping, membership table, effective-date/current-as-of behavior, simultaneous/temporary/acting assignment model, correction provenance, or unit-scoped access rule. Membership would not itself confer procurement or approval permission.
13. **Procurement audit taxonomy and truthful reporting:** Existing audit infrastructure records accounting and exchange-rate operations, but supplier/PO lifecycle events and corresponding reporting measures are not defined. There are no trustworthy reports for commitments, receipt, liabilities, payments, or FX use until underlying event models exist.
14. **Hosted/local login verification:** The local login investigation was read-only and inconclusive. No actual login was attempted during it. Testing the app against the main hosted Supabase project remains a separate future task with its own authorization; this mission provides no hosted validation.

No official threshold, approval route, budget policy, employment record, unit, tax rule, accounting treatment, or legal requirement is asserted in this report.

## F. Remaining work and dependencies

### 1. Safe work supported by existing repository evidence

- Preserve the additive PO grant/policy correction and keep its authenticated role-context regression current when PO schema changes.
- Preserve audit-log restrictions and the tested accounting/exchange-rate security-definer write paths.
- Keep B1 generic, empty, and inaccessible until organizational stewardship/access is established; continue testing its already-defined integrity constraints with synthetic values only.
- Maintain the current supplier/PO and source-rate screens with the existing server permission and RLS boundaries.
- In a future disposable test run, use fixture-matching identifiers in any post-rollback residual queries. Do not infer a residual count from a mismatched prefix.
- Continue source-level review, documentation, and regression tests for already-defined invariants without introducing University records or policy defaults.

### 2. Work requiring business-rule decisions or authoritative institutional data

- Organization source, staff identity mapping, membership stewardship, time semantics, corrections, and unit-scoped visibility.
- Unit ownership/requester eligibility and access for requisitions; reviewer scope; submission, return, rejection, and approval meanings.
- Approval/signing authorities, delegation, segregation, sourcing rules, thresholds, evaluation, and award requirements.
- Funding-unit allocation/cardinality; financial-year definitions; availability checks; reservation/commitment event timing, release, reversal, and year-end treatment.
- Receiving/acceptance evidence, supplier invoice duplicates/matching, tax and liability recognition, payment authority/execution/settlement, and accounting corrections.
- Exchange-rate authority/source, selection time, precision/rounding, transaction/functional currency basis, FX differences, and posting rules.

These are genuine policy/evidence dependencies, not invitations to add generic configurable defaults without an identified source or accountable authority.

### 3. Work requiring further technical testing or verification

- Residual PO count: not verified. The old project container is unavailable; no new project was created solely for this count. If verified during a future permitted regression run, query exact `LOCAL-PO-*` fixtures on that disposable database.
- The recorded local migration/SQL results should be repeated in the next planned isolated test environment when database changes are next reviewed. They are not hosted-environment evidence.
- The default Turbopack build failure remains environment-limited and should be checked in the intended build environment. The webpack fallback passed with warnings, which should be evaluated before release.
- Hosted schema/grants and app connectivity require a separately authorized deployment/environment review; they were not inspected here.

### 4. Work that remains deferred

Do not implement the policy-dependent capabilities listed in section E until their specific source, authority, or accounting semantics are established. Do not begin Phase 6 as part of this assessment. Do not make membership an authorization grant, select exchange rates automatically, or conflate planned budget with reservation, commitment, liability, or payment.

## G. Hosted Supabase and login testing

- Hosted Supabase has not been modified or migrated during the reviewed Phase 5 work.
- No hosted database was accessed during this documentation assessment or the cited local regression tasks.
- The local login investigation concluded that the generic app error masks multiple Auth errors, but did not attempt login or determine the actual failing request. It remains inconclusive and paused.
- Testing the application against the main hosted Supabase environment remains a separate future activity. It requires explicit authorization and a controlled test approach; this report does not authorize hosted access.
- No secrets, passwords, publishable keys, service-role keys, tokens, or `.env.local` values were inspected or included.

## H. Git and delivery status

At inspection, the branch was `dev/phase-5-procurement-expenses`, HEAD `90fdc96ea0720341a9242e4c0acf0561f337afdc`, tracking `origin/dev/phase-5-procurement-expenses` with zero ahead/behind. The existing tree had no staged changes. One tracked file was modified: `supabase/tests/audit_logs_privilege_hardening.sql` from prior regression work. The Phase 5 migration, PO/B1 tests, and reports are untracked existing work and remain preserved. `supabase/.temp/cli-latest` is local-only untracked material. The many other untracked agent reports are retained; their contents are not all current status authorities.

No changes from the reviewed work were committed or pushed; branch HEAD equals upstream. No files were staged, and no merge, deployment, or branch switch occurred. This report itself will be a new untracked file. No code, SQL, configuration, or database changes were made for this documentation task.

## I. Final recommendation

Treat the current supplier/PO, currency-source, B1, audit, accounting, and planned-budget structures as bounded foundations—not as a complete integrated procurement system. Preserve the tested PO, audit, and B1 security boundaries and the current account/budget models.

The next project step should be a requirements and evidence gate for one candidate workflow at a time: identify the authoritative source and accountable decision-maker for its ownership, events, access, and financial treatment before designing the implementation. Until those dependencies exist, continue only narrowly scoped technical validation of the current foundations. Do not claim institutional approval, hosted validation, or production readiness, and do not begin Phase 6 based on this report.
