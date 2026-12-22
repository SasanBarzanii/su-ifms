# Fixed Assets — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `5b5a4baae71c33e220fe464500eedd4f9a12360a`  
Scope: Fixed Asset Register only. Budget Management is explicitly out of scope.

## Executive finding

The Fixed Asset Register is a permission-controlled, auditable asset register with effective-dated enforcement for approved categories, currencies, useful-life options, optional residual-value ceilings, and optional supporting-document references. It calculates straight-line depreciation estimates using exact database numeric arithmetic and supports controlled disposal.

It is not yet a complete institutional fixed-asset accounting or lifecycle system. Capitalization thresholds and depreciation-start conventions are present only as blank policy-template fields. They do not affect registration or depreciation. The current depreciation convention is fixed in code: straight-line, with the entered start month counted as the first full month. No depreciation or disposal journals are posted.

No institutional thresholds, useful-life values, depreciation conventions, or accounting treatments are inferred in this review.

## Verified current behavior

### 1. Register and controls

The register records:
- Unique asset tag and name.
- Category and optional description/serial number.
- Acquisition date and entered depreciation start date.
- Acquisition cost, residual value, useful life in months and currency.
- Text location and text custodian name.
- Optional supporting-document reference.
- Active/disposed status and disposal date, proceeds and mandatory reason.

The database enforces positive acquisition cost, residual value not exceeding cost, valid dates, useful-life bounds, unique tags, and complete disposal fields. Authenticated users cannot directly delete assets or update status/disposal fields. Disposal uses a permission-checked, row-locked database function. Changes are audited.

### 2. Institutional policy controls already enforced

The effective-dated `assets.options` policy is resolved using the asset acquisition date. New asset registration and category changes are checked against:
- Approved category options.
- Approved currency options.
- Approved whole-month useful-life options.
- Optional `residual_value_max_percent` when configured.
- Optional `require_supporting_document` requirement.

The active policy is structurally validated before activation for required arrays, category values, whole-month useful-life values, residual percentage range, and boolean/null supporting-document flag. Currency option entries are separately validated while synchronizing approved currency codes to the shared currency catalogue.

Existing asset records are not retroactively rewritten or revalidated when a later policy version is activated. Supporting-document enforcement currently validates a reference string only; it does not upload or retain a file.

### 3. Depreciation behavior

The database calculates straight-line monthly, accumulated and net-book-value estimates. It uses exact numeric arithmetic and caps accumulated depreciation at depreciable cost and useful life. For disposed assets, the estimate stops at the disposal month.

The convention is not policy-driven:
- The start month is counted as the first full month.
- The method is straight-line.
- The entered useful life is applied as the complete life.
- The monthly amount is rounded to two decimal places before accumulation.

These are current software behaviors, not confirmation that the University has approved them for accounting or statutory reporting. The UI correctly labels the result as an estimate and states that it is not posted to the General Ledger.

### 4. Configuration that is not operational

The Fixed Assets configuration template contains:
- `capitalization_thresholds`
- `depreciation_start_conventions`

Both are blank placeholders. The current register does not consume them.

Consequences:
- No configured threshold determines whether an acquisition should be capitalized, expensed, grouped, or treated in another institutionally defined way.
- No policy selects the depreciation start convention; the current start-month behavior is hardcoded.
- No configurable depreciation methods, rate tables, component rules, or method changes are applied.
- No approval routing is driven by acquisition value, asset category, currency, funding source or organizational scope.
- No revaluation, impairment, transfer, maintenance, physical verification, insurance, warranty or disposal gain/loss calculation is implemented.
- No depreciation, acquisition or disposal journal is posted.
- Assets are not automatically created from procurement orders, receiving or supplier invoices.
- Custodian and location are free text, not linked to the HR employee register or an organizational/location master.

## Policy provenance gap

The asset row stores the selected category, currency, useful life, residual value and supporting-document reference, but does not store the exact institutional policy-setting ID/version or an immutable policy snapshot used when the asset was registered.

The effective date and retained policy history may help reconstruct the intended version, but the asset record itself lacks direct immutable evidence of the exact policy version applied. This is a safe engineering gap to close without inventing policy values.

## Safe next engineering slices

1. Add immutable asset policy provenance at creation: exact approved `assets.options` setting ID, version, effective dates and a snapshot/reference of the fields used.
2. Preserve existing asset records as explicitly legacy/unlinked; do not backfill guessed policy provenance.
3. Prevent policy-provenance fields from being altered after insertion.
4. Add disposable-database regressions proving effective-date version selection, policy snapshot preservation after a later version is activated, and rejection of unauthorized provenance mutation.
5. Keep the existing effective-dated category/currency/useful-life/residual/document checks unchanged.
6. Separately, define a typed policy contract for capitalization thresholds and depreciation conventions only when their institutional meaning is established. Until then, retain the blank template fields and do not apply assumptions.

## Decisions and workflow capabilities still required

The following must remain unset until an authorized institutional policy and its semantics are defined:
- Capitalization threshold basis, currency, asset grouping, category/scope, effective-date treatment and treatment below threshold.
- Depreciation method, start convention, frequency, rounding, residual treatment, useful-life changes, partial-period treatment and disposal-month treatment.
- Asset recognition and approval authority, including thresholds, organizational/fund scope and delegation.
- Asset ownership/custody model, employee identity linkage, locations, transfers and custody history.
- Acquisition evidence, procurement/receiving/invoice matching, and asset creation from completed acquisition events.
- Impairment, revaluation, component accounting, maintenance, verification, insurance/warranty and disposal gain/loss accounting.
- Journal posting rules, accounting-period controls, and any required approvals before posting.

These are not reasons to omit the configuration capabilities. Once their meanings are established, the system should support authorized configuration and apply the approved versions to operational workflows. A workflow that depends on an unset rule must clearly indicate that it needs configuration/review rather than silently applying a default.

## Evidence inspected

- `supabase/migrations/20261218140000_fixed_assets_register.sql`
- `supabase/migrations/20261220103000_budgets_assets_policy_configuration.sql`
- `supabase/tests/fixed_assets_security.sql`
- `app/api/assets/route.ts`
- `app/api/assets/policy-options/route.ts`
- `app/api/assets/[id]/dispose/route.ts`
- `app/api/assets/[id]/audit-history/route.ts`
- `app/api/assets/route.test.ts`
- `components/fixed-assets-panel.tsx`
- `components/fixed-assets-panel.test.tsx`
- `components/institutional-policy-settings-panel.tsx`
- `docs/agent-reports/budgets-assets-institutional-policy-integration.md`

## Boundaries

- No capitalization, depreciation, valuation, approval or accounting-policy values were invented or seeded.
- No asset or budget records were modified.
- No Budget Management changes.
- No production migration or deployment is performed or authorized by this review.
