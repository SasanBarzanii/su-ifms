# Phase 5 Purchase Requisitions Foundation

## Purpose and scope

Planning-only proposal for the smallest coherent internal Purchase Requisition (PR) foundation. A PR represents a unit's internal request to buy; it is not a supplier Purchase Order (PO). The consolidated Phase 5 specification is approved for technical planning, while institutional workflow and financial policies remain unresolved. This plan does not authorize implementation or role assignment.

## 1. Verified repository facts

- The current branch is `dev/phase-5-procurement-expenses`, checkpoint `df54529`. Existing Phase 5 migrations are `20261207120000_phase_5a_suppliers_procurement.sql` and `20261208120000_phase_5_currency_exchange_foundation.sql`; historical migrations should remain unchanged and schema evolution should be additive.
- Phase 5A defines `suppliers` and `purchase_orders`. POs are supplier-facing records with a required supplier, PO number and order date; status defaults to `draft`. There is no PR table, PR line table, or PR-to-PO relationship. Existing PO routes accept creation of draft POs and reject client-supplied status. They must remain separate from the proposed PR model; there is no justified automatic conversion.
- The currency migration defines `currencies` (initially IQD and USD), adds `purchase_orders.currency_code` defaulting to IQD, and defines an append-only `exchange_rates` source registry. No operational/current/approved rate-selection policy exists. Draft USD POs need no rate snapshot.
- `profiles` contains `user_id`, `full_name`, language preference, and timestamps. Repository migrations and application code contain no department, faculty, organizational-unit, unit-membership, or unit-manager relation. Roles and permissions identify capabilities, not organizational membership.
- `budget_lines` contains financial year, chart-of-accounts `account_id`, `planned_amount numeric(20,2)`, creator and timestamps. It has `budget.view` and `budget.edit` policies, but no requesting-unit allocation or PR reservation model. Its amount scale is not evidence for PR unit-price precision or rounding policy.
- Existing permissions are catalogued by `(module, action)`. `procurement.view/create` protect supplier/PO register access; `expenses.view` only maps a dashboard module and does not authorize procurement access. `src/lib/authorization.ts` resolves exact permission strings through `requirePermission`; server routes use session-bound `createClient()`. The exchange-rate migration defines permissions but deliberately makes no real role assignments.
- Existing schema uses forced RLS and column-limited grants for sensitive tables. Procurement tables do not have audit triggers. `record_accounting_audit()` writes the fixed module `accounting`; the budget migration explicitly defers budget audit integration. Do not reuse that function unchanged for requisitions.
- Existing tests use Vitest for validators, route authorization and components. The currency local DB report records a disposable local full migration-chain validation; hosted Supabase was not modified. That report does not validate any proposed requisition design.

## 2. Approved business-specification direction

- IQD is the base/reporting and budget-control currency; IQD and USD are the initial transaction currencies. Reuse `currencies`; do not create another currency table or hard-code currency-specific columns.
- A PR is an internal request created by a requesting department/unit. A supplier PO is a later and separate external commitment.
- The intended eventual progression is Draft → Submitted → Budget Review → Procurement/Sourcing Review → Approval → PO creation. Submitted requests will eventually require at least one line. These are target process boundaries, not permission to implement a state machine now.
- Candidate line concepts are description/specification, quantity, unit of measure, unit price, calculated line amount, header-inherited transaction currency, and eventual optional budget-line allocation. The specification says eventual submitted requisitions and issued POs require lines, and monetary totals are calculated. It does not settle technical numeric precision/scale, rounding, or a safe initial costing behavior for draft requisitions.
- Financially committed USD documents eventually preserve the rate metadata and IQD equivalent used at that stage. The commitment gate and rate-selection policy are unresolved. A draft PR has no evidenced commitment event and must not require or select an FX rate.
- Institutional policy must not be inferred for approval or tender thresholds, approver identities/delegations, budget reservation timing, final IQD rounding, rate selection, tax/withholding, accounting/FX posting, retention, or emergency procurement.

## 3. Unresolved institutional requirements

- Which authenticated user population may create requests, and which organizational structure identifies a requesting department/unit and the requester's membership/delegation in it.
- Which capabilities may view only their own requests, view requests for their unit, or review all requests; whether procurement staff may see draft requests; and whether units can have multiple authorized requesters.
- PR numbering ownership/format, required header fields, descriptions/attachments, and list/search requirements.
- What “submitted” means operationally, who can submit, whether a submitted request is immutable, and who owns each review/approval transition. Whether Draft can be edited/deleted is also unresolved.
- Required line description/specification and UOM conventions; quantity precision; whether draft estimates may include unit prices; permitted price precision; calculation scale and rounding; when an amount becomes authoritative; and whether charges/discounts/tax ever apply.
- Whether and when a PR may reference a `budget_lines` row, how account/fund/financial-year eligibility works, and whether that reference is classification, availability checking, pre-commitment, or reservation.
- The PR-to-PO relationship, whether a PO can aggregate PRs or split one PR, and the required approved gate before PO creation.
- Audit events and retention requirements for drafts, lines, edits, submission, reviews, and later corrections.

Until unit identity and access semantics are approved and represented in the data model, true unit-scoped access cannot be implemented safely. Do not substitute user roles or free-text unit names for authoritative unit membership.

## 4. Assumptions that must not be encoded

- Do not treat a PR as a PO, assign it a supplier, create a supplier-facing commitment, or convert it automatically to a PO.
- Do not infer that `procurement.create` permits every staff member to create requests, or that `procurement.view` should expose every requester's drafts. Do not use `expenses.view` as a substitute.
- Do not invent organizational tables, unit identifiers, membership assignments, department names, or role-to-unit mappings in this technical slice.
- Do not expose submit, budget-review, sourcing-review, approval, cancellation, or PO-creation transitions based solely on the target process diagram.
- Do not reserve or consume budget, add a budget ledger, or imply `budget_lines` integration from the existing table.
- Do not require/select an exchange rate, calculate an IQD equivalent, or treat a source registry row as approved for a draft PR.
- Do not pick unit-price/line-total precision or final rounding from `numeric(20,2)` journal/budget fields. Do not add tax, withholding, shipping, discount, or accounting behavior.
- Do not assign proposed permissions to real roles or users without an explicit university-approved matrix.

## 5. Smallest recommended technical slice

The smallest coherent foundation is a **draft-only PR register with descriptive, non-monetary draft lines**, created atomically with a header, listed under requester ownership, and with a separately gated review-all capability. It deliberately stops before submission and every workflow stage.

Suggested initial header: generated UUID, unique system-generated opaque reference (only if repository owners approve an implementation-level numbering convention; otherwise omit the reference pending numbering requirements), requester (`created_by`), required short title/justification, `currency_code` FK to `currencies` default IQD, fixed `draft` status, and database timestamps. `currency_code` is the single inherited transaction currency for all lines. Keep PO schema/behavior unchanged.

Suggested initial line: generated UUID, `requisition_id` FK with `ON DELETE RESTRICT`, stable positive `line_number`, required description/specification, positive quantity using a declared decimal capacity chosen for input preservation (for example `numeric(20,6)` only after confirming this is technical capacity rather than a unit policy), and required free-text unit label with a conservative schema length. Do not include unit price, calculated amount, budget-line allocation, supplier, tax, or exchange-rate snapshot in this slice. If quantity scale/UOM vocabulary is not confirmed, the plan should make those explicit product prerequisites rather than silently hard-code domain policy. Do not assert that these drafts are financially estimated or budget-valid.

Create header and one-or-more descriptive lines as one database transaction using a narrow authenticated RPC or equivalent transaction-safe server-side database operation. An ordinary sequence of independent REST inserts can leave a header without its lines if a later insert fails. No workflow status other than DB-supplied `draft` is accepted. No update/delete API or grant is proposed; consequently this first slice records immutable drafts. If normal draft editing/deletion is required, resolve its ownership, audit, and transition rules before implementation rather than quietly broadening grants.

### Authorization recommendation

Existing `procurement.view/create` are specifically evidenced for supplier and PO registers; reusing them would couple requesters to Procurement and risks broad cross-request visibility. Use distinct capability definitions, for example `purchase_requisitions.create`, `purchase_requisitions.view_own`, and `purchase_requisitions.view_all`. `create` may create a draft owned by `auth.uid()`; `view_own` may read its owned drafts; `view_all` may read across owners for a later authorized review function. These names are a capability proposal, not an organization/role assignment. No proposed permissions are assigned to existing roles in the migration. Keep API checks and RLS policies aligned; a client/UI gate is never the security boundary.

The repository cannot support unit-scoped RLS until authoritative unit and membership tables exist. This initial owner-only visibility is a safe technical boundary, but it is not a complete unit access model. If a unit requester must see colleagues' drafts before those structures and rules are available, stop before implementation and resolve the prerequisite instead of widening visibility.

## 6. Currency and monetary handling

- Reference `public.currencies(currency_code)`; default new headers to IQD and allow only catalogued codes. The initial application allowlist should remain IQD/USD consistent with the catalog, unless a controlled catalog-expansion policy is approved. Line currency is inherited and is not duplicated on each line.
- Do not add a rate FK, copied rate metadata, IQD equivalent, amount, total, or rate lookup for draft requisitions. Draft creation is not evidenced as a financial commitment. No floating-point arithmetic is introduced.
- This minimal slice omits unit price and line amount. That keeps it coherent as a request-for-need record while monetary precision, estimate authority, and rounding are unresolved. The spec's eventual calculated-cost line model remains a later requirement; adding price/amount requires an approved precision/calculation design before implementation.
- Do not connect `budget_line_id` yet. The existing budget model does not identify organizational ownership or define whether a PR performs classification, checking, or reservation.

## 7. Authorization, RLS, grants, and audit implications

- Additive migration: enable and FORCE RLS on both PR tables; revoke broad `PUBLIC`, `anon`, and `authenticated` privileges; grant only authenticated SELECT and narrowly scoped INSERT/RPC execution. Do not grant UPDATE/DELETE/TRUNCATE in this create-only slice.
- Header INSERT must enforce `created_by = auth.uid()` and `status = 'draft'`; client payloads cannot set ID, owner, status, generated reference, timestamps, approval/reviewer fields, or audit metadata. DB defaults generate owner, identity, timestamps, and status. Verify column grants and function security do not allow callers to override those fields.
- Header SELECT is own-row via `created_by = auth.uid()` and `purchase_requisitions.view_own`, or any-row via `purchase_requisitions.view_all`. Do not accidentally use `procurement.view` for global PR access.
- Line SELECT/INSERT must be constrained through the parent requisition: caller must have the relevant own/all capability and be allowed to read/create under that parent. The transaction/RPC must reject line rows whose parent is absent, inaccessible, non-draft, or owned by another user. Do not trust a client-provided owner or status on line records. With no mutation grants, line rows cannot be reassigned or changed through ordinary authenticated table access.
- Prefer a narrowly scoped `SECURITY INVOKER` RPC to preserve caller RLS where feasible. If atomic multi-table create requires `SECURITY DEFINER`, use a fixed empty `search_path`, explicit authenticated caller/permission checks, strict allowlists and ownership checks, minimal execution grants, and no service-role bypass. Compare this tradeoff with repository Supabase conventions before implementation.
- The route must independently require `purchase_requisitions.create` for creation and an appropriate view capability for listing, then use the session-bound server client. A create caller should see the created draft through own-read authorization without needing `view_all`.
- The repository has no established procurement audit policy. Do not copy the exchange-rate audit trigger as an implied requirement or reuse the accounting trigger. Before adding audit triggers, decide which create/edit/submit/review events and payload fields must be recorded and how audit-log visibility applies. At minimum preserve DB creator/timestamp metadata; note that this is not a substitute for the eventual workflow audit dossier.
- No role or user assignment is seeded. Deployment is fail-closed until an authorized administrator assigns capability permissions.

## 8. Exact proposed files

Files below are candidates for a later implementation only, after access and line-field prerequisites are resolved:

- `supabase/migrations/<timestamp>_phase_5_purchase_requisitions_foundation.sql` — create requisition/header and line tables, currency FK/default, constraints/indexes, capability definitions, forced RLS and limited grants, and atomic draft-create function if selected. Do not modify existing migrations or seed role assignments.
- `src/lib/purchase-requisition-validation.ts` — header/line allowlists and validation (including positive decimal-string quantity without JS floating-point conversion, if quantity is approved).
- `src/lib/purchase-requisition-validation.test.ts` — supported field validation and rejection of status, ownership, currency-per-line, amount, budget, supplier, and system-owned fields.
- `app/api/procurement/requisitions/route.ts` — session-bound GET/POST with explicit view/create permission gates and safe errors; POST atomically inserts draft plus lines only.
- `app/api/procurement/requisitions/route.test.ts` — unauthorized/owner/reviewer access, atomic insert handling, validation, unsupported fields and parent/line protection.
- `components/purchase-requisitions-panel.tsx` and `components/purchase-requisitions-panel.test.tsx` — draft request/read-only register UI only, with permission-derived visibility and API security authoritative.
- `app/page.tsx` only if product owners decide where the PR register belongs in the shell; preserve the distinction between Procurement PO register and internal requisition capability.
- `src/lib/module-permissions.ts` and its tests only if a dedicated Requisitions module/navigation destination is approved. Do not map it to an existing module by assumption.

Do not create a second rate/currency model, organizational hierarchy, budget ledger, audit workflow, or speculative workflow test suite in this slice.

## 9. Migration and backward-compatibility strategy

- Add one timestamped migration after the existing currency foundation; leave Phase 1–5A migration files unchanged.
- Reference `currencies` and seed no additional currency rows. Existing PO rows and policies remain untouched. Do not add PR foreign keys to POs in this foundation; there is no approved cardinality or conversion gate.
- New PR rows default to `currency_code = 'IQD'` and `status = 'draft'`. No existing rows require backfill. Apply constraints/indexes without altering supplier/PO grants or status behavior.
- Ensure the migration can apply to a local database with existing suppliers, POs, currencies, rates, and audit rows. Document rollback as removal of only newly added objects, only in disposable/local environments; never prescribe destructive rollback against data-bearing deployments.
- If adopting an RPC, account for function ownership, `SECURITY INVOKER/DEFINER`, fixed search path, execute grants, and PostgREST exposure. Test the transaction rollback case where one line is invalid so no header or partial line set persists.

## 10. Tests and local database validation

Application tests should cover:

- Header and line field allowlists, description/UOM limits, valid IDs, positive quantity representation/scale, and rejection of client IDs, owners, timestamps, statuses, approval data, currency overrides on lines, amounts, rates, budget IDs, supplier IDs, and PO conversion fields.
- API permission gates: no permission, create-only, own-view, and view-all; `procurement.create`, `procurement.view`, `expenses.view`, and `budget.edit` do not accidentally confer requisition access.
- Own draft visible to its requester; another requester's draft hidden from own-view; authorized view-all can read; unauthorized users cannot infer line contents. Create route always records authenticated owner and draft status.
- Atomic create of header plus multiple lines; invalid child causes complete rollback; responses omit sensitive/system fields not needed by the client. No update/delete/status-transition endpoint appears.
- UI distinguishes internal requisitions from supplier POs and does not offer submit/review/approve/convert actions.

Local-only PostgreSQL/Supabase validation should apply the entire migration chain and test the new migration against a database containing existing Phase 5 data. Inspect forced RLS and grants; test owner versus view-all SELECT on both headers and lines; test insert permission, creator spoofing, status spoofing, unauthorized parent IDs, line ownership isolation, and direct UPDATE/DELETE/TRUNCATE denial. Test atomic RPC rollback, IQD default, USD draft acceptance, unsupported currency rejection by FK, and that no exchange-rate lookup or budget mutation occurs. Use synthetic local fixtures only. Do not access hosted Supabase.

## 11. Deliberately deferred work

- Submission and all subsequent budget review, sourcing review, approval, delegation, cancellation, or status transitions.
- Unit-scoped visibility and membership until approved organizational structure and access rules exist.
- Draft editing/deletion and audit-event/retention policy.
- Monetary unit prices, calculated line amounts/totals, taxes/withholding, rounding, FX selection/snapshots, and approval evaluation by IQD equivalent.
- Budget-line allocation, availability checks, pre-commitment, reservation, consumption, release, or reversal.
- RFQ/tender, supplier selection/award, PO creation/conversion/linkage, PO lines/totals, receiving/acceptance, invoices/matching, accounting/FX posting, payments, supplier bank accounts, and emergency procurement.
- Real role assignments or Soran University approver job titles/thresholds.

## 12. Stop condition

This plan is the sole deliverable for the current planning task. Before implementation, resolve requester/unit ownership and visibility, draft edit expectations, required descriptive line fields and quantity/UOM precision, numbering, and procurement audit expectations. No code, migration, test, permission assignment, hosted database, production data, deployment, credential, or `main` change is authorized by this plan-writing request.
