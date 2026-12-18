# Budgets & Assets Completion Report

**Repository:** `SasanBarzanii/su-ifms`  
**Development branch:** `dev/journal-entries-complete`  
**Module:** Budgets & Assets  
**Scope delivered:** Budget Management and Fixed Asset Register

## Summary

The Budgets & Assets navigation tab now contains working Budget Management and Fixed Asset Register workflows. The implementation builds on the existing `budget_lines` foundation and adds a separately controlled fixed-asset data model. It preserves exact monetary strings at the API boundary and records budget and asset changes in the central audit log.

The new database migrations are:
- `20261218130000_budget_management_controls.sql`
- `20261218140000_fixed_assets_register.sql`

## Budget Management

Implemented:
- Read the existing annual account-level planned allocations.
- Create one planned allocation per financial year and chart-of-accounts account.
- Revise the amount on an existing allocation without changing its account or financial year.
- Restrict selectable accounts to active, postable chart-of-accounts entries through a permission-checked database function.
- Validate financial years, account identifiers, and decimal precision at the API boundary.
- Preserve amounts as decimal strings; no JavaScript floating-point conversion is used.
- Record create and update events in `audit_logs`.
- Keep the existing `budget.view` row-level access policy and `budget.edit` write policy.

Explicit boundaries:
- The current source schema has no budget currency field. The interface therefore discloses that amounts have no recorded currency; it does not assume IQD or convert currencies.
- Current allocations are annual and account-level. Department/project allocations, budget versions, formal submission/approval, budget reservations/commitments, and actual-spend calculations are not represented.
- Expenses & Suppliers records are not treated as accounting actuals or budget commitments. No automatic budget availability is claimed.
- Allocation deletion is not exposed to authenticated clients.

## Fixed Asset Register

Implemented:
- Register assets with a unique asset tag, name, category, serial number, acquisition date, depreciation start date, acquisition cost, residual value, useful life, currency, physical location, and custodian.
- Support the currencies currently present in the currency catalogue (IQD and USD).
- Edit descriptive and custody fields on active assets.
- Calculate monthly straight-line depreciation estimates, accumulated estimates, and net book value in the database using exact numeric arithmetic.
- Use the entered depreciation start date; the start month counts as the first full month. Accumulated depreciation is capped at depreciable cost and stops at the entered useful life. For disposed assets, the estimate stops at the disposal month.
- Record disposal date, proceeds, and a mandatory reason through a row-locked database function.
- Preserve asset records; no direct delete or direct status update is granted to authenticated clients.
- Record asset creation, edits, and disposal in `audit_logs`.
- Expose per-asset audit history only when both `assets.view_audit` and `audit.view` are present.

Explicit boundaries:
- Depreciation is an operational straight-line estimate, not a posted accounting expense. The University’s applicable depreciation policy must be confirmed before using these estimates for statutory reporting or journal posting.
- No automatic depreciation journal, disposal journal, gain/loss calculation, revaluation, impairment, component accounting, transfers, maintenance workflow, or supporting-document upload is implemented.
- The current Procurement schema has no purchase-order line items or goods-receipt matching, so assets are not automatically created from purchase orders or supplier invoices.
- Asset categories, locations, and custodians are recorded as entered text; no approved category, location, or employee master catalogue currently exists.

## Security and authorization

New permission codes are inserted by the migrations:
- Budget: `budget.view`, `budget.edit`
- Assets: `assets.view`, `assets.create`, `assets.edit`, `assets.dispose`, `assets.view_audit`

The fixed-assets table has enabled and forced RLS. Asset creation, editing, viewing, and disposal are separately permission-gated. Disposal is performed through a row-locked database function; clients cannot directly delete assets or update the status/disposal fields.

No existing role assignments or user assignments were changed. The new permission codes are available for later role-matrix configuration; this delivery does not silently grant them to existing roles.

## Automated verification

The successful GitHub Actions run for the implementation commit reported:
- Secret scan passed.
- Dependency audit: zero vulnerabilities.
- ESLint passed.
- TypeScript typecheck passed.
- Vitest: 42 test files and 374 tests passed.
- Production build passed.
- Disposable PostgreSQL 17 database created from an empty state.
- All 19 migrations applied in order.
- Budget Management SQL security regression passed.
- Fixed Assets SQL security regression passed.
- Existing accounting, chart-of-accounts, General Ledger, reports, procurement, expenses, and concurrency regressions passed.
- Synthetic failed-migration forward-repair check passed.
- Disposable database cleanup passed.

No manual user testing was requested or performed.

## Environment boundaries

- Changes were committed only to `dev/journal-entries-complete`.
- `main` was not modified or merged.
- The connected Supabase project **Soran University** (`qnlikwjxhwedebyjvncl`) is being used as the development database, as authorized by the user. Both new migrations were applied there and verified in migration history.
- The future production database was not touched.
- No test asset or budget records were inserted into the hosted development database as part of migration deployment.
