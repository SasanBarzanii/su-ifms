# Phase 5 Currency and Exchange-Rate Foundation

## Purpose and scope boundary

This is a planning-only proposal for the smallest technical foundation that supports IQD and USD without implementing procurement workflow or monetary calculations. The consolidated business specification is marked **approved for technical planning only**. It is not evidence of final Soran University rate, accounting, rounding, role-assignment, or retention policy.

## 1. Verified repository facts

- `AGENTS.md` requires reading the installed Next.js guide before writing application code. This task makes no code changes; implementation should consult the relevant installed route-handler and server/client-component guides before coding.
- Phase 5A is `supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql`. It defines `suppliers` and `purchase_orders`; `purchase_orders` currently has `po_number`, `supplier_id`, `order_date`, `status`, and `description`, with no currency, amount, line, rate, or total fields. `status` defaults to `draft`.
- Phase 5A enables and forces RLS on both tables, grants authenticated users SELECT and limited-column INSERT, and uses `has_permission('procurement', 'view'/'create')`. It provides no authenticated UPDATE or DELETE grant. The supplier FK is RESTRICT. The historical migration itself must remain unchanged; evolution belongs in a later additive migration.
- The Procurement Register is committed at `b7bf6ae`. `app/api/procurement/purchase-orders/route.ts` gates reads/creates on procurement permissions and rejects client status. `src/lib/procurement-validation.ts` currently validates PO number, supplier UUID, date, and description only. `components/procurement-panel.tsx` presents a draft PO form. Corresponding route, validator, component, and permission tests exist.
- `src/lib/authorization.ts` resolves permission strings and `requirePermission(module, action)` checks exact `module.action` values. `src/lib/module-permissions.ts` separately maps Procurement to `procurement.view` and Expenses & Suppliers to `expenses.view`; there is no Exchange Rates module or rate permission mapping.
- The baseline migration defines a permissions catalog keyed by `(module, action)` and `has_permission()`, but the repository migrations do not seed permission or role-assignment data. Assigning a new permission to an actual role therefore cannot be inferred from migration code.
- `budget_lines` stores `planned_amount numeric(20,2)`, uses forced RLS, column grants, and `budget.view`/`budget.edit`, and explicitly defers budget audit integration. Its account FK points to `chart_of_accounts`. It has no currency field or exchange-rate behavior.
- Accounting monetary columns (`journal_entry_lines.debit` and `credit`) use `numeric(20,2)`. Journal validation contains cent-specific decimal handling and JSON number safeguards; it is not a rate or multi-currency calculation helper. `general-ledger.ts` preserves database numeric strings in its data types and formats posted amounts using journal helpers.
- The baseline `record_accounting_audit()` trigger function writes `module = 'accounting'` for every row it handles. `audit_logs` has immutable update/delete protection and SELECT is gated by `audit.view`. A rate audit must not reuse that function unchanged and mislabel rate events as accounting events.
- Existing plans and reports defer supplier invoices; PO lines and monetary totals; update/delete; approval transitions; procurement audit integration; `budget_lines` and `chart_of_accounts` integration; expenses capture/posting; payment processing; budget consumption; journal generation; and supplier deactivation rules.
- `supabase/config.jsonc` describes a local Supabase development configuration. This plan does not connect to it or to hosted Supabase.

## 2. Approved decisions in the consolidated business specification

The specification explicitly approves these design directions for technical planning:

- IQD is the base/reporting and budget-control currency.
- IQD and USD are the initial transaction currencies; currency codes use ISO three-letter codes, and the data model should permit future currencies without changing every financial table.
- A financial document has one transaction currency across all of its lines.
- IQD has an IQD conversion rate of 1. An approved USD-to-IQD rate snapshot is required before a transaction becomes financially committed.
- A USD document eventually preserves the rate, rate type/source, effective date, and IQD equivalent used at the relevant stage. Later rate changes must not rewrite that history.
- Use PostgreSQL `NUMERIC`/`DECIMAL`, never floating point, for monetary/rate data. Display USD with two decimal places; IQD defaults to whole-dinar display until Finance confirms otherwise. Rate and unit-price precision must avoid premature rounding.
- Rate maintenance is restricted to an authorized Finance/Treasury capability and independently auditable.
- Exact CBI/rate tier, university role mapping, financial commitment gate, final IQD rounding, accounting basis/FX treatment, budget reservation timing, and other enumerated policy values are not approved by this specification.

The research documents inform architecture but are not institutional policy. No external source or current rate lookup was used for this plan.

## 3. Unresolved Soran University institutional policy

Keep these decisions configurable, deferred, or blocking for production use until the appropriate University authority confirms them:

- Which CBI/KRG/bank rate type and source applies to each business stage, including commitments, invoices, and payments; who may designate a rate as approved; and what evidence/source citation is mandatory.
- The exact event at which each transaction becomes financially committed and must lock its FX snapshot. In particular, the relationship between an issued PO and current draft-only PO behavior is not defined in repository code.
- Which Finance/Treasury capability/roles may view and maintain rates, whether rate entry needs a second-person check, and who assigns the permission to real roles. Do not invent named job titles.
- How a previously recorded rate is corrected or superseded, how conflicting rates for the same effective date/source are resolved, and whether a rate can ever be marked inactive. Append-only storage can preserve corrections, but the selection/approval rules are not decided.
- The exact final rounding mode, rounding stage, and any rounding adjustment account. The approved whole-dinar IQD display default is not an approved calculation/rounding rule.
- Rate effective-time timezone/cutoff conventions, weekends/holidays, stale-rate handling, and any validity window.
- Accounting basis, favorable/adverse FX treatment, journal behavior, authoritative chart of accounts, budget commitment timing, year-end treatment, and retention period.

## 4. Assumptions that must not be encoded yet

- Do not select or hard-code a CBI rate tier, bank rate, transaction-specific rate source, or live “current rate” selection rule.
- Do not treat every entered rate as approved for financial use. A stored rate is a source record until an approved source/approval policy exists.
- Do not infer that procurement, accounting, budget, or audit users automatically have Finance/Treasury rate-maintenance authority.
- Do not implement a rate approval workflow, second-person approval, or named-role assignment without institutional decisions.
- Do not equate “IQD displays with no decimals by default” with rounding stored values or calculation outputs to whole dinars.
- Do not create monetary columns, PO line totals, budget effects, a PO status transition, or journal behavior to make the currency field appear operational.
- Do not infer that an FX rate table alone is a valid historical document snapshot. A document must eventually copy the rate metadata and converted value used at its commit stage.

## 5. Recommended smallest safe technical slice

Implement one additive currency/rate foundation migration and a minimal authenticated rate registry surface. Evolve existing PO records only by adding a transaction currency code.

1. Add an extensible `currencies` reference table with ISO-like three-character code as its key and a display name. Seed only IQD and USD in this migration. Use lookup rows rather than a currency enum or table-specific IQD/USD CHECK constraint, so adding a future code does not require redefining each financial table. Do not add minor-unit, rounding, or rate-tier policy fields.
2. Add an append-only, effective-dated `exchange_rates` registry for non-base currency rates expressed explicitly as `rate_to_iqd`. Each row records currency code, positive rate, free-form rate type/source labels, effective date, recorder user, and recorded timestamp. Leave the registry capable of representing source records without selecting one as the University’s operational rate.
3. Add a dedicated exchange-rate audit trigger that records each inserted rate in `audit_logs` with module `exchange_rates`. Do not alter or reuse `record_accounting_audit()` unchanged because it hard-codes module `accounting`. Rate records have no authenticated UPDATE/DELETE path; corrections, if later approved, are additional auditable records rather than silent mutation.
4. Add `purchase_orders.currency_code` referencing `currencies`, `NOT NULL DEFAULT 'IQD'`. This backfills existing rows as IQD while preserving their current status, creator, and other values. The draft PO form/API may allow IQD or USD. Do not require or snapshot a rate on draft creation: the specification requires an approved snapshot before financial commitment, and no commitment transition exists in this repository. A future commitment feature must select and atomically freeze a rate under the then-approved policy.
5. Do not use the rate registry to calculate any amount or change existing PO status behavior in this slice. It is a maintained, auditable source registry only; selection for financial processing remains unavailable until rate policy is approved.

### Minimal representation and numeric precision

- Currency representation: `currencies.currency_code varchar(3)` (uppercase ISO code constraint) referenced by `purchase_orders.currency_code`; the initial catalog contains IQD and USD. Keep catalog addition controlled by a later migration/admin process, not a user-facing arbitrary currency editor.
- Rate representation: `exchange_rates.rate_to_iqd numeric(24,12)` as a **proposed technical capacity**, not a Finance rounding decision. It provides twelve fractional decimal places and a wide integer range for an exchange-rate ratio. Require `rate_to_iqd > 0` and explicitly reject PostgreSQL `NaN`, following the defensive numeric check style in `budget_lines`.
- Store and transmit rates as decimal strings; validate decimal syntax/scale without converting through JavaScript `Number`. Do not reuse cent-only journal-entry validation for rates.
- Do not add monetary amount or IQD-equivalent columns in this slice. Their precision, rounding, and storage scale are not determined here; the existing `numeric(20,2)` accounting/budget columns are evidence of current two-decimal accounting design, not approval for multi-currency unit prices or calculated equivalents.
- IQD does not need a mutable rate row: its base conversion is exactly 1 by the approved specification. The rate registry stores foreign-to-IQD rates, initially USD. Do not add a configured rate tier or “approved” status without policy.

### Effective-dated and append-only design

An effective-dated append-only registry is appropriate. The repository already protects audit records from update/delete, and the consolidated specification requires historical rate evidence and forbids rewriting historical documents. Suggested rate record fields are:

- `id`, `currency_code`, `rate_to_iqd`, `rate_type`, `source`, and `effective_date`;
- `created_by DEFAULT auth.uid()` and `created_at DEFAULT now()`;
- optionally a nullable self-reference such as `supersedes_rate_id` only if implementation can enforce that it references a prior record for the same currency without enabling mutation.

Do not add a mutable `is_current` flag, `valid_to` updates, or a uniqueness rule that prevents later corrections until institutional correction/supersession semantics are approved. The initial UI/API should list source records and append them; it should not resolve or return an operational rate for a transaction. If a correction link is omitted from the first migration, retain all rows and defer correction selection semantics rather than updating a prior row.

`effective_date` is the source-provided calendar date. Timezone/cutoff semantics remain unresolved; do not convert it to an invented local-market timestamp policy.

### Historical snapshot strategy

When a later approved workflow reaches its financially committed gate, store an immutable snapshot on the transaction/document, not only a foreign key to the rate registry. The snapshot should include:

- transaction `currency_code`;
- selected registry row ID for provenance, when applicable;
- copied `rate_to_iqd`, `rate_type`, `source`, and `effective_date`;
- the converted IQD equivalent for the monetary fact being committed (line/document amount as defined by the later design).

Snapshot all values atomically with the commitment transition; after that, later rate entries must not recalculate or rewrite the stored document. Corrections should use a separately approved amendment/reversal process. This slice stores no document amount, rate snapshot, IQD equivalent, or commitment event because PO lines/totals and commitment policy remain out of scope.

### Safe evolution of Phase 5A purchase orders

- Add a **new** migration; never rewrite the Phase 5A migration. Create/seed the currency catalog before adding the PO FK.
- Add `purchase_orders.currency_code` with a database default of `IQD`, `NOT NULL`, and FK to the catalog. Existing records receive IQD without requiring an application data rewrite. Preserve the current `draft` status default and all existing supplier/PO records.
- Update PO validation to allow only catalog-supported initial transaction currencies (IQD/USD) and reject arbitrary strings. The UI defaults to IQD and offers USD. Keep amounts and status outside the payload; no rate is selected for a draft.
- New code must not broaden the Phase 5A update/delete grants or introduce PO monetary columns. Verify the additive migration can be applied to a database containing pre-existing Phase 5A rows and that rollback guidance does not require destructive data loss.

## 6. Authorization, RLS, grants, and audit implications

- Existing `procurement.create` is for procurement record creation; `accounting.edit` is broad accounting access; `budget.edit` is budget-line access. None identifies the specification’s Finance/Treasury rate-maintenance capability. Reusing those permissions would grant the wrong capability. A distinct permission is genuinely required.
- Add capability permissions `exchange_rates.view` and `exchange_rates.manage` to the permission catalog. `manage` is a capability label, not an organizational title. Do not assign either permission to named roles/users in the migration until SU authorizes the role mapping. A rate maintainer should also be able to read rates; implement the read policy as `view OR manage`, or require both permissions consistently in role assignment and tests.
- Add an “Exchange Rates” module mapping that recognizes `exchange_rates.view` and `exchange_rates.manage` so an authorized manager can see the surface. The UI must gate create controls on `exchange_rates.manage`; every API request must independently check the exact permission. No client-side visibility check is a security boundary.
- Use the session-bound `createClient()` and authenticated database role. Do not use service-role credentials in routes. For `exchange_rates`, enable and FORCE RLS; revoke broad privileges; grant authenticated SELECT and column-limited INSERT only. RLS SELECT requires `exchange_rates.view` or `.manage`; INSERT requires `.manage` and `created_by = auth.uid()`. Do not grant authenticated UPDATE, DELETE, TRUNCATE, or ability to set ID/recorder/timestamp fields.
- The currency catalog contains non-sensitive reference data: authenticated SELECT may be allowed with a read-only policy; writes remain migration/owner-controlled. Do not grant anonymous access or client writes.
- The audit trigger should be a dedicated `SECURITY DEFINER` function with an empty/locked `search_path`, minimal privileges, and fixed module/table/action values. It should write insert evidence to immutable `audit_logs`; authenticated users must not write audit rows directly. Audit users continue to read through `audit.view` and the existing audit-log policy. Avoid recording secrets (none belong in rate metadata) and avoid exposing supplier PII.
- Permission definitions may be inserted idempotently into `public.permissions`, but no role assignments should be seeded. Deployment remains fail-closed until an authorized administrator assigns the new capabilities.

## 7. Exact proposed files

Proposed implementation files (none are created or modified by this plan):

- `supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql` — currency catalog and IQD/USD seed; append-only rate table, checks, indexes, grants/RLS/policies; dedicated rate audit function/trigger; idempotent permission definitions; additive PO `currency_code` default/FK.
- `src/lib/exchange-rate-validation.ts` — allowlisted rate input validation using decimal strings and the proposed precision; no rate-tier lookup/selection policy.
- `src/lib/exchange-rate-validation.test.ts` — decimal bounds/scale, positive-only values, rejection of NaN/float ambiguity, code/date/text field validation, and system-field rejection.
- `app/api/exchange-rates/route.ts` — authenticated, permission-gated list and append-only create operations.
- `app/api/exchange-rates/route.test.ts` — view/manage permission checks, insert allowlist, creator metadata, safe errors, and no update/delete surface.
- `src/lib/module-permissions.ts` and `src/lib/module-permissions.test.ts` — add/test Exchange Rates visibility and verify procurement/accounting permissions do not substitute for exchange-rate maintenance.
- `components/exchange-rates-panel.tsx` and `components/exchange-rates-panel.test.tsx` — list recorded source rates and provide a minimal manager-only append form; do not label a row “current/approved” or calculate PO amounts.
- `app/page.tsx` — add the Exchange Rates module panel and pass separate view/manage capabilities.
- `src/lib/procurement-validation.ts` and `src/lib/procurement-validation.test.ts` — validate optional `currency_code` against IQD/USD for the initial catalog-backed PO contract.
- `app/api/procurement/purchase-orders/route.ts` and `app/api/procurement/purchase-orders/route.test.ts` — include currency code in create/list shapes while preserving procurement authorization, draft default, status rejection, and safe errors.
- `components/procurement-panel.tsx` and `components/procurement-panel.test.tsx` — display currency and offer IQD-defaulted IQD/USD selection without amount or rate inputs.

No new PO line, invoice, requisition, budget, chart-of-accounts, journal, payment, or approval files belong in this slice.

## 8. Tests and validation required before implementation is considered complete

### Unit/API/UI tests

- Rate validation accepts exact positive decimal strings through the proposed precision and rejects zero, negative values, excessive scale/precision, exponent notation if not explicitly supported, `NaN`, unsupported/system fields, malformed ISO code, and invalid effective dates. Confirm no conversion through JS floating point.
- Exchange-rate GET is denied without `exchange_rates.view` or `.manage`; rate POST is denied without `.manage`; procurement/accounting permissions alone cannot read/maintain rates. A manager can read and append a rate. Payload cannot supply `id`, `created_by`, `created_at`, audit metadata, or any approval flag.
- Rate list/create responses preserve decimal precision as strings and never identify a selected operational rate. Duplicate/effective-date behavior follows only the deliberately approved schema uniqueness rule; no invented selection policy is tested.
- PO validation accepts IQD/USD, defaults to IQD when omitted, and rejects all other codes. Existing security tests still reject status/creator/system-owned fields. PO insert payload includes currency but no status, amount, rate, or total.
- UI shows exchange-rate read capability and manager-only append controls; no create form for view-only users, no approval/current-rate label, no rate calculation in PO forms, and IQD is the PO form default.
- Regression tests preserve Procurement module access and ensure `procurement.create`, `accounting.edit`, and `expenses.view` do not accidentally grant rate maintenance.

### Migration/database validation

The repository has Vitest tests but no checked-in SQL/pgTAP migration-test convention. Before approving implementation, validate against a **local-only** Supabase/PostgreSQL instance (not hosted):

- Apply all migrations from an empty local database and separately apply the new migration to a local database containing Phase 5A rows.
- Assert existing POs are preserved and receive `currency_code = 'IQD'`; new rows default to IQD; IQD/USD catalog rows exist; unsupported codes and invalid/non-positive/NaN rates fail.
- Verify authenticated role grants and RLS for catalog/rate reads, manager inserts, unauthorized inserts, attempts to spoof recorder fields, and denied update/delete/truncate.
- Verify each permitted rate insert writes an immutable audit-log row with module `exchange_rates`, correct record ID, actor, and rate metadata; verify `audit.view` controls audit-log reading.
- Verify the migration does not modify historical migrations or expand Phase 5A PO update/delete permissions.
- Run focused Vitest tests, full `npm test`, `npm run lint`, `npx next typegen`, `npx tsc --noEmit`, and `npm run build`. The prior implementation report records a production-build/toolchain failure; report its exact outcome if it persists.

Do not test with live CBI values or hosted/production records. Use synthetic local fixtures only.

## 9. Deliberately excluded/deferred work

This slice must not implement:

- Purchase requisitions and requisition lines.
- PO lines and calculated totals.
- Approval workflow/engine or approval thresholds.
- Budget commitments, reservations, release/reversal, or any `budget_lines` integration.
- RFQ/tender workflows or thresholds.
- Receiving/acceptance.
- Supplier invoices, matching, or invoice exchange snapshots.
- Accounting journal posting, FX gain/loss entries, or `chart_of_accounts` integration.
- Payments or payment FX snapshots.
- Tax/withholding logic.
- Supplier bank-account lifecycle.

Also preserve prior Phase 5A/Register deferrals: supplier invoice workflows; PO monetary totals; update/delete of suppliers or POs; approval/status transitions; procurement audit integration; budget and chart-of-accounts integration; expenses capture/posting; accounting journal generation; payment processing; budget consumption; supplier deactivation rules; and retention policy configuration.

Do not encode any of these institutional choices: a specific CBI/bank rate tier; approval or tender thresholds; approver job titles; tax/withholding treatment; final IQD rounding policy; accounting/FX journal treatment; budget reservation timing; or retention periods.

## 10. Stop condition

This document is the complete deliverable for the current planning-only task. No application code, migration, test, permission assignment, hosted Supabase object, production data, deployment, credential, or `main` branch change is authorized by this plan-writing request.
