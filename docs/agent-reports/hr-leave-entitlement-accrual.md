# HR Leave Entitlement Accrual

## Scope
This change adds a controlled, manually initiated accrual-batch workflow to Human Resources Leave Administration. It is not a scheduled job and it does not seed or assume institutional entitlement amounts.

## Configuration
Each applicable entry in `hr.options.leave_entitlement_rules` must retain its leave type, measurement unit and explicit balance capability flags. To enable fixed accrual, the approved rule must additionally define:
- `accrual_method: "fixed_per_period"`
- `accrual_frequency: "monthly" | "quarterly" | "annually" | "custom"`
- `accrual_amount_per_period` as a positive amount
- nonempty `eligible_employment_types` and `eligible_employment_statuses` arrays
- `prorate_partial_periods` as an explicit boolean and `proration_basis` as `calendar_days` when true or `not_applicable` when false
- `eligibility_basis: "batch_date"`; current employment type/status and appointment/separation dates are snapshotted on every batch item
- optional `minimum_service_calendar_days` and `maximum_balance`; both remain unset unless established

The batch-date eligibility basis is explicit because the current employee record stores current employment type/status rather than a complete historical status timeline. The approved eligibility lists must match configured employment option values. The calculation snapshots employment type, employment status, appointment date and separation date for each included employee. A batch is only created when one approved HR policy version covers the entire requested period.

Monthly and quarterly periods must match calendar-month and calendar-quarter boundaries. Fiscal periods, annual periods and any institution-specific cycle use custom frequency with explicit start and end dates; the system does not assume a January-to-December fiscal year. Partial-period amounts are prorated by eligible calendar days only when the approved rule explicitly enables proration and selects `proration_basis: "calendar_days"`. The service threshold is explicitly measured in calendar days. Otherwise an employee must be eligible for the full period.

## Workflow and controls
- An authorized HR user manually creates a batch for a configured leave type, unit and period.
- The server calculates eligible employee rows using the approved rule and current recorded employment type/status.
- Batch and employee snapshot rows are immutable and audited.
- A different authorized approver approves or rejects the batch.
- Approval posts positive entitlement-accrual ledger entries, with a unique accrual-item reference to prevent duplicate posting.
- An optional configured maximum balance is checked at calculation and rechecked at approval.
- No scheduled accrual, carry-forward, expiry, automatic proration default, or unconfigured eligibility is activated.
- No production database migration is deployed by this change.

## Permissions
- `hr.manage_leave_accruals`
- `hr.approve_leave_accruals`

## Verification
CI runs the application checks and isolated Supabase migration/SQL regression tests. The regression test verifies forced RLS, restricted direct writes, posting trigger presence, idempotency, configured rule fields and permission registration.
