# SU-IFMS Phase 5 — Final Scope Reconciliation and Implementation Plan

**Assessment date:** 2026-12-10<br>
**Branch inspected:** `dev/phase-5-procurement-expenses`<br>
**Purpose:** Reconcile the complete Phase 5 master plan with the current repository and define the next implementation boundary. This is a planning document; it does not declare Phase 5 complete or authorize institutional-policy assumptions.

## 1. Executive status

Phase 5 has delivered useful technical foundations: a supplier and draft purchase-order register, currency and exchange-rate source records, generic immutable organizational identity tables, audit-log privilege hardening, and the existing accounting and planned-budget foundations. The PO initial-status defect identified by the master plan has an additive hardening migration and database regression test in the current working tree. B1 and audit SQL regression coverage is also present. Historical reports record successful isolated local database and application validations, subject to the limits stated below.

Phase 5 is **not complete**. The original roadmap also describes requisitions, organizational membership, sourcing, PO lifecycle and lines, budget ownership and events, receiving, invoices and liabilities, payments, and operational currency/accounting integration. Most have no operational implementation, and several require decisions that affect ownership, authorization, record meaning, or accounting correctness. The next implementation mission should not reduce the scope to those policy gates: it can safely complete additional factual, non-posting read/report capabilities and scoped audit coverage from existing data. It should not make a generic workflow engine or dormant schema a substitute for unresolved policy.

No official Soran University policy, threshold, organizational data, membership, approval authority, accounting treatment, or production readiness is established by repository evidence. A configuration mechanism is not neutral if it permits arbitrary actors to set consequential rules or silently supplies a default.

## 2. Source and repository checkpoint

### 2.1 Source names and authority

The requested path `docs/agent-reports/phase-5-master-plan.md` does not exist. The actual original roadmap is `docs/agent-reports/phase-5-complete-master-plan.md` (17 sections). This report uses it as the scope authority. Its roadmap stages are treated as trace IDs (for example, `§12 / 5C.1`); the original document did not assign stable requirement numbers.

Reviewed the current master plan, final status and completion/deferral reports, comprehensive implementation report, final regression closure and independent-review reports, PO residual evidence correction, next-stage architecture review, B1/B2/PR implementation plans, relevant Phase 5 migrations and SQL tests, supplier/PO/exchange-rate APIs and UI, authorization and permission code, budget and accounting/GL schema and code, plus relevant Vitest files. The current source and migrations take precedence over earlier report summaries where they differ.

### 2.2 Git state, preserved work, and scope

At inspection:

* Branch: `dev/phase-5-procurement-expenses`; HEAD: `90fdc96ea0720341a9242e4c0acf0561f337afdc`; upstream: `origin/dev/phase-5-procurement-expenses`.
* Branch tracking showed no ahead/behind indication. No staged changes were present.
* One tracked modification was present: `supabase/tests/audit_logs_privilege_hardening.sql`.
* Existing untracked Phase 5 work includes `supabase/migrations/20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`, `supabase/tests/purchase_order_draft_status_hardening.sql`, `supabase/tests/organizational_identity_foundation.sql`, numerous Phase 5 reports, and `supabase/.temp/` local CLI artifacts. They are preserved and were not modified by this planning task.
* This requested report is the only file created by this task. No application code, migration, test, configuration, or database was changed. No stage, commit, push, merge, deployment, or branch switch occurred.

`AGENTS.md` requires reading installed Next.js documentation before writing code. No application code was written, so that implementation-only step was not applicable. No Next.js documentation or database command was needed for this planning report.

### 2.3 Evidence quality and conflicts

The PO residual evidence correction is controlling: a prior query used `TEST-%`, which did not match the test fixtures `LOCAL-PO-*`. The residual PO count was not verified because the original disposable database was unavailable; no new database was created for that check. The SQL test's previously recorded execution and final transaction `ROLLBACK` remain valid. This mismatch is not evidence of a failed test or a security defect. Some older report text still says synthetic PO counts were zero; those statements are superseded for the PO residual-count claim.

The final regression independent review historically returned `CHANGES REQUIRED` for the mismatched residual query. The later evidence correction explicitly withdrew the residual-count claim. The consolidated disposition recorded in the final status report is **ACCEPTED WITH LIMITATIONS for the tested regression scope**; there has not been a new independent review after the evidence correction. This does not amount to acceptance of all Phase 5 functionality.

Recorded validation in the closure report: a fresh isolated local Supabase project applied seven migrations; audit, PO, and B1 SQL tests ended in `ROLLBACK`; focused Vitest reported 11 files/150 tests, full Vitest 23 files/302 tests, lint, Next typegen, TypeScript, and `git diff --check` passed. `npm run build` failed because Turbopack could not bind a worker port (`Operation not permitted`); `npx next build --webpack` passed with nonfatal dynamic-route `cookies()` prerender warnings. These are historical run results, not validations rerun for this planning task. No hosted schema, grants, or behavior were verified.

## 3. Current implementation baseline

| Domain | Verified implementation evidence | Current boundary |
|---|---|---|
| Supplier / PO | `20261207120000_phase_5a_suppliers_procurement.sql`; additive PO hardening migration `20261210100000...`; `app/api/procurement/{suppliers,purchase-orders}/route.ts`; `src/lib/procurement-validation.ts`; `components/procurement-panel.tsx`; associated route/component tests and PO SQL test. | Supplier and PO list/create register. PO initial create is draft-only at API/database boundaries. PO is a header, with no lines, totals, transition workflow, sourcing, receiving, or invoice relationship. Supplier workflow is basic; no qualification/governance lifecycle. |
| Currency / rates | `20261208120000_phase_5_currency_exchange_foundation.sql`; `app/api/exchange-rates/route.ts`; `components/exchange-rates-panel.tsx`; validation and tests. | Reuses `currencies` and append-only `exchange_rates`, with audit on rate insertion. Source records are not approved/selected transaction rates. No rate snapshot, rounding, or FX posting behavior. |
| Organizational identity | `20261208130000_phase_5b1_organizational_identity_foundation.sql`; B1 SQL test and implementation report. | Generic, empty `organizational_unit_types`, `organizational_units`, `organizational_unit_versions`; immutable snapshots and cycle protection. Forced RLS/no client grants. No membership or current/effective-time selector. |
| Authorization | `src/lib/authorization.ts`, `src/lib/module-permissions.ts`, route patterns. | Server-side `requirePermission` and session-bound Supabase access; UI visibility is not authorization. Existing exact capabilities must be reused. No organizational membership/approval semantics. |
| Audit | Baseline audit table/triggers/functions; `20261209120000_audit_logs_client_privilege_hardening.sql`; current `supabase/tests/audit_logs_privilege_hardening.sql`. | Restricted client writes and immutable audit history with accounting/exchange-rate paths. Supplier/PO lifecycle event coverage and retention/review requirements are not established. |
| Accounting / GL | `20261206113100_phase_1_3_schema_baseline.sql`; accounting APIs and tests; `src/lib/general-ledger.ts`. | Existing chart, periods, journal validation/workflow and posted-journal GL are present. No procurement-originated commitment, liability, payment, or FX posting integration. |
| Budget | `20261206113200_create_budget_lines.sql`; existing budget permission foundation. | `budget_lines` records planned amount per financial year/account. No owner/funder attribution, availability, reservation, commitment, actual expenditure, liability, or payment. UI currently has an unavailable/placeholder budget value. |
| PR / downstream procurement | Plans only: `phase-5-purchase-requisitions-foundation.md`, `phase-5b2-organizational-membership-foundation.md`; master roadmap. | No requisition, lines, memberships, sourcing, award/contracts, receiving, invoice, liability, payment, or end-to-end procurement reports implemented. |

## 4. Complete requirements traceability matrix

Status definitions: **Implemented** means repository implementation exists; **Partially implemented** means only a bounded foundation exists; **Not implemented** means no operational implementation; **Implemented—validation limited** means source and prior test evidence exist but a relevant verification limitation remains. “Safe now” refers to the next implementation mission under the constraints in this report, not blanket authorization to invent defaults.

| Trace ID / original requirement | Current implementation evidence (DB/API/UI/tests) | Status and missing work | Dependencies / policy gate | Safe now? / recommendation | Acceptance criteria |
|---|---|---|---|---|---|
| §2/§3, 5A supplier register | Supplier schema in `20261207120000...`; supplier GET/POST route, validator, procurement panel, route and component tests. | **Partially implemented:** register only; no edit/deactivation governance, onboarding/qualification, document or banking controls. | Lifecycle ownership, eligibility, data stewardship, and evidence rules for added fields/actions. | Yes for factual search/filter and report quality on existing fields; do not infer eligibility or implement governance. | Existing create/list remains permission/RLS protected; filters are server-validated; no fabricated status, qualification, or sensitive banking data; tests cover authorization and PII handling. |
| §11, §12 5A.1 / §17 functional: PO initial draft status | Additive `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`; PO SQL regression; route rejects status. | **Implemented—validation limited:** migration/test present and prior local execution recorded. Exact residual fixture count remains unverified after mismatched `TEST-%` query. | None for source behavior; repeat disposable DB run for current evidence. | Yes: retain and rerun unchanged. No further behavior inferred. | Authorized insert defaults to draft; direct non-draft and creator spoof fail; no-create denied; SELECT unchanged; only intended columns grant INSERT; all preexisting rows/columns unchanged; rollback verified. |
| §3, §12 5A.1 / §17 DB: preserve supplier/PO access | Forced RLS and `procurement.view/create` policies, session-bound APIs, route tests; PO SQL role-context test. | **Implemented—validation limited:** no hosted effective-grant verification. | Hosted environment verification is separate and explicitly unauthorized in a local mission. | Yes: preserve; test only disposable local DB. | `anon`, authenticated, service role outcomes match migration contract; table/column privilege checks and no unintended access pass locally. |
| §12 5B.1 / §17 DB & tests: B1 identity foundation | `20261208130000_phase_5b1...`; three identity tables; `organizational_identity_foundation.sql`. | **Implemented—validation limited:** empty generic catalog by design; test/run evidence local only. No administrator/data source. | Authoritative organizational source and governance before real data/admin access. | Yes: preserve and maintain synthetic regression. Do not seed real data or expose to clients. | Empty post-migration; forced RLS/no client privilege/policies; generic types; FK and immutable snapshot/cycle assertions pass; transaction rolls back. |
| §9, §12 5B.2 organizational data readiness | B1 stable IDs/snapshots only; no data/admin API. | **Not implemented** beyond structural foundation. | Authoritative unit/type source, stewardship, effective-time meaning, correction and provenance. | Foundation stays empty/inaccessible. Implement data loader/admin only after source/governance. | Real data is traceable to authoritative source; append-only version history; correction and as-of semantics explicitly tested; no inferred hierarchy authorization. |
| §9, §12 5B.3 membership / §17 auth | B2 plan only; auth identities and RBAC separate. | **Not implemented.** | Staff source and auth-user crosswalk; whether multiple/temporary/acting assignments exist; time boundaries, correction, administrators, unit-scoped visibility. | No membership table is justified merely as dormant config. Implement only after semantic contract; keep membership independent of permission/authority. | Effective/historical assignments and correction provenance work; multiple assignments per user supported if required; no role/approval granted by membership; cross-unit RLS tests. |
| §10, §12 5C.1 PR draft/header/lines / §17 functional | PR foundation plan only; no schema, API, UI, validation, permission, or tests. | **Not implemented.** | Requesting unit/ownership; requester eligibility and on-behalf; own/unit visibility and edits; required fields, quantity/UOM precision; organizational identity source. | Do not implement operational PR now. Once these are decided, draft may remain non-monetary and isolated from budget/FX/accounting. | Dedicated PR model (not PO); creator and unit fields server-protected; lines atomic; RLS scope matches approved ownership; draft changes no budget, rate, PO, journal or supplier; UI/API validations pass. |
| §10, §12 5C.2 submission/review/return/reject/resubmit | No PR/workflow implementation. Existing journal workflow is accounting-specific and cannot be reused as procurement authority. | **Not implemented.** | Meaning of submission, reviewer scope, return/rejection/reasons, resubmission history, separation of duties and permitted approvers. | A neutral workflow engine cannot make these decisions. Build state machine only from an approved state/actor matrix; permission checks alone do not define authority. | Explicit transition matrix and immutable event history; unauthorized/skipped transitions denied in API and DB; submission is not approval; comments and actor/time provenance tested. |
| §8, §12 5D.1 budget ownership/allocation / §17 accounting | `budget_lines` planned amount by financial year and COA account; no unit ownership/allocation API/UI. | **Partially implemented:** planned budget line only. | Allocation source, funding-unit identity, allocation cardinality/cross-unit rules, financial year semantics, change authority. | Yes for a clearly labeled read-only planned-budget register/report using existing schema and `budget.view`; no “available” or utilization claim. Do not assign funding units. | Shows exact planned rows and year/account; permission protected; no calculated availability, reservation, commitment, or financial posting; empty/error states and tests. |
| §8, §12 5D.2 reservation/commitment ledger / §17 accounting | No reservation/commitment ledger or event; existing journal system distinct. | **Not implemented.** | What event reserves; commitment recognition, release/reversal, partial fulfilment, cancellation and year-end semantics; accounting relation. | Not safe to create financial ledger with undefined events. Preserve current `planned_amount`. | Once authorized: atomic traceable events with lifecycle/correction, concurrency-safe availability, no double count, reconciliation tests against journal/actual values, no draft reservation. |
| §10, §12 5E sourcing/evaluation/award/contracts | No sourcing or contract schemas/API/UI/tests. | **Not implemented.** | Applicable methods, solicitation/evidence requirements, thresholds, evaluation and award authority, delegation, contract responsibility. KRG IQD 1B reference is not an SU threshold. | No operational sourcing/award config absent decision source. Existing supplier/PO register can have factual search. | Authorized method/state matrix; evidence and actor trail; no hardcoded threshold; unauthorized award transitions fail; approved PR/PO cardinality represented. |
| §12 5E PO lines/totals/lifecycle / §17 functional | PO header only, status constraint and draft insert. No line table/transition API/UI. | **Partially implemented:** draft header; no lifecycle. | Line field semantics/UOM, quantities, pricing, tax/discount, precision/rounding, status transition authority, PR relation and split/aggregate behavior. | Descriptive-only lines are not automatically safe: they affect document meaning and later matching. Add only after neutral line contract; monetary totals remain gated. | Header/lines atomic; correct cardinality; no client ownership/status spoof; totals use approved precision/tax rules; lifecycle audit and transition tests; initial draft remains safe. |
| §12 5F receiving/quantity reconciliation | No receiving tables/routes/UI/tests. | **Not implemented.** | What constitutes delivered/received/accepted; responsible actor/evidence; partial, rejected, returned and service quantity rules; PO line dependency. | Do not enable receipt/acceptance without meaning and authority. Could design a non-operational evidence model only after required capture semantics exist. | Independent receipt records and quantity invariants; idempotent/duplicate protection; no implication of invoice approval or payment; transitions and RLS tested. |
| §12 5F invoices/matching/liability | No invoice or match model. | **Not implemented.** | Duplicate supplier invoice key, line matching/variance/partial rules, tax, correction, recognition event and accounting basis. | A generic invoice record still risks asserting business meaning; keep off until invoice and liability semantics supplied. | Duplicate prevention; approved matching and correction rules; draft invoice cannot book liability; liability event distinct and posts only through journal workflow. |
| §12 5G payment / §17 accounting | No payment APIs/tables/UI/bank integration. | **Not implemented.** | Authorization vs execution, segregation, bank controls, evidence of confirmation/settlement, correction and posting rules. | Cannot be operationally implemented without authority and settlement evidence. A created record must not mean paid. | Explicit separate states/events; no execution claim before confirmation evidence; approved liability link, duplicate/idempotency, journal integration and audit tested. |
| §3, §12 5H currency/rate source | `20261208120000...`; currencies/rates, validation/API/UI, append-only rate records and `audit_exchange_rate_insert()`; tests. | **Implemented as source registry**, not operational rate service. | Rate source governance if records are to represent approved rates. | Yes: factual source listing/search and provenance can be maintained; do not mark current/approved. | Source, recorded actor/time, effective date and exact numeric value preserved; audit trigger records full new row; no automatic selector. |
| §12 5H operational rate selection/snapshots/rounding | No transaction rate selection/snapshot or accounting FX. | **Not implemented.** | Approved source/authority per event, rate date and staleness, snapshot point, precision/rounding, correction, functional currency and FX gain/loss. | Do not select latest or calculate transaction conversions. Explicit rate-ID input alone is insufficient to establish authority/rules. | Selected rate is immutable and provenance-linked at defined event; rounding and conversion reproducible; old transactions not recalculated; approved posting integration tests. |
| §12 5H procurement/accounting interface / §17 accounting | Existing journal creation/posting and GL; no procurement source integration. | **Not implemented.** | Recognizable accounting events, chart mapping, periods, source document, currency basis, reversal/correction rules and authorized posting actor. | Can keep an interface boundary/design contract; no journal entries or pseudo-commitments. Use established journal validation when event basis exists. | Atomic source-event/posting relation; balanced entries; valid accounts/open period; duplicate prevention; authorized post, audit and reversal; no direct bypass. |
| §3, §12 audit events / §17 auditability | Append-only audit table, trigger functions; hardening migration and current SQL test. | **Implemented for accounting and exchange rate; partial for Phase 5 supplier/PO.** | Event scope, before/after payload, sensitive-data exclusions, actor attribution, correction and retention/review rules for future lifecycle. | Safe now to audit existing supplier/PO CREATE operations narrowly because current mutation contract is create-only. Record minimal non-PII provenance/row identity and avoid secrets/contact data. Confirm trigger path owner and no client insert grant. | Local role-context tests prove create audit exactly once with actor/action/module/record metadata; no duplicate or PII leakage; hardening and existing trigger tests pass. Lifecycle before/after events wait for approved semantics. |
| §12 reporting / §17 functional and accounting | Procurement UI registers; GL reports posted journal lines; budget placeholder. No PR/lifecycle financial reports. | **Partially implemented.** | Truthful underlying event data. Financial totals require defined concepts. | Yes for factual lists/status counts on current rows and planned-budget lines; no “commitment”, “available”, “liability”, “received”, or “paid” totals. | Each report labels source state; authorization and filters apply; no inferred financial totals; query and UI tests prove aggregation corresponds exactly to underlying records. |
| §6/§7 API, UI, authorization/RLS / §17 auth | Existing supplier/PO and rate APIs/UI use `requirePermission`, session-bound Supabase, validators, RLS. No UI for missing workflows. | **Implemented for current surfaces; missing for absent modules.** | Each new feature must have defined capability and row scope; no membership or UI-only security. | Extend only implemented, evidence-supported read/report/audit scope. Do not seed role assignments or grant Super Admin automatically. | Every route checks exact permission; protected fields allowlisted; direct DB RLS/grants mirror scope; tests cover `anon`, authorized, unauthorized and cross-record access. |
| §17 DB integrity, append-only history, atomicity | Existing FK/check/RLS and immutable audit/B1/rate structures; PO/B1/audit SQL regression. | **Partially satisfied system-wide.** Future workflows absent; concurrency and correction patterns not established. | Each event's identity, uniqueness, precision, atomic operations, correction and retention semantics. | No speculative ledger/table. Future stages require additive migration, realistic concurrency tests, rollback test, preservation of current data. | Clean migration chain; constraints and concurrent duplicate/over-allocation cases tested; no historical migration edit; append-only histories remain immutable. |
| §17 automated tests and docs | Vitest and SQL test conventions; historical closure validation; reports. | **Partially satisfied:** current regression scope has recorded results; absent workflows have no tests by definition; default build environment issue remains. | Disposable local DB and supported build environment; hosted validation is separate. | Yes: next mission must rerun focused/full local checks and add tests for any new features. | Migration chain, SQL/RLS/grants, API, UI, integration, full Vitest, lint, typegen, tsc, diff, supported production build all have explicit actual outcomes; never hide failures. |
| §17 separate development/institutional/production completion | Reports state these are separate. | **Implemented as documentation discipline**, not an operational approval. | Institutional policy approval and deployment controls remain external gates. | Keep distinct. | Final report separately states code completion, institutional approval, hosted validation, and production readiness; no claim exceeds evidence. |

## 5. Candidate scope assessment

This evaluates the requested candidate areas directly. “Configurable” does not by itself make an implementation safe; the configuration needs an identified data source, authorized editor, and meaning.

| Candidate | Neutral work supportable now | What must remain disabled / gated | Decision |
|---|---|---|---|
| Requisition draft creation and management | Build common validator/test patterns or UI groundwork only; no record model that implies ownership. | Operational create/edit requires owning unit, requester/on-behalf, visibility and correction semantics. | Do not implement operational PR now. |
| Requisition lines and validation | Validation for purely descriptive fields can follow once required fields, UOM, quantity precision and editing contract are defined. | No price, totals, budget, FX or accounting effects in draft; no fabricated required fields. | Gate data model until line contract. |
| Requesting-unit/funding-unit separation | Preserve as explicit separate concepts in future designs and tests. | No arbitrary unit selector or funding FK without source/cardinality/ownership. | Requirement is firm; concrete values and relations are gated. |
| Generic organizational membership/effective dates | B1 tests and empty structural identity foundation remain safe. | Membership assertions require source, user mapping, date boundaries, multiplicity, correction, steward and access scope. | Do not add dormant membership tables solely to appear complete. |
| Permission-aware actions | Existing `requirePermission` supports exact capability checks. New capability labels can be added only with clearly defined purpose; do not assign roles. | A capability does not identify eligible approvers/reviewers or row scope. | Reuse infrastructure when action policy is defined. |
| Configurable workflow states/transitions | A state machine can be represented after transition/actor semantics are supplied. | No generic engine with arbitrary transitions/defaults; no hidden authority via unit membership. | Defer engine and operational transitions. |
| PO lines/totals/lifecycle | Preserve header and draft boundary; potentially add descriptive line data after a defined contract. | Pricing, taxes, totals, UOM, rounding, status authority and PR lineage. | Defer lines/lifecycle until contract; totals definitely require financial rules. |
| Supplier improvements | Search/filter and factual register/reporting using current fields; security/audit coverage for create. | Onboarding, eligibility, qualifications, documents, banking and deactivation authority. | Small evidence-based improvements are safe; governance is not. |
| Receiving/reconciliation | None operationally safe without defined evidence categories. | Received/accepted/rejected/returned meaning and role; PO lines dependency. | Defer. |
| Invoice/matching | Possible future ingestion envelope only after scope, unique reference and correction semantics. | Match, tax, liability and payment implications. | Do not create operational invoice model now. |
| Budget attribution/non-posting availability | Read-only planned-budget register/report from `budget_lines` and COA is safe if explicitly labeled planned. | Funding attribution and any availability formula, including commitment/reservation deductions. | Implement planned-only view; no availability calculation. |
| Currency snapshots and explicit rate input | Preserve rate registry and improve source provenance display. | A rate snapshot on financial record still asserts a stage/authority/rounding basis. | No transactional snapshot or selector until decision. |
| Procurement audit events | Add minimal audit coverage to existing supplier/PO creation paths, whose operations already exist. | Future transition/event taxonomy, sensitive before/after payload and retention need defined scope. | Safe narrow CREATE audit work is recommended in next mission. |
| Procurement/financial reporting | Factual supplier/PO/rate lists, PO status counts and planned budget rows. | Commitments, availability, receiving, liability, payment and FX totals. | Safe report-only slice; labels must be explicit. |
| Procurement/accounting interface | Define a boundary that calls established journal workflow; retain no-op until a defined event exists. | Any posting, mapping or liability/commitment until event basis, accounting rules and authority are established. | Do not implement an interface that can post yet; preserve existing accounting. |

## 6. Recommended dependency-ordered implementation sequence

The following is the complete next-mission sequence for the work that can proceed from current repository evidence. Each stage should be independently reviewable and additive. Gated stages are explicitly included so the roadmap is not silently discarded, but must stop at their stated evidence gate.

### Stage 0 — Preservation and baseline

* **Scope:** Record branch/status and checksums for existing untracked migration/tests/reports; inspect actual migration chain and generated database schema; do not overwrite or stage existing work.
* **DB/API/UI:** None.
* **Authorization/audit:** None.
* **Tests:** Baseline focused and full Vitest, lint, typegen, TypeScript, `git diff --check`; identify safe disposable Supabase project before DB commands.
* **Acceptance:** Existing working-tree data preserved; only authorized new files differ; no hosted endpoint/database touched.
* **Dependency:** None; mandatory first stage.

### Stage 1 — Preserve and rerun existing security regressions

* **Scope:** Verify PO draft insert, B1 empty/immutability/RLS and audit hardening without rewriting completed tests. Resolve PO residual evidence only inside a newly created disposable DB by querying `LOCAL-PO-%`; never query a shared database.
* **DB:** No schema changes unless a concrete source defect appears; apply full existing migration chain to a fresh isolated local project.
* **API/UI:** No changes.
* **Authorization/RLS:** Exercise real `anon`, `authenticated`, and `service_role` contexts and effective table/column grants; preserve policy contracts.
* **Audit:** Verify existing audit tests and security-definer paths.
* **Tests:** PO/B1/audit SQL tests and post-rollback fixture-specific checks; procurement/accounting focused Vitest.
* **Acceptance:** All regressions pass and roll back; no claim about hosted deployment; fixture count accurately scoped.
* **Dependency:** Stage 0.

### Stage 2 — Current-record procurement audit coverage

* **Scope:** Add audit events only for existing supplier and PO creation mutations. Do not create an event framework for nonexistent workflow actions.
* **DB:** Add narrow triggers/function or extend an existing audited function; minimal event payload with actor, operation, table/module, record ID, timestamp and only approved non-sensitive values. Preserve append-only client restrictions and SECURITY DEFINER/search_path discipline. No grants to client roles.
* **API:** Keep current session-bound route contracts and field allowlists; do not use service role.
* **UI:** None beyond existing success/error behavior unless audit-history viewing is separately permissioned and already supported by exact existing policy.
* **Authorization/RLS:** Verify inserts are authorized by the current authenticated creator and event writing remains trigger-owned; authenticated clients cannot forge audit rows.
* **Tests:** Database role tests for exactly-once event, actor attribution, no audit row on rejected insert, no contact PII/secrets in payload, immutable audit row; route regressions unchanged.
* **Acceptance:** Existing supplier/PO creates receive truthful audit evidence; no extra event on retries, no spoofing, no change to current grants or API response contract.
* **Dependency:** Stage 1; confirm safe payload and actor behavior from existing schema. If insert actor cannot be reliably established, stop this stage rather than infer it.

### Stage 3 — Planned-budget factual read surface

* **Scope:** Replace the budget placeholder with a clearly named “Planned budget” read view based only on existing `budget_lines` and chart account labels. No available-budget or utilization language.
* **DB:** Prefer no migration if current `budget.view`/RLS supports the query; otherwise a narrowly scoped grant/policy only after effective privilege review. Do not add funding-unit columns or ledger.
* **API:** Session-bound, `requirePermission` for existing budget view capability; validate year/account filters; select only necessary fields; no service-role bypass.
* **UI:** Responsive table/card with loading, empty, error states and explicit planned-only label; no inferred totals beyond exact sum of planned rows, clearly labeled if shown and tested.
* **Authorization/RLS:** Route and database must both enforce existing view permission; check cross-role behavior and client field visibility.
* **Audit:** Read-only; no mutation audit needed.
* **Tests:** API permission, filters, malformed query, exact row/aggregate consistency, empty/loading/error and permission-aware UI states; SQL query/role coverage where needed.
* **Acceptance:** User sees only planned allocations represented by stored rows. Screen never calls value “available,” “committed,” “spent,” or “remaining”; no budget mutation occurs.
* **Dependency:** Stage 1; verify current budget RLS/permission code before selecting API shape.

### Stage 4 — Factual procurement reports and usability

* **Scope:** Add useful search/filter and non-monetary status counts to existing supplier/PO/rate data. Avoid new lifecycle states and ungrounded financial summaries.
* **DB:** No new tables; indexes only if query volume/plan justifies and migration is additive.
* **API:** Extend existing list endpoints or narrowly add report endpoints, with exact permissions and allowlisted filters.
* **UI:** Search, supplier/PO status/date/currency display using persisted values; distinguish draft PO and rate source record. Provide loading/empty/error states.
* **Authorization/RLS:** No broader row visibility; server-side exact capability and RLS remain mandatory.
* **Audit:** Read-only reports; preserve creation audit from Stage 2.
* **Tests:** Route filtering, invalid filters, cross-permission denial, pagination/order determinism; UI empty/loading/responsive states.
* **Acceptance:** Every displayed count/list can be traced to source rows and persisted states; no approval, award, commitment or paid state implied.
* **Dependency:** Stages 1–2.

### Stage 5 — B1 administration and membership gate (decision package, no new operational model)

* **Scope:** Preserve B1 test-only empty foundation and prepare a field/decision gate based on concrete upstream evidence. No unit seed or membership creation.
* **DB/API/UI:** No schema/API/UI change until data authority, temporal model and steward are established.
* **Authorization/audit:** Membership must never imply procurement or approval permission. No role assignments.
* **Tests:** Continue synthetic B1 test. Future membership tests must include overlapping/multiple/acting temporal cases if supported, history corrections, cross-unit access denial and non-escalation.
* **Acceptance to advance:** Identified source, stable identifiers, maintainer, effective-time and correction semantics, user mapping, multiplicity and access policy are all documented from authoritative evidence.
* **Dependency:** Stage 1, plus independent institutional data/decision gate.

### Stage 6 — PR draft and lines (gated; not enabled by this mission)

* **Scope when gate is met:** Separate internal requisition from supplier PO; descriptive draft header and lines only; no budget reservation, currency conversion, PO creation or journal.
* **DB:** Additive header/line FKs and constraints only after owner, line fields, quantity/UOM and identity/version model are specified; atomic create/update; protect creator/ownership/state; forced RLS.
* **API:** Dedicated permission, server-side owner assignment (never arbitrary client unit), allowlists, parent/line scope checks, transaction atomicity.
* **UI:** Distinct requisitions UI; visible requesting unit and requester from verified identity source; no funding/approval inference; clear draft and empty/loading/error states.
* **Authorization/RLS:** Explicit creator/on-behalf/own-unit visibility policy from decision; separate requester, reviewer and approver; membership alone grants nothing.
* **Audit:** Approved create/correction history and actor/time; no sensitive unnecessary data.
* **Tests:** RLS and API spoofing, cross-request line isolation, simultaneous updates, rollback on line failure, draft has no effects on budget/PO/rates/journals.
* **Acceptance:** Contract/authority gate passed; draft can be managed as specified and has no financial effect.
* **Dependency:** Stages 1 and 5 gate; PR specification and authorization decisions.

### Stage 7 — Submission/review workflow (gated)

* **Scope:** Submit, return, reject, resubmit and decision records only with approved state/actor/comment semantics. Approval thresholds are not guessed.
* **DB/API/UI:** Explicit transition constraints/RPC or atomic server transaction; action endpoints; timeline and comment interface.
* **Authorization/RLS:** Actor/action matrix, separation-of-duties and reviewer scope defined; no unit-membership implication.
* **Audit:** Append-only transition events with prior/new state, actor, time, reason/comment handling.
* **Tests:** Every allowed/forbidden transition, replay/idempotency, concurrent decisions, request ownership and audit history.
* **Acceptance:** Approved transition matrix and reviewer authority source; submission is not approval unless an explicit rule says so.
* **Dependency:** Stage 6; authorized workflow requirements.

### Stage 8 — Funding attribution and budget events (gated, in separate sub-stages)

* **Scope:** First define funding-unit attribution and planned allocations; separately define availability; only later reservation and accounting commitment event records. Never transform `planned_amount` into these events.
* **DB:** Reuse `budget_lines`/COA; add allocation relation or event ledger only if cardinality and events are specified. Atomic, uniquely identified, reversible/traceable, concurrency-safe records.
* **API/UI:** Permission-protected allocation and balance views; each concept separately labeled.
* **Authorization/RLS:** Separate budget owner/funder and requester; explicit role/capability source, no membership-derived approval.
* **Audit:** Every allocation/event/release/correction with authorized actor and immutable provenance.
* **Tests:** Concurrency, partial fulfillment, cancellation, release/reversal, fiscal-year boundary, duplicate events, reconciliation, and no draft reservation.
* **Acceptance:** Approved allocation source, year rules, availability formula, reservation trigger, commitment trigger and release/reversal/year-end semantics.
* **Dependency:** Stages 5–7 as applicable; financial decision package.

### Stage 9 — Sourcing and PO lifecycle (gated)

* **Scope:** Sourcing/evaluation/award/contracts, PR-to-PO link, lines, totals and transitions only as each has an approved meaning and authority.
* **DB/API/UI:** Reuse suppliers/PO; add lines and immutable lifecycle history, validated totals only when price/tax/discount/rounding rules exist; atomic create and transitions.
* **Authorization/RLS:** Define creator, buyer, evaluator, approver, award and PO transition roles. Do not seed them.
* **Audit:** Record sourcing evidence references and every allowed transition without claiming policy compliance based on a guessed method.
* **Tests:** Duplicate/source evidence integrity; no unauthorized award/status change; PR-PO cardinality/split cases; totals precision and currency consistency.
* **Acceptance:** Applicability, method, threshold, evidence, authority/delegation and PR-PO cardinality defined. Do not use KRG IQD 1B as university threshold.
* **Dependency:** Stages 6–8 and authoritative procurement decisions.

### Stage 10 — Receiving, invoice and liability (separate gated capabilities)

* **Scope:** Model receipt observation and invoice separately; match only using defined quantity/value/tolerance rules; liability only at explicit accounting event.
* **DB/API/UI:** Reuse PO lines and suppliers, add distinct receipt/invoice/liability records with FKs and uniqueness; keep draft documents non-posting.
* **Authorization/RLS:** Separate receiving, invoice review, liability recognition and payment roles.
* **Audit:** Immutable events and evidence references; corrections/reversals preserve history.
* **Tests:** Partial receipt, rejected/returned/service cases, duplicate invoice, partial match, correction, no liability on PO or draft invoice, accounting period validation.
* **Acceptance:** Receipt/acceptance evidence, matching rules, tax/accounting recognition and correction requirements approved.
* **Dependency:** Stage 9 line/award contract and finance decisions.

### Stage 11 — Payment, FX and accounting integration (gated)

* **Scope:** Payment authorization, execution, confirmation, settlement and accounting posting are distinct. Snapshot exchange rate at an approved event; no latest-rate selector.
* **DB/API/UI:** Reuse currencies/rates, journal workflow, periods and GL; add payment event/snapshot only with source/authority, precision/rounding, currency basis and posting semantics.
* **Authorization/RLS:** Defined maker/checker/executor/confirming roles, banking controls and segregation; no service-role ordinary operations.
* **Audit:** Payment stages, rate provenance, journal relation, confirmations and reversals traceable and immutable.
* **Tests:** Idempotent execution evidence, duplicate settlement, partial payment, FX calculation, balanced journal, closed period, correction/reversal and no “paid” on creation.
* **Acceptance:** Approved payment and accounting procedures, rate source/selection, rounding, FX treatment, chart mapping, liability event and posting authority.
* **Dependency:** Stages 8–10 and authoritative finance decisions.

### Stage 12 — Full regression and completion decision

* **Scope:** Validate the implemented scope without masking deferrals.
* **Tests:** Fresh disposable migration chain; all SQL regression tests under actual roles; API/unit/UI/integration; workflow/financial invariants; full Vitest, lint, Next typegen, `npx tsc --noEmit`, `git diff --check`, and supported production build. Record default build limitations separately. Hosted validation only under separate authorization.
* **Acceptance:** All tests run or have explicit blockers; no historical migration edits, duplicate ledgers/catalogs, false financial totals, leaked PII, role escalation, or unverified hosted claims. Final report distinguishes development, policy approval, hosted verification and production readiness.
* **Dependency:** Every implemented stage above.

## 7. Genuine blockers and exact evidence gates

| Blocked capability | Missing authoritative input and why it changes correctness | Safe technical foundation that remains | Keep disabled until | Sufficient evidence to advance |
|---|---|---|---|---|
| Unit catalog and membership | Source, identifiers, steward, person-to-auth mapping, temporal/multiple/acting and correction rules determine whether data is true and current; access rules affect confidentiality. | Empty B1 identity/version schema and synthetic regression only. | Any real unit/membership ingestion, member API, or unit-scoped access. | Traceable source and identifier mapping; data owner/steward; effective dates/corrections; multiplicity; access matrix; authorization tests showing membership grants no extra permission. |
| Unit-owned PRs | Unit owner, requester eligibility, on-behalf authority and own/unit visibility determine ownership and cross-unit disclosure. | Reuse session auth/validators and separate design; no records. | Create/edit/submit endpoints and unit selector. | Explicit owner/requester/edit/view rules and authoritative identity/unit mapping; required header/line contract and submission semantics. |
| PR review/approval | “Submit”, “review”, “return”, “reject”, “approve” and delegation imply authority and legal/business meaning. | Technical transaction/audit patterns; no engine. | Any decision action or approval UI. | Actor/action matrix, separation of duties, reviewer scope, reasons, resubmission and approval limits sourced from an authorized specification. |
| Funding and budget availability | Funding owner/cardinality and availability formula determine financial state; current planned amount cannot answer it. | Read-only planned budget rows/report. | “Available”, “remaining”, budget check or funding assignment. | Approved allocation source; fiscal-year definition; treatment of reservations, commitments and actuals; cross-unit allocation and concurrency semantics. |
| Reservation/commitment ledger | Event points and cancellation/release/partial/year-end behavior decide whether funds are encumbered or accounting-committed. | Keep distinct conceptual fields in plans; no ledger entries. | Any balance reduction or commitment posting. | Explicit event/state lifecycle and reconciliation rules with approved accounting treatment. |
| Sourcing, award, contracts, PO lifecycle | Procurement methods, thresholds, evaluation/award/delegation and PO authority are not established. | Current draft-only PO register; factual lists/status counts. | Operational transitions, threshold checks, award records and contracts. | Applicable approved rules and role/delegation matrix. Public KRG reference alone is insufficient. |
| PO lines/totals | Item/UOM/quantity, cost/tax/discount, currency and rounding change contractual value and later reconciliation. | Existing PO header and currency field. | Totals, commitments, or financial comparison. | Approved data contract, precision/tax/discount/rounding rules, line correction/versioning and transition rights. |
| Receipt/acceptance | Physical/service evidence and acceptance responsibility determine whether supplier performance is recognized. | None beyond separate future stage design. | “Received”, “accepted”, rejected/returned or payable signals. | Approved receiving evidence, roles, partial and non-conforming handling, and PO line rules. |
| Invoice/liability | Duplicate identity, matching/tax, liability recognition and reversal determine accounting and legal balances. | Keep separate module boundary; no operational record. | Liability or accounting event; do not treat a draft invoice as one. | Invoice reference uniqueness, matching/variance/tax, recognition trigger, accounting mapping and correction rules. |
| Payment/settlement | Authorization, execution, confirmation, bank control, segregation and evidence determine whether money moved. | Existing journal and audit foundations. | Any executed/paid/settled state. | Approved roles, controls, confirmation evidence, settlement and reversal/posting contract. |
| FX/accounting | Rate source/authority, date selection, rounding, functional currency, gain/loss and correction alter recorded amounts. | Existing currencies and append-only source rates, audited. | Rate selection/conversion or financial posting. | Defined event-specific source and approval, snapshot point, precision/rounding, accounting basis and FX treatment. |

These blockers do not require contacting university personnel as part of this planning task. They mean repository evidence is insufficient to encode a claim as fact. A future decision package may be prepared from existing sources; approval or authoritative source is needed before the gated behavior is enabled.

## 8. Complete validation strategy

1. **Repository preservation:** confirm branch/status, list tracked/untracked/ignored Phase 5 artifacts without exposing secrets, checksums for user-owned untracked deliverables when changing files, no staging.
2. **Migration chain:** create a newly named disposable local Supabase project with explicit isolated project ID/ports/container/volume; apply all migrations in timestamp order. Never reset an existing project. Validate all migrations and dependencies, and record exact local identity without secret values.
3. **Database grants/RLS:** query effective table and column privileges including PUBLIC/inherited grants; test anon, authenticated with/without exact permission, service role; inspect policies/triggers/function owners and security-definer settings. Assert unauthorized direct SQL/PostgREST access fails.
4. **Rollback and preservation:** run each SQL test transactionally; compare complete preexisting sentinel/PO records; use exact fixture prefixes; verify rollback and no test-created residue. Do not conflate this with a hosted result.
5. **Authorization/API:** test permission missing/present, session client use, protected-field spoofing, cross-record/unit scope when defined, malformed inputs, atomic failure, concurrency/idempotency and sanitized errors.
6. **Workflow:** once implemented, test every allowed and forbidden state transition, actor/segregation rule, replay, concurrent decision, correction, and event-history integrity.
7. **Budget/accounting invariants:** use separate fixtures and assertions for planned amount, availability, reservation, accounting commitment, actual journal expenditure, liability, payment. Prove drafts have zero side effects. Validate balanced journals, valid/postable accounts, open fiscal period, atomicity, duplicate prevention and reversals through existing journal workflow.
8. **Currency/audit:** prove every conversion uses the selected approved immutable snapshot, never current/latest lookup; precision/rounding reproducible; source and actor provenance complete; audit writes once, append-only, no sensitive payload; no historical revaluation.
9. **Application:** focused validation tests, route authorization/validation tests, component tests for permission/loading/empty/error/responsive states, then realistic local end-to-end journeys for implemented features.
10. **Quality:** repository-configured Vitest suite, lint, Next route type generation, `npx tsc --noEmit`, `git diff --check`, and production build. Record failed default build and any supported fallback separately; a fallback does not erase failure.
11. **Hosted separation:** no hosted validation is implied. Any future hosted schema/app test requires separate explicit authorization and environment control; local tests cannot establish production grants or connectivity.

## 9. Recommended boundary for the next single implementation mission

### 9.1 Fully implement now from existing evidence

Within one comprehensive mission, the best safe implementation boundary is:

1. Preserve and rerun PO, B1, and audit regressions on a new disposable local migration chain; correct only concrete source/test defects.
2. Add narrowly scoped audit coverage for existing supplier and PO creation, limited to non-sensitive event metadata and proven actor attribution.
3. Implement a permission-protected, read-only **Planned Budget** view from `budget_lines` and existing COA labels. Do not call it available budget and do not mutate financial records.
4. Improve factual search/filter and status counts for current supplier/PO/rate registers, if query and permission contracts support them; no invented lifecycle or financial aggregates.
5. Complete API/component/database tests and full quality checks for these bounded features; produce an evidence report.

These changes are useful now without pretending that the institution has supplied policy. Before implementation, verify actual budget view grants/policies and ensure audit payloads exclude supplier contact PII. If either safety precondition is not demonstrated, narrow that subtask or stop it while completing independent work.

### 9.2 Safe foundations that remain non-operational

* B1 generic identity remains empty/inaccessible; synthetic tests only.
* Existing rate registry remains source data; no selected/approved/current status.
* Existing supplier/PO records may be audited and reported factually; no sourcing, award, or lifecycle actions.
* Existing budget lines may be displayed as planned values; no allocations, availability, reservation, or commitment.
* Existing journal path remains the only possible future accounting route; no procurement source posting until event/accounting basis exists.

Do not add unconfigured “disabled” membership, requisition, workflow, invoice, receipt, payment, or commitment tables solely to claim a foundation. A dormant schema with undefined ownership or event semantics can still constrain future behavior and create a false impression of readiness.

### 9.3 Capabilities not implementable without authoritative information

Operational organizational membership and unit-owned PRs; submission/review/approval; sourcing/award/contract/PO transition authority; funding allocation and budget availability; reservations/commitments; receiving/acceptance; invoice matching/liability; payment execution/settlement; and transaction FX/accounting treatment all remain gated as detailed in section 7. No technical implementation should assert these meanings until their evidence is available.

## 10. Criteria before Phase 5 may be declared complete

1. Every master-plan requirement has an implemented outcome or an explicit approved deferral with owner/source/dependency; no requirement disappears from the traceability matrix.
2. All policy-independent, useful scope identified in the matrix is implemented and tested, including factual budget reporting and current-record procurement audit coverage if their stated preconditions are met.
3. Every operational feature has a documented data contract, transition/authority matrix, permission/RLS design, audit contract and non-happy-path tests.
4. Planned budget, availability, reservation, accounting commitment, actual expenditure, liability and payment remain distinct and reconcile where enabled.
5. No draft requisition or PO creates reservation, FX transaction, liability, or journal entry; no receipt implies invoice approval/payment; no created payment implies execution.
6. Existing supplier, currency, B1, audit, accounting, budget and RBAC foundations remain intact; no duplicate catalogs/ledgers or historical migration edits are introduced.
7. All relevant local SQL, role/RLS, API, UI and integration regressions pass on a fresh disposable database; full Vitest, lint, type generation, TypeScript, diff checks and supported build have actual recorded outcomes.
8. Remaining local residual checks use exact fixture names. Hosted permissions/connectivity are separately labeled unverified unless independently authorized and tested.
9. Documentation reconciles source and test evidence and distinguishes software development, institutional approval, hosted validation, and production readiness.

Even then, “Phase 5 software development complete” would not mean institutional approval or production readiness. Those remain separate gates. This report does not start Phase 6 and does not declare Phase 5 complete.
