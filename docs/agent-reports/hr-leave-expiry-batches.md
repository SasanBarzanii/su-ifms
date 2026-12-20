# HR Leave Expiry Batches

## Scope
Adds a manually initiated, independently approved expiry batch for positive leave balances. The existing ledger is aggregate by employee, leave type and measurement unit, so this implementation uses an explicitly configured `total_balance` scope. It does not claim FIFO/FEFO or source-lot allocation.

## Configurable policy
Each entitlement rule may explicitly define:
- `expiry_mode`: `none`, `calendar_days_after_period_end`, or `manual_date`
- `expiry_scope`: `total_balance`
- `expiry_after_calendar_days`: required positive whole number only for fixed-day mode
- `expiry_date`: retained as a blank template field; manual-date values are entered in the approved batch, not embedded in the rule

All fields remain null/unset in the template. No expiry mode, duration, date, leave year or schedule is seeded. If carry-forward mode is explicitly `none`, the total balance is already expired at period close; a separate expiry mode must remain `none` to avoid conflicting rules. `none` disables expiry. Fixed-day mode adds the configured number of calendar days to the period end. Manual-date mode requires an explicit expiry date in the batch.

## Workflow
- HR staff create a batch for a configured leave type/unit and explicit balance period.
- The batch snapshots each eligible employee's positive total balance, employment eligibility fields and the exact approved policy version.
- The policy version must cover the period and expiry date.
- Negative balances are not expired. If a negative balance exists while the approved rule disallows negative balances, batch creation is blocked for review rather than silently changing it.
- A different authorized user approves or rejects the batch.
- Approval rechecks each employee balance under an employee/type/unit lock. If any balance changed, the stale batch is rejected and must be recreated.
- Approved expiry posts one negative immutable ledger entry per batch item, with a unique item reference to prevent duplicate posting.
- Request, snapshot, decision and ledger records are audited and append-only.

## Boundaries
- Expiry is manual; no scheduled job or automatic expiry runs.
- Scope is total balance. Source-level lot allocation, FIFO, LIFO and FEFO are not implemented because the existing ledger does not track entitlement lots.
- No production database migration is deployed.

## Permissions
- `hr.manage_leave_expiry`
- `hr.approve_leave_expiry`

## Verification
SQL regression checks cover forced RLS, no direct client mutation, guarded RPC access, policy options, ledger origin constraints, unique expiry references, and permissions. CI must pass application checks and isolated database migrations/regressions before merge.
