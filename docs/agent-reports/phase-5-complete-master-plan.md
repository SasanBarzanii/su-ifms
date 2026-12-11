## 1. Executive Summary

**Recommendation:** Preserve and extend the existing architecture. Do not build duplicate accounting, supplier, PO, currency, or organizational identity systems. Complete the remaining work in gated, additive stages.

The repository already contains substantial accounting foundations, a supplier/draft-PO register, a currency and exchange-rate source registry, the empty organizational identity foundation, and audit-log privilege hardening. It does **not** contain organizational memberships, PRs or lines, budget ownership or availability controls, procurement approvals, sourcing, receiving, invoices, payments, or procurement-to-accounting integration.

One concrete defect is visible in the checked-in migration chain: authenticated users have column-level INSERT permission on `purchase_orders.status`, and the table’s INSERT policy does not restrict the initial status to `draft`. The API rejects a submitted status, but direct database clients with the same capability can bypass that route and choose another allowed status. The smallest correction is additive: revoke the status column’s INSERT privilege and make the database insert policy require `status = 'draft'`. This deserves priority before expanding PO use.

Organizational membership and unit-owned PRs remain gated. The Phase 5B.1 tables are intentionally empty and inaccessible to application clients; Phase 5B.2 explicitly recommends DEFER. No verified employee-to-unit source, assignment timing, requester eligibility, on-behalf authority, PR visibility, funding ownership, or budget commitment rule exists in the repository.

**Repository state:** branch `dev/phase-5-procurement-expenses`, checkpoint `90fdc96ea0720341a9242e4c0acf0561f337afdc`. The working tree has one pre-existing untracked report, `docs/agent-reports/phase-5-next-stage-architecture-review.md`, from the preceding task. It was not modified. The tracked working tree showed no changes.

This is a repository review only. I did not run tests or SQL, access a database, or modify files. References to successful tests or local database validation below are reports recorded in repository documents, not validations performed in this review. No hosted/live schema was inspected.

## 2. Existing Phase 5 Work Inventory

| Category | Verified inventory |
|---|---|
| **A. Implemented and verified in repository** | Supplier and draft-PO schema/API/UI; IQD/USD currency and append-only rate-source foundation; Phase 5B.1 organizational identity/type/version tables; audit-log client privilege hardening; prior-phase chart of accounts, journals, periods, general ledger, and budget lines. Relevant implementation reports record application tests and, for B1 and audit hardening, disposable local database validation. |
| **B. Implemented but requiring additional testing** | PO draft-only behavior is enforced by the route but not by the current database INSERT grants/policy; that gap needs a direct database-role regression test and additive correction. More generally, the implementation reports record prior test runs, but this review did not rerun tests. Hosted configuration and effective permissions remain unverified. |
| **C. Partially implemented and requiring extension** | Accounting foundations exist, but no procurement-originated commitment, liability, or payment flow integrates with them. `budget_lines` exists but has no organizational allocation, availability balance, reservation, release, or commitment ledger. Currency and rates are recorded, but no operational rate-selection policy or transaction snapshot exists. Supplier/PO registers exist, but lifecycle operations, PO lines, totals, and procurement audit coverage do not. |
| **D. Planned but not implemented** | Membership is only planned and explicitly deferred in `docs/implementation-plans/phase-5b2-organizational-membership-foundation.md`. PRs and lines are only planned in `docs/implementation-plans/phase-5-purchase-requisitions-foundation.md`. No procurement approval, sourcing, contract, receiving, invoice, payment, budget reservation, or procurement accounting integration is implemented. |
| **E. Blocked by unresolved institutional or legal decisions** | Real unit data and membership; unit-owned PR eligibility/access; budget ownership and funding allocation; reservation and commitment events; PR-to-PO lineage; sourcing methods, thresholds, and authority; receiving and invoice controls; accounting recognition and FX; audit events/retention/review. Existing official-source research documents are evidence-limited and do not convert these into approved Soran University policy. |
| **F. Genuine defect requiring correction** | `purchase_orders.status` is included in the authenticated column INSERT grant in `20261207120000_phase_5a_suppliers_procurement.sql`. The INSERT policy checks `procurement.create` and `created_by = auth.uid()` but not `status = 'draft'`. The API rejects `status` and omits it, but direct PostgREST/database use can bypass the route. See section 11. |

### Inventory evidence and remaining work

| Area | Repository evidence and current behavior | Remaining work |
|---|---|---|
| Supplier / PO foundation | `supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql`; routes `app/api/procurement/suppliers/route.ts` and `app/api/procurement/purchase-orders/route.ts`; panel `components/procurement-panel.tsx`; implementation report `docs/agent-reports/phase-5-procurement-register-implementation.md`. Suppliers and draft POs can be listed/created under procurement permissions. | Correct database-level status control. Add edits, lifecycle, lines, or audit only when requirements justify them. |
| Currency / rate foundation | `supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql`; `app/api/exchange-rates/route.ts`; `components/exchange-rates-panel.tsx`; validators/tests. IQD/USD catalog and append-only rate entries exist. | Operational rate source, authority, selection, correction, effective-time, commitment snapshot, rounding, and FX accounting remain unresolved. |
| Organizational identity B1 | `supabase/migrations/20261208130000_phase_5b1_organizational_identity_foundation.sql`; implementation report `docs/agent-reports/phase-5b1-organizational-identity-foundation-implementation.md`. Empty generic types, stable units, immutable structural snapshots; no client access. | Repeatable regression validation can be added. Real records and maintenance access await an authoritative source and governance. |
| Organizational membership B2 | Plan only: `docs/implementation-plans/phase-5b2-organizational-membership-foundation.md`. | Remains DEFER until source, identity mapping, effective-time, multiplicity, correction, administration, and access rules are established. |
| PR | Plan only: `docs/implementation-plans/phase-5-purchase-requisitions-foundation.md`. No PR migration, API, UI, or tests exist. | Resolve owning unit, creator/on-behalf eligibility, fields/lines, draft access/editing, and submission boundary before implementing. |
| Audit logs | Baseline in `20261206113100_phase_1_3_schema_baseline.sql`; hardening in `20261209120000_audit_logs_client_privilege_hardening.sql`; local SQL test `supabase/tests/audit_logs_privilege_hardening.sql`. | Audit infrastructure exists, but it does not define procurement audit events, retention, or review. Extend with scoped changes only after the event policy is established. |
| Budget / COA / journals / GL | `20261206113100_phase_1_3_schema_baseline.sql`; `20261206113200_create_budget_lines.sql`; accounting routes and `src/lib/general-ledger.ts`. | Preserve these models. Add budget ownership/ledger and procurement accounting integration only after the intended financial events and allocation model are defined. |

## 3. Verified Implemented Features

### Supplier and purchase-order register

The Phase 5A migration defines:

- `suppliers`: UUID, unique supplier code, required name, optional contact fields, active flag, creator, and timestamps.
- `purchase_orders`: UUID, unique PO number, required supplier FK (`ON DELETE RESTRICT`), order date, status, description, creator, and timestamps. Status is constrained to `draft`, `submitted`, `approved`, `completed`, or `cancelled`.

Both tables use forced RLS. Authenticated users receive SELECT and limited-column INSERT. SELECT requires `procurement.view`; INSERT requires `procurement.create` and creator identity. No authenticated UPDATE or DELETE grants are provided.

The supplier and PO GET/POST routes use `requirePermission`, a session-backed Supabase client, and allowlist validation in `src/lib/procurement-validation.ts`. The PO route omits status so the database default produces `draft`. The `components/procurement-panel.tsx` provides the register UI.

The implementation report `docs/agent-reports/phase-5-procurement-register-implementation.md` records focused tests, full-suite results, lint, TypeScript, and diff-check success at that implementation checkpoint. It records build failures caused by environment/toolchain constraints. These are historical report results, not re-run results for this review.

### Currency and exchange-rate foundation

`supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql`:

- Creates `currencies` and seeds IQD and USD.
- Creates append-only `exchange_rates` with `rate_to_iqd numeric(24,12)`, source/type, effective date, creator, and timestamp.
- Enforces positive non-NaN rate values and disallows an IQD-to-IQD rate row.
- Adds an audit trigger for inserted rate records.
- Adds `exchange_rates.view` and `exchange_rates.manage` permission definitions but makes no role assignments.
- Adds `purchase_orders.currency_code` with IQD default and a currency FK.

The API and UI can record rates, but no rate is marked operational/current/approved and no automatic rate-selection behavior exists. Draft USD POs require no rate snapshot.

`docs/agent-reports/phase-5-currency-exchange-foundation-implementation.md` records prior application tests and static review. `docs/agent-reports/phase-5-currency-exchange-local-db-validation.md` records disposable local migration validation; hosted Supabase was not used for that validation.

### Organizational identity B1

The actual migration `supabase/migrations/20261208130000_phase_5b1_organizational_identity_foundation.sql` confirms that B1 is implemented and empty:

- Types are data-driven, with no seeded or fixed category list.
- Organizational units have stable UUID identity.
- Structural versions are immutable snapshots, with a generic parent snapshot FK.
- `recorded_at` is provenance only, not an effective date or current-version selector.
- Type and snapshot mutation is blocked; parent-cycle checks are generic.
- All three tables have RLS enabled and forced, no policies, and no client grants.
- No permissions, roles, real units, memberships, or financial references are created.

The implementation report `docs/agent-reports/phase-5b1-organizational-identity-foundation-implementation.md` records a successful disposable local full migration-chain test using synthetic data. This review did not rerun it.

### Audit log privilege hardening

The baseline granted `anon` and `authenticated` SELECT, TRUNCATE, REFERENCES, TRIGGER, and MAINTAIN on `audit_logs`. The additive migration `supabase/migrations/20261209120000_audit_logs_client_privilege_hardening.sql` revokes client privileges and grants authenticated SELECT only; it does not change service-role privileges or the existing `audit.view` policy.

The report `docs/agent-reports/audit-logs-privilege-hardening-implementation.md` and script `supabase/tests/audit_logs_privilege_hardening.sql` record actual-role local tests for permissions and trigger-based audit writes. The report states that preserved sentinel verification checked ID, action, module, and description—not every row column.

## 4. Partially Implemented Features

### Supplier and PO lifecycle

The current register creates suppliers and draft POs. It does not implement PO edits, cancellation, submission, approval, completion controls, lines, totals, contracts, receiving, or invoice association. The database status check lists possible values but does not define transition authority. The exposed status INSERT grant is the defect described in section 11.

The API tests mock Supabase and establish route behavior. They do not prove database privilege enforcement. Database-level tests are needed for the status correction.

### Currency

Currency codes and rates can be recorded, but the system does not identify which rate applies at a business stage, who approves it, or how corrections work. The presence of `effective_date` records source data; it does not make a selector or establish weekend/holiday/staleness rules.

### Budget

The repository has budget-line inputs and views, not a budget-control lifecycle. There is no distinction in code between available, reserved, committed, recognized, and paid amounts because those functions do not exist yet.

### Accounting and general ledger

Accounting supports chart management, journal creation and workflow, periods, and a posted-journal general ledger. It has no source integration from PR/PO/receiving/invoice/payment, no accounting commitments, no multi-currency journal treatment, and no procurement-specific audit events.

## 5. Unimplemented Features

Repository searches and the plans/reports support the following as absent from implementation:

- Organizational-unit administration UI/API and real organizational data loading.
- Employee identity mapping and organizational membership.
- Requesting-unit or funding-unit references on financial records.
- Purchase requisition header and line tables, validation, API, UI, permissions, or tests.
- PR submission, budget review, procurement/sourcing review, approvals, or PR-to-PO lineage.
- RFQ, quotations, tenders, bid evaluation, award, and contract tracking.
- PO line items and totals.
- Budget availability calculations, allocations by unit, reservations/pre-commitments, releases, or commitments.
- Receiving, technical acceptance, supplier invoices, matching, liabilities, or payment processing.
- Procurement/PR lifecycle audit taxonomy and retention behavior.
- Commitment-stage exchange-rate snapshots, operational FX selection, FX differences, or multi-currency posting.
- Tax/withholding or supplier banking.

Do not treat a plan, dashboard placeholder, permission label, or status value as proof these features exist.

## 6. Existing Architecture and Dependencies

### Application patterns to reuse

- Next.js App Router routes use `requirePermission` from `src/lib/authorization.ts`.
- Supabase server operations use the session-bound client from `src/lib/supabase-server.ts`.
- API validators use explicit field allowlists and typed return values.
- Existing route and UI tests use Vitest.
- Dashboard modules and panels are integrated in `app/page.tsx`.

The Next.js project’s `AGENTS.md` note requires reading the installed Next.js guide under `node_modules/next/dist/docs/` before writing code. That is an implementation prerequisite; no code was written in this review.

### Database patterns to preserve

- Add timestamped migrations after the current chain; do not change historical migrations.
- Preserve existing RLS and grants; use additive, narrowly-scoped changes.
- The B1 organization tables are not an application-facing catalog yet.
- Existing `currencies` is the sole currency model; reuse it.
- Existing `chart_of_accounts` is a hierarchical accounting model; do not create a parallel accounting catalog from reported expenditure spreadsheets.
- Existing audit log is append-only for clients and has protected trigger-based recording.
- Existing numeric columns use `numeric(20,2)` for budget and journal entries; this is evidence of existing schema, not authorization for new PR/FX rounding rules.

## 7. Security and Authorization Assessment

`src/lib/authorization.ts` loads the authenticated user, profile display name, roles, and permissions. `requirePermission(module, action)` checks exact capability names through RBAC. `src/lib/module-permissions.ts` controls dashboard visibility separately. Visibility is not authorization.

Database RLS is an additional boundary. Existing procurement policies require exact capabilities and authenticated creator ownership. Currency catalog is read-only to authenticated users; exchange-rate insert requires the dedicated manage capability and creator match. No real role assignment for exchange-rate permissions is made in the migration chain.

Security requirements for future work:

- Keep identity, organizational membership, record ownership, RBAC capability, and approval authority separate.
- Do not infer membership from `profiles`, `user_roles`, email, auth metadata, or job title.
- Do not infer descendant access from the generic organizational hierarchy.
- Do not reuse broad `procurement.view/create` for PR or unit-level scopes without explicit design.
- Enforce rules in both route validation and RLS/database constraints; client UI hiding is not a security boundary.
- Treat caller-controlled IDs, status, creator, timestamps, permissions, unit references, financial events, and audit metadata as untrusted.
- Do not use a service-role client to bypass RLS for ordinary user operations.
- Preserve audit trigger writes while constraining clients. For new events, define event scope and retention before coding.
- Test actual database roles and effective grants locally where relevant; API mocks alone do not prove RLS or privileges.

The migration baseline includes broad ACLs on some legacy tables, while access is also constrained by RLS. Effective hosted grants and role memberships cannot be verified from repository files alone. Avoid broadening any access until a specific use case and grant/RLS test are defined.

## 8. Accounting and Budget Assessment

### Accounting

The Phase 1–3 schema baseline in `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` includes:

- `chart_of_accounts` with account hierarchy, type, normal balance, activity/postability flags, and hierarchy validation.
- `accounting_periods` with open/closed/locked states.
- `journal_entries` and `journal_entry_lines`, with debit/credit `numeric(20,2)`.
- `create_journal_entry(...)`, balance validation, lifecycle guards, and `record_accounting_audit()`.
- General Ledger route/helper at `app/api/accounting/general-ledger/route.ts` and `src/lib/general-ledger.ts`; reports posted journal lines and explicitly lacks opening balances.

Accounting APIs and tests cover journal and period routes. They are reusable systems of record; Phase 5 should not write a second ledger or bypass their controls.

### Budget

`supabase/migrations/20261206113200_create_budget_lines.sql` defines `budget_lines` with unique `(financial_year, account_id)` and a planned amount. It does not store actual balance, amount reserved, committed, or paid. Its audit integration is explicitly deferred, and `record_accounting_audit()` labels events as accounting.

### Required financial distinction

Any eventual integration must separately model and reconcile:

1. **Budget availability/check:** whether an allocation may support a request.
2. **Reservation/pre-commitment:** a reversible control hold, if and when policy says one occurs.
3. **Accounting commitment:** the event that creates a recognized accounting obligation under the approved basis.
4. **Invoice/liability recognition:** the event and evidence for a payable.
5. **Payment:** authorization, execution, settlement, and bank evidence.

No one of these should be represented by reusing `planned_amount` or changing a PR draft into a journal entry. The event definitions, reversals, partial fulfillment, year-end, and FX treatment remain unresolved.

## 9. Organizational and Funding Ownership Assessment

B1 provides stable unit identity and immutable structure snapshots but no temporal “current” meaning or maintenance path. A historical financial record must eventually preserve the unit identity and the structural context appropriate to that event. The exact version-selection/effective-time model is not settled; `recorded_at` must not be used as a substitute.

B2 membership remains a plan-only **DEFER**. It correctly identifies that an assertion lacking source, effective period, correction, and access semantics could be mistaken for current authorization.

Requesting unit and funding unit must be independently represented if both exist. `budget_lines` currently represents a year/account planned amount, not a unit-owned appropriation or allocation. Do not add a second budget model or attach PR directly to a budget line until the University’s allocation/cardinality rules are established.

Manager, acting assignment, delegate, and approval authority must not be inferred from membership, title, or parent/child hierarchy.

## 10. Purchase Requisition and Procurement Assessment

A PR is a distinct internal request; a PO is a supplier-facing record. Existing PO schema/routes should remain and be extended only when an approved PR-to-PO relationship is known.

The PR plan proposes a small descriptive draft with requester and descriptive lines, avoiding price/total/budget effects. However, creator-private drafts without unit ownership risk becoming a different model. A user-selected unit without membership/on-behalf rules risks unauthorized ownership claims. Therefore do not implement an operational PR table/API/UI until at minimum the owning-unit rule, creator eligibility, on-behalf authority, draft visibility/editing, and required header/line semantics are established.

Once that gate is satisfied, implement draft capture separately from submission, review, approval, sourcing, budget reservation, PO creation, receiving, invoices, accounting, and payment. Draft estimates must not reserve funds, select an FX rate, or create accounting entries.

Supplier, tender, award, contract, and procurement threshold applicability remain policy/legal questions. KRG source reports in the repository distinguish public regulation from Soran-specific applicability; they do not justify treating the IQD 1,000,000,000 reference in Instruction No. 1/2024 as a University threshold.

## 11. Identified Defects and Required Corrections

### Confirmed: PO status can be chosen through direct authenticated inserts

**Evidence**

- `supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql` grants authenticated INSERT on `purchase_orders(status)` along with its other insert fields.
- Its `purchase_orders_insert` policy checks `procurement.create` and `created_by = auth.uid()`, but does not require `status = 'draft'`.
- `app/api/procurement/purchase-orders/route.ts` omits status and `src/lib/procurement-validation.ts` rejects it. `app/api/procurement/purchase-orders/route.test.ts` verifies that route behavior.

**Impact**

The API’s draft-only contract is not enforced for direct authenticated database clients with `procurement.create`. The schema permits other statuses, and the database insert policy does not limit initial values to draft. This is a genuine boundary mismatch, though it does not prove that an existing user has exploited it.

**Smallest safe correction**

Add a timestamped migration that:

1. Revokes authenticated column-level INSERT on `purchase_orders.status`.
2. Replaces or tightens the existing INSERT RLS policy to require `status = 'draft'`, in addition to the current permission and creator checks, providing defense in depth if grants change later.
3. Leaves existing PO data, statuses, API contracts, unrelated grants, service-role privileges, and historical migrations unchanged.

Add a local database regression test using an authenticated role with a synthetic permission assignment: INSERT omitting status succeeds as draft; explicit non-draft status fails; creator spoofing remains denied; existing records remain unchanged. Extend the route test only if needed to retain the rejected-status contract.

### Other defects

No other Phase 5 defect was confirmed from the reviewed files. Live hosted grants, actual role assignments, and deployed schema were not inspected; do not infer their state from migrations alone.

## 12. Complete Remaining Phase 5 Roadmap

| Stage | Classification | Existing functionality to preserve | New functionality required | Main dependencies / gate |
|---|---|---|---|---|
| **5A.1 PO status hardening** | Correct a verified defect | Supplier/PO tables, API, UI, RLS, draft default | Additive privilege/policy correction and DB regression test | None beyond local migration validation |
| **5B.1 regression coverage** | Add functionality to existing validation | B1 schema and implementation report | Repeatable local synthetic regression script for B1 guarantees | Disposable local PostgreSQL/Supabase only |
| **5B.2 organizational data readiness** | Extend existing foundation only when authorized evidence exists | B1 UUID identities, type catalog, immutable snapshots | Controlled data load/admin process and history semantics | Authoritative source, type/change governance, effective-time and correction rules |
| **5B.3 membership** | Gated new capability | B1 identity; existing auth user IDs and RBAC remain separate | Effective-dated or otherwise explicitly governed staff-to-unit assignments, maintenance provenance, safe access model | HR source, user/staff crosswalk, multiplicity, assignment timing, correction, authorization scope |
| **5C.1 PR draft** | Gated new capability | Existing session auth, validators, tests, B1 units, currency catalog | PR header and descriptive line model, API/UI, dedicated capabilities, RLS, audit contract | Owning unit, creator/on-behalf rule, visibility/editing, header/line requirements, quantity/UOM |
| **5C.2 PR submission/review** | Gated workflow extension | Draft records and audit infrastructure | Submission boundary, returned/correction flow, budget check interface, Procurement intake | Meaning of submission, reviewer function, immutable history, audit event rules |
| **5D.1 budget ownership/allocation** | Extend existing budget model or add justified allocation relation | `budget_lines`, COA, existing `budget.view/edit` | Unit/funding ownership, allocation cardinality and cross-unit relationships | Official budget source, owner model, fiscal/year rules, multiple allocations |
| **5D.2 reservation/commitment ledger** | New financial event capability; do not duplicate journals | Existing budget model and journal pipeline | Distinct reservation, commitment, release/reversal events and balances | First reservation event, accounting commitment event, cancellation/partial fulfillment/year-end rules |
| **5E. sourcing/contracts and PO lifecycle** | Extend existing procurement records | Supplier register and PO identity/routes | Sourcing records, award/contract tracking, authorized PO lifecycle, PR-to-PO links/lines | Applicability, thresholds/methods, authorities, PR/PO cardinality, contract responsibilities |
| **5F. receiving/invoice/liability** | New downstream transaction capabilities | Supplier/PO records, accounting periods, audit log | Receipt/acceptance, invoice/matching, liability recognition | Acceptance evidence, matching rules, partials, accounting recognition |
| **5G. payments** | New capability | Accounting journals, audit, supplier records; do not treat supplier contact fields as bank controls | Payment authorization/execution/settlement records and accounting integration | Payment authority, banking control, segregation, settlement evidence |
| **5H. FX/accounting integration and reporting** | Extend existing rate registry, journal and GL | `currencies`, `exchange_rates`, `journal_entries`, `general-ledger` | Approved stage-specific rate snapshot, IQD equivalents, posting/FX difference and reports | Rate authority/source/effective-time, rounding, accounting basis, FX treatment |

These are development gates, not claims that the listed policies are official or approved.

## 13. Exact Implementation Order

1. **Correct the PO status boundary** with one additive migration and a local database-role regression. Preserve the PO API/UI and existing data. This is the only confirmed defect that should precede feature expansion.
2. **Add reproducible local B1 regression validation** using synthetic data. Do not populate the tables or enable client access.
3. **Keep PR and membership implementation paused** until independent identity, ownership, visibility, and submission requirements are answerable. Existing public-source reviews and targeted evidence packages may be used as context, but not as institutional authorization.
4. **Establish organizational data and membership semantics** before loading real units/memberships or using them for access. Reuse B1 identities/version rows; never infer membership from RBAC or profiles.
5. **Implement PR draft capture** as its own model, distinct from supplier POs. Keep requesting-unit ownership separate from funding allocation; do not add price/budget effects unless approved field and financial rules support them. Add dedicated permissions and RLS; do not assign real roles in a migration.
6. **Implement submission and budget review separately** from draft. Add only state transitions and audit events tied to defined responsibilities and correction semantics.
7. **Extend budget ownership and controls** after allocation and reservation/commitment rules are known. Preserve `budget_lines` and COA; decide by evidence whether to extend or add a separate allocation/event model.
8. **Extend procurement sourcing and PO lifecycle** using existing suppliers and POs. Add PR-to-PO lineage only after one-to-many/many-to-one/split/aggregate behavior is decided.
9. **Add receiving, invoice, liability, and payment stages** as separately auditable events, connected to existing accounting through authorized, balanced journal posting.
10. **Add FX snapshots and accounting treatment** at the approved financial event, using the current currency/rate tables. Do not pick “latest” rates or define rounding/FX gain-loss behavior by convenience.
11. At each stage, add migration/API/UI/unit/database tests and update documentation. Run full tests, lint, TypeScript, diff checks, production build, and disposable local migration/security integration validation before considering the stage complete.

## 14. Existing Files to Reuse or Extend

These are the principal existing files to preserve; modifications should be limited to behavior the stage requires.

| Existing file | Reuse or extend |
|---|---|
| `supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql` | Reference only; do not edit. Add status hardening in a new migration. |
| `app/api/procurement/suppliers/route.ts` | Preserve supplier GET/POST; extend only if approved supplier lifecycle is defined. |
| `app/api/procurement/purchase-orders/route.ts` | Preserve list/draft-create API; later add authorized lifecycle or line operations without replacing existing contract. |
| `src/lib/procurement-validation.ts` | Extend for approved PO/PR data contracts rather than introducing duplicate validators. PR-specific validation should stay clearly separated if semantics differ. |
| `components/procurement-panel.tsx` | Preserve supplier and PO register; add distinct PR interface only after gate. |
| `app/page.tsx` | Reuse existing shell/module integration; do not infer permission from visual navigation. |
| `src/lib/authorization.ts` | Reuse exact capability checking; add no membership/approval semantics here until designed. |
| `src/lib/module-permissions.ts` | Extend navigation mapping only when dedicated capabilities and modules are approved. |
| `supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql` | Reference only; do not edit. Reuse `currencies` and `exchange_rates`; future changes additive. |
| `app/api/exchange-rates/route.ts` | Extend only for a separately approved rate selection/approval contract. Existing endpoints append and list records. |
| `components/exchange-rates-panel.tsx` | Preserve source-record display/entry; do not label any rate approved/current without approved rules. |
| `supabase/migrations/20261208130000_phase_5b1_organizational_identity_foundation.sql` | Reference only; preserve immutable, empty, fail-closed foundation. |
| `supabase/migrations/20261206113200_create_budget_lines.sql` | Preserve existing line model and permissions; extend/add allocation only after governance. |
| `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` | Historical source only; do not edit. Reuse existing COA, journals, periods, audit functions and policies. |
| `app/api/accounting/journal-entries/route.ts` and posting/submit routes | Reuse validated journal workflow for approved accounting entries; do not bypass it. |
| `app/api/accounting/general-ledger/route.ts`, `src/lib/general-ledger.ts` | Reuse for posted journal reporting; extend for new approved dimensions only when the accounting model supports them. |
| `src/lib/*validation*.test.ts`, route/component tests, and `supabase/tests/audit_logs_privilege_hardening.sql` | Follow existing Vitest and local SQL validation conventions; retain regression coverage. |

## 15. Genuinely Necessary New Files

Only add these when their stage is approved:

### Immediate security correction

- `supabase/migrations/<timestamp>_phase_5a_purchase_order_draft_status_hardening.sql` — additive grant and RLS correction.
- `supabase/tests/purchase_order_draft_status_hardening.sql` — disposable local role-context validation.

### B1 repeatable validation

- `supabase/tests/organizational_identity_foundation.sql` — synthetic local assertions for current B1 invariants; no production fixtures.

### Future gated PR work

- `supabase/migrations/<timestamp>_phase_5_purchase_requisitions.sql` — only after ownership, access, fields, and lifecycle are settled.
- `src/lib/purchase-requisition-validation.ts` and `.test.ts`.
- `app/api/procurement/requisitions/route.ts` and `.test.ts`.
- A PR panel and component test, if the existing dashboard is the approved destination.
- Additional line/submit endpoints only where the final contract requires them.

### Future financial workflow

Names and number of migrations/APIs for budget allocation, reservation/commitment, PO lines, contracts, receipt, invoices, and payments should not be pre-created. Their correct shape depends on unresolved cardinality, event, authority, and accounting decisions. Avoid speculative files or a generic workflow engine.

## 16. Risks and Deferred Institutional Decisions

Unresolved decisions that materially affect implementation include:

- Authoritative organizational and membership sources, unit identifiers/types, stewardship, effective dates, corrections, and hierarchy access.
- Whether multiple or acting memberships are valid and how users map to employee records.
- PR creator eligibility, owning unit, on-behalf authority, draft visibility/edit/correction, required headers/lines, quantity precision/UOM, and submission.
- Budget owner/funder, cross-unit and multi-allocation behavior, availability check, first reservation, commitment event, reversals, partial fulfillment, and year-end.
- Procurement authority/applicability, method and tender thresholds, committee/delegation roles, emergency/direct-award rules, and sourcing evidence.
- PR-to-PO lineage, PO status transition authority, contract and receiving responsibility, acceptance evidence.
- Invoice matching and accounting recognition/posting event.
- Payment authorization versus execution, settlement evidence, bank controls.
- Stage-specific exchange-rate source/authority/effective time, correction, rounding, approval currency, accounting basis, and FX differences.
- Audit event taxonomy, Internal Audit timing, retention, and correction history.

Do not claim that public-source research resolves these rules. The reports `docs/agent-reports/phase-5-public-institutional-evidence-review.md`, `docs/agent-reports/phase-5-krg-procurement-regulation-assessment.md`, and `docs/agent-reports/phase-5-krg-current-authority-research.md` record provenance, extraction, applicability, and uncertainty limitations. In particular, neither public status nor a KRG monetary reference establishes the University’s procurement thresholds or application permissions.

A configurable foundation is appropriate only when the configurable values and their authority are defined. “Configurable” must not become a way to ship arbitrary permissions, guessed defaults, or an unreviewed workflow.

## 17. Phase 5 Completion and Acceptance Criteria

Phase 5 development may be declared complete only when every in-scope feature has a defined and tested outcome, and deliberate deferrals are listed. Completion does not itself mean official policy approval or production readiness.

### Functional requirements

- Supplier and PO register remains functional; PO initial status is enforced as draft at both API and database layers.
- Any implemented PR model is distinct from supplier POs and preserves requester, requesting unit, funding unit, and authority as separate concepts.
- Draft, submission, review, approval, sourcing, award, PO, receipt, invoice, commitment, and payment stages exist only to the extent authorized and implemented.
- Draft PRs do not reserve budgets or create journals.
- Existing accounting and GL functionality continues to operate without duplicate ledgers.

### Database integrity

- All changes are additive; historical migrations remain unchanged.
- Referential integrity, uniqueness, numeric checks, atomic operations, and history/correction semantics are tested.
- Requesting-unit and funding-allocation relationships are not conflated.
- Existing accounting records, supplier/PO records, currency/rate records, audit history, roles, and permissions are preserved.

### Accounting correctness

- Availability, reservation, accounting commitment, liability recognition, and payment are separately defined and reconciled.
- Approved journal entries use the existing balanced journal workflow, valid periods, chart validation, and posting controls.
- FX snapshots and IQD equivalents use an approved rate/event/rounding rule; no later rate change silently rewrites historical transactions.
- Reversal, release, partial fulfillment, and period/year-end behaviors are tested wherever applicable.

### Authorization and RLS

- Every endpoint has explicit capability checks and server-side field validation.
- Database grants and RLS enforce the same boundaries, including direct authenticated access.
- No access derives implicitly from membership, hierarchy, job title, or UI visibility.
- Unauthorized cross-unit, cross-request, and system-field manipulation attempts fail.
- Role assignments are separately authorized and not silently seeded by migrations.

### Auditability

- Creation, changes, transitions, financial events, releases/reversals, and administrative changes produce required immutable evidence.
- Existing audit-trigger functionality and restricted client access remain intact.
- Actor, source, event, record identity, before/after values, and timestamps are preserved as approved.
- Retention and review behavior are documented and consistent with applicable rules.

### Automated and regression tests

- Unit tests cover validation, numeric/date behavior, state transition logic, and mapping helpers.
- API tests cover authorization, valid/invalid payloads, concurrency/error responses, and non-disclosure of internal errors.
- Component tests cover permission-dependent UI states without treating UI as enforcement.
- Local database tests exercise real `anon` and `authenticated` roles, RLS, grants, triggers, constraints, and transaction rollback.
- Integration tests cover PR-to-PO, budget events, accounting posting, audit events, and FX snapshots only when those stages exist.
- Full Vitest suite, lint, `npx tsc --noEmit`, `git diff --check`, and production build pass in a supported environment.
- Complete migration chain applies to disposable local Supabase/PostgreSQL. No hosted database is substituted if local testing is unavailable.

### Documentation and known limitations

- Each implementation stage has a report recording changed files, migration behavior, actual test commands/results, security findings, local database results or limitations, and scope boundaries.
- Decisions, configuration sources, permission matrix, lifecycle definitions, and financial event distinctions are documented.
- Remaining policy questions and non-implemented modules are explicitly listed.
- “Development complete,” “institutionally approved,” and “production ready” are separately stated. Production readiness additionally requires applicable authority confirmation, approved role assignments, environment-specific migration review, operational controls, and deployment approval.

**Final recommendation:** correct the PO status privilege boundary first, then add repeatable local regression coverage for B1. Keep membership and operational PR development gated until ownership, identity, access, and workflow semantics are supportable. This path preserves existing work, fixes the one verified security/workflow defect, and avoids building duplicate financial or organizational systems.
