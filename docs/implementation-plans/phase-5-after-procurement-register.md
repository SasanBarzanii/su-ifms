# Phase 5 Follow-on Scope After the Procurement Register

## 1. Verified repository evidence

- The current branch is `dev/phase-5-procurement-expenses`, and the repository is clean at `b7bf6ae` (`feat(procurement): add supplier and purchase order register`). That commit adds supplier and purchase-order list/create API routes, validation, the Procurement panel, permission-gated dashboard integration, tests, and an implementation report.
- Phase 5A remains at `2fe70ad`. Its migration creates `suppliers` and `purchase_orders`, adds forced RLS and limited authenticated grants, and gates SELECT/INSERT with `procurement.view` and `procurement.create`. It does not grant authenticated UPDATE or DELETE.
- Current PO POST rejects a client `status` field and omits status from the insert payload, so the database default creates the record as `draft`. The API uses the session-bound server client and checks the procurement permission. The register tests cover permissions, validation, create/list behavior, safe duplicate/FK errors, and the UI's view/create display.
- `src/lib/module-permissions.ts` still maps Procurement to `procurement.view` and the separate Expenses & Suppliers module to `expenses.view`. There is no expenses table, expense API, expense component, or expense-specific workflow in the repository. The Phase 5A migration contains no supplier invoice or PO line-item tables.
- Repository database evidence includes the Phase 5A migration and the pre-existing `budget_lines` and chart-of-accounts/accounting schema. It does not establish how procurement or expenses should create, consume, or post budget/accounting records.
- The existing plan `docs/implementation-plans/phase-5-next-scope.md` and implementation report `docs/agent-reports/phase-5-procurement-register-implementation.md` preserve the open business questions and list the deliberate deferrals. No newer repository artifact resolves those questions.
- The implementation report records that the test suite, lint, and TypeScript validation passed for `b7bf6ae`; production build attempts failed for environment/toolchain reasons. That validation limitation is not evidence for a new Phase 5 business feature.

## 2. Unresolved requirements

Repository evidence does not determine:

- What an expense record represents, its required fields, attachments, ownership, and lifecycle.
- Whether expenses originate from purchase orders, supplier invoices, direct purchases, reimbursements, or some combination.
- Whether supplier invoices are distinct from expenses, how they relate to purchase orders, and how invoice matching or partial fulfillment works.
- Whether PO line items exist, what quantities/units/taxes/currency/rounding rules apply, or how monetary totals are represented.
- Who may create, edit, submit, approve, complete, cancel, or delete supplier, PO, invoice, and expense records, and the allowed state transitions.
- How approval separation, audit history, budget checks/consumption, chart-of-accounts mapping, journal entries, and payment recording should work.
- Which roles should receive `expenses.*` permissions or any further `procurement.*` permissions.
- The business numbering rules, validation rules, retention rules, and required list/search/report behavior for any new record type.

The existence of an `expenses.view` permission mapping or status values in a database CHECK constraint does not answer these workflow questions. The existing Procurement Register is evidence for supplier and draft-PO listing/creation only.

## 3. Recommended next scope

**Do not start another Phase 5 application feature slice yet.** The smallest evidence-supported continuation is a requirements-resolution step with the relevant product/accounting/security owners. It should produce explicit decisions for the unresolved items above before selecting an expense, invoice, PO lifecycle, or accounting integration implementation.

This is a scope recommendation, not a newly named Phase 5 subphase. No expense table, invoice model, PO line-item model, status transition, accounting posting behavior, or permission assignment can be recommended from current repository evidence without inventing business requirements.

Until those decisions exist, preserve the delivered Procurement Register as the current Phase 5 application scope. Any technical follow-up to the failed production build should be handled as a separate build/toolchain task, not represented as a Phase 5 business slice.

## 4. Exact proposed files

For the recommended requirements-resolution step, no additional application, migration, component, or test file is currently justified. The requested plan is the only file proposed for this planning action:

- `docs/implementation-plans/phase-5-after-procurement-register.md`

There is no evidence-based exact path list for a future implementation until the requirements determine its record model and workflow. After those decisions, derive the migration/API/UI/test files from the approved scope and existing repository conventions; do not pre-create speculative files.

## 5. Authorization and security implications

- Keep supplier and purchase-order endpoints under `procurement.view` and `procurement.create`, with session-bound Supabase access and Phase 5A RLS as the database enforcement layer.
- Do not use `expenses.view` to access procurement records or infer a shared permission from the “Expenses & Suppliers” navigation label. There is currently no expenses endpoint or table to authorize.
- Do not add status update, delete, service-role, or cross-module access paths while requirements remain unresolved. The existing PO creation contract must continue rejecting client-supplied status and rely on the database `draft` default.
- Any future expense/invoice/approval feature needs an explicit role/action matrix and server-side permission checks paired with appropriate database grants and RLS. Client-side module visibility alone is not an authorization boundary.
- Any future integration with budget, accounting, or audit records must define transaction boundaries and failure behavior before implementation; existing tables/functions do not establish those decisions for Procurement.

## 6. Tests and validation

No implementation tests or validation commands are appropriate for this planning-only follow-on. When a requirements-backed implementation slice is approved, its plan should identify focused tests before broader validation. At minimum, use the existing Vitest patterns to cover:

- Validation of the approved data contract, including unsupported/system-owned fields.
- Authorization denial and allowed actions for every new API operation, plus RLS/grant behavior where a local database test environment is available.
- Approved lifecycle transitions, including rejection of invalid transitions and unauthorized actors.
- UI access states and successful/error create or transition flows.
- Regression of procurement permissions and the existing supplier/PO endpoints.
- Full test, lint, type, and build validation; track the known production-build/toolchain failure separately if it remains unresolved.

No code, tests, migrations, or external systems were changed or exercised for this review.

## 7. Deliberately deferred work

Preserve every existing Phase 5A and Procurement Register deferral until explicit requirements and repository evidence resolve it:

- Supplier invoices.
- PO line items and all monetary design, including PO totals.
- Update/delete behavior for suppliers and purchase orders.
- Approval transitions and all status lifecycle behavior beyond new POs defaulting to `draft`.
- Procurement audit integration or changes to accounting audit functions/triggers.
- `budget_lines` integration.
- `chart_of_accounts` integration.
- Expenses capture/posting, payment processing, budget consumption, and accounting journal generation.
- Supplier deactivation rules.
- Any new role/permission assignments for expenses or workflow transitions.

No hosted Supabase, production data, deployment, credentials, or `main` work is part of this plan.
