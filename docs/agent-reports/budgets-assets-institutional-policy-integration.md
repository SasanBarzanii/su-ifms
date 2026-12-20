# Budgets & Assets — Institutional Configuration integration

## Scope
Extends the existing Budgets & Assets tab; it does not rebuild the annual allocation register or fixed-asset register. Adds the `assets.options` effective-dated policy to database enforcement and provides blank `budget.options` and `assets.options` templates in Settings & Users → Institutional Configuration.

## Fixed Assets: enforced policy
- Approved asset categories.
- Approved currencies; activation synchronizes currency codes to the shared currency catalogue while retaining old currency rows.
- Approved useful-life month choices (whole months).
- Optional maximum residual-value percentage.
- Optional supporting-document reference requirement.
- New asset creation and category changes are checked against the policy effective on the asset acquisition date.
- Existing asset rows are not rewritten or retroactively validated.
- Asset policy JSON is structurally validated before activation; malformed flags, invalid useful-life values, and residual percentages outside 0–100 are rejected.
- New supporting-document field stores a reference only; file upload/storage is not implemented.
- Policy option labels support English, Kurdish and Arabic.

## Budget Management: configurable policy data, not yet enforced
The `budget.options` template provides blank structures for allocation dimensions, approval thresholds and levels, commitments, transfers, revisions, spending limits and currency rules. The current budget workflow only stores annual account-level planned allocations and has no department/project dimension, currency field, approval workflow, reservation/commitment ledger, or actual-spend integration. These policy structures are editable and versioned, but are not represented as live controls.

## Defaults and preservation
- Arrays start empty; optional requirement and percentage fields start null.
- No official categories, currencies, useful-life values, thresholds, depreciation conventions, or budget rules are seeded.
- Existing budget and fixed-asset records are preserved.
- No role assignments are changed.
- No production migration is deployed.

## Existing functional boundaries retained
- Budget amounts remain exact decimal strings and have no assumed currency.
- Asset depreciation remains a straight-line operational estimate using the existing start-month convention; it is not posted to the General Ledger.
- No depreciation/disposal journal, gain/loss posting, revaluation, impairment, asset transfer, maintenance, purchase-order asset creation, or budget commitment posting is added.
- Capitalization thresholds and depreciation start conventions are configuration placeholders until corresponding workflows/calculations are implemented.

## Regression coverage
- SQL security regression exercises a synthetic approved EUR currency and confirms synchronization to the shared catalogue.
- Rejects missing required document references, unapproved categories/currencies/useful lives, and residual values exceeding the approved percentage.
- Rejects malformed active asset policy and category edits that violate the effective policy.
- Existing fixed-asset depreciation, disposal, audit and permission tests remain in place.
- API tests cover the policy-options endpoint and document-reference handling.

## Deployment
Migration `20261220103000_budgets_assets_policy_configuration.sql` is additive. Apply it only through the normal reviewed migration deployment process after merge and explicit production deployment authorization.
