# HR Leave Entitlement Rules and Balance Ledger

## Scope
- Adds an immutable employee leave balance ledger with effective dates and references to the exact approved institutional policy version.
- Adds maker-checker balance adjustment requests. Approved credits/debits post to the ledger; rejected adjustments remain in history without affecting balances.
- Approved leave requests post one usage debit to the ledger. A unique request reference prevents duplicate posting.
- All entries are audited. Corrections are new compensating adjustments; prior entries cannot be edited or deleted.

## Policy contract
Each configured `leave_entitlement_rules` array item must include:
- `value`: a nonblank descriptive value (required by the shared HR option validator).
- `leave_type` and `measurement_unit`: exact values from the approved HR option lists.
- `allow_manual_adjustments`, `allow_leave_deduction`, `allow_negative_balance`: explicit booleans.

Missing or false flags disable the corresponding operation. No default entitlement amount, accrual schedule, carry-forward, expiry, pro-rata, calendar, working-day or conversion rule is assumed. This ledger records explicitly authorized credits/debits only; it does not invent periodic accruals.

## Controls
- Forced RLS on ledger, adjustment and decision tables.
- No direct client insert/update/delete access to ledger entries.
- Adjustment creator cannot approve their own adjustment.
- A manual adjustment requires an effective approved policy rule with manual adjustments enabled.
- Leave usage requires an effective approved rule with leave deduction enabled; balance cannot become negative unless the rule explicitly permits it.
- Policy version is stored on every ledger entry.
- No production database migration or employee/policy data seeding.
