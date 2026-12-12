# Phase 5 Next Scope: Procurement Register

## 1. Verified repository evidence

- The active branch is `dev/phase-5-procurement-expenses`; Phase 5A is committed as `2fe70ad` and adds `suppliers`, `purchase_orders`, updated-at triggers, forced RLS, grants, and policies. No Phase 5A implementation work is proposed here.
- `suppliers` has a unique `supplier_code`, required `supplier_name`, optional contact fields, `is_active` defaulting to true, and creator/timestamps. `purchase_orders` has a unique `po_number`, a required supplier foreign key (`ON DELETE RESTRICT`), required `order_date`, optional description, and a status constrained to `draft`, `submitted`, `approved`, `completed`, or `cancelled` (default `draft`).
- Phase 5A grants `authenticated` SELECT and limited-column INSERT on both tables. Its SELECT policies require `has_permission('procurement', 'view')`; INSERT policies require `has_permission('procurement', 'create')` and `created_by = auth.uid()`. Neither table grants authenticated UPDATE or DELETE. The migration expressly defers supplier invoices, PO monetary fields, and audit triggers.
- `src/lib/module-permissions.ts` maps Procurement to `procurement.view` and Expenses & Suppliers to `expenses.view`. The tests in `src/lib/module-permissions.test.ts` verify that mapping. The procurement database policies use the `procurement` permission namespace; the separate Expenses & Suppliers navigation item does not imply that it can access these tables.
- `src/lib/authorization.ts` exposes `requirePermission(module, action)`, and `src/lib/supabase-server.ts` creates a cookie/session-backed server client. Existing API routes such as `app/api/chart-of-accounts/route.ts` gate handlers with `requirePermission`, validate request fields, then use that server client. The app shell in `app/page.tsx` loads permissions and presents Procurement as a navigation module, but currently has no procurement panel.
- There are no procurement API routes, procurement components, or procurement-specific API/component tests in the repository. Existing route and component tests demonstrate Vitest coverage patterns.
- The repository contains no verified procurement workflow requirements or additional product specification resolving the deferrals listed below.

## 2. Unresolved business requirements

These questions remain unanswered by repository evidence and should not be encoded as policy in this slice:

- Whether users should create suppliers and purchase orders through the application now, and which roles should receive `procurement.create`.
- Required business validation beyond database nullability, uniqueness, foreign keys, and column lengths; including supplier code/PO number formats and duplicate handling conventions.
- Whether suppliers may be created inactive, how inactive suppliers should appear, and whether a PO may reference one.
- PO numbering ownership/format and whether users supply `po_number` or numbering is generated elsewhere.
- Which PO statuses a creator may initially select. A DB check constraint lists values but does not define permitted transitions or who may set them.
- Search, filtering, pagination, sorting, localization, and expected record volumes.
- Whether Procurement and Expenses & Suppliers should share a destination or remain separate workflows.

The recommended UI/API should expose a small register/create experience based only on fields already granted by Phase 5A. Product owners must resolve the open validation and status-entry choices before a production-ready workflow is claimed. If status policy is not resolved, only create new POs as `draft` and do not expose status editing.

## 3. Recommended next slice

Build a **Procurement register with basic supplier and purchase order listing and creation** against the Phase 5A tables. This is the smallest coherent application slice directly supported by the explicit view/create policies and grants. It should:

- List suppliers and purchase orders for users with `procurement.view`.
- Provide create forms for supplier and PO records only to users with `procurement.create`.
- Populate a PO's supplier selector from visible suppliers and submit the selected `supplier_id`.
- Limit submitted properties to the columns Phase 5A permits for INSERT. Do not accept `id`, `created_by`, or timestamp fields from clients; rely on database defaults and RLS for identity/ownership.
- Default a newly created PO to `draft` and keep its status out of the user-editable form until initial status policy is resolved.
- Add Procurement to the existing app shell experience. Keep the Expenses & Suppliers module separate or unchanged pending a product decision; do not relabel its permission.

This recommendation treats CREATE as a repository-supported capability, not proof that the business has approved a particular workflow. Confirm the open requirements before release.

## 4. Exact proposed files/components

Proposed implementation files for this slice (none are created by this plan):

- `app/api/procurement/suppliers/route.ts` — permission-gated GET and POST for supplier listing and creation.
- `app/api/procurement/purchase-orders/route.ts` — permission-gated GET and POST for purchase order listing and draft creation.
- `src/lib/procurement-validation.ts` — allowlisted field parsing and validation based on verified schema constraints; no business format rules unless separately resolved.
- `src/lib/procurement-validation.test.ts` — unit tests for accepted fields, malformed input, limits, and rejected unsupported fields.
- `components/procurement-panel.tsx` — register views and create forms for suppliers and draft purchase orders; accept view/create capability props for presentation only.
- `components/procurement-panel.test.tsx` — render, access-dependent control visibility, loading/error/empty states, and form submission tests.
- `app/page.tsx` — render the Procurement panel for the existing Procurement navigation item and pass `procurement.create` capability. Server-side route/database authorization remains authoritative.
- `app/api/procurement/suppliers/route.test.ts` and `app/api/procurement/purchase-orders/route.test.ts` — permission denial, validation, success, constraint/error mapping, and response tests using the established API route test conventions.

No migration is indicated for this slice because Phase 5A already defines the needed tables, grants, and RLS policies. Revisit that only if a resolved requirement cannot be represented safely by the existing schema and authorization model.

## 5. Authorization/security implications

- Both API routes must call `requirePermission('procurement', 'view')` for GET and `requirePermission('procurement', 'create')` for POST, returning 403 when denied. Client-side visibility is not authorization.
- Use the session-bound `createClient()` from `src/lib/supabase-server.ts`, not a service-role client, so the caller's identity and Phase 5A RLS remain in force.
- Restrict request JSON to the explicitly supported insert properties. In particular, never let a caller choose `created_by`; rely on `auth.uid()` and the INSERT policy check. Do not expose update/delete handlers.
- The PO endpoint must treat supplier lookup/FK behavior and all RLS errors as server-side constraints; do not bypass access checks to populate the supplier selector. The database policies continue to protect table access if a handler check is missed.
- Do not send supplier tax/contact details beyond the authenticated Procurement view path. Return only the fields needed for the register and form, and avoid logging request bodies or sensitive supplier data.
- Keep status creation fixed to `draft` unless an authorized initial-status rule is resolved. Do not infer approval rights or a state machine from the status constraint.

## 6. Tests/validation

For implementation, add tests for:

- Validation allowlists, required fields, nullable optional supplier fields, schema-aligned string limits, UUID supplier references, and rejection of system-owned/unsupported fields.
- GET/POST permission gates for both endpoints, including unauthenticated/unauthorized behavior and the corresponding RLS-backed Supabase call path.
- Successful supplier creation and list retrieval; duplicate supplier code behavior; successful draft PO creation and list retrieval; duplicate PO number, missing/inaccessible supplier, and database error handling.
- UI behavior for view-only versus create-capable permissions, loading/empty/error states, and successful/failed create requests.
- Regression of `src/lib/module-permissions.test.ts` and existing suite/build/lint validation under the repository's established scripts.

No validation commands were run while preparing this plan. No application, migration, or test file was changed.

## 7. Deliberately deferred

Preserve all Phase 5A deferrals until specific repository evidence or an approved requirement resolves them:

- Supplier invoices.
- PO line items and all monetary design, including PO totals.
- Update/delete behavior for suppliers or purchase orders.
- Approval transitions and any other status lifecycle beyond defaulting new POs to draft.
- Procurement audit integration or changes to the accounting audit trigger/function.
- `budget_lines` integration.
- `chart_of_accounts` integration.

Also outside this slice: expenses capture/posting, payment processing, budget consumption, accounting journal generation, supplier deactivation rules, and any new migration or hosted/production data changes.
