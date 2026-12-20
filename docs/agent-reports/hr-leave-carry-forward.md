# HR Leave Carry-Forward

## Scope
Adds a manually initiated, maker-checker carry-forward batch to Leave Administration. It uses only an approved, effective-dated entitlement rule and does not run automatically.

## Policy configuration
Each entitlement rule may explicitly configure:
- `carry_forward_mode`: `none`, `all`, `capped`, or `percentage`
- `carry_forward_scope: "total_balance"`
- `carry_forward_limit` when mode is `capped`
- `carry_forward_percentage` when mode is `percentage`
- `eligibility_basis: "batch_date"` plus configured employment type/status eligibility arrays
- optional `maximum_balance` and `minimum_service_calendar_days`

No carry-forward behavior is enabled when the mode is blank. For a configured `none` mode, positive balance is explicitly expired to zero at the approved period close using an audited ledger adjustment. This is the configured no-carry-forward outcome, not an automatic scheduled expiry process. `all` retains the positive balance, `capped` retains up to the configured unit limit, and `percentage` retains the configured percentage. Negative balances are preserved only when the approved entitlement rule explicitly allows negative balances. If the rule disallows negative balances, batch creation is blocked until the negative balance is resolved; the workflow does not silently forgive or transfer it. The optional maximum balance is applied after the carry-forward mode.

The period start and end are entered explicitly. The policy version must cover the entire period. Scope is explicitly limited to the employee's total balance because the current ledger does not maintain separate leave-year balance buckets. A separate scheduled or date-triggered expiry engine is not implemented by this change; the explicit `none` carry-forward mode performs only the approved period-close expiry described above.

## Workflow and controls
- An authorized HR user creates a batch for a leave type, measurement unit and explicit leave-year period.
- Eligible employees are selected using current recorded employment type/status at batch creation. These attributes and appointment/separation dates are snapshotted.
- The batch records each employee's opening balance, target carry-forward amount and adjustment delta.
- A different authorized user approves or rejects it.
- Approval rechecks every employee's opening balance. If any balance changed after batch creation, approval fails; reject the stale batch and create a fresh one.
- Approved nonzero adjustments post to the immutable balance ledger with an idempotent batch-item reference.
- Pending or already-approved batches for the same policy version and period prevent duplicate creation/approval. Rejected batches may be replaced.
- Forced RLS, no direct client writes, append-only snapshots/decisions and audit events protect the workflow.
- No employee data, policy values or production database migrations are seeded/deployed.

## Permissions
- `hr.manage_leave_carry_forward`
- `hr.approve_leave_carry_forward`

## Verification
CI validates the application and runs isolated database migrations and SQL regression tests for forced RLS, restricted writes, guarded RPCs, posting triggers, idempotency and policy validation.
