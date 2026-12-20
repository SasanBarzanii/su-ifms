# HR Leave Expiry — implementation design

## Status
Design prepared on `dev/hr-leave-expiry-allocation`, based on merged `main` at `c937bfe06e940469fb7e5aba3afa4e60850547b7`. No migration has been created or deployed.

## Why an allocation ledger is required
The current HR leave ledger stores signed balance entries and computes a total by employee, leave type, unit, and date. It does not identify which grant a later leave deduction consumed. A total-balance expiry calculation would therefore expire the wrong units whenever grants have different dates or expiry terms.

## Proposed model
1. Preserve `hr_leave_balance_entries` as the authoritative accounting ledger.
2. Add grant lots for positive balance entries, recording the source ledger entry, employee/type/unit, grant date, original units, effective-dated policy version, and calculated expiry date.
3. Add append-only lot movement/allocation records for leave usage, manual debits, carry-forward reductions, and approved expiry. Derive each lot's remaining units from its grant and movements; do not mutate or delete historical lot records.
4. At cutover, represent each employee/type/unit's positive pre-existing net balance as a clearly identified non-expiring legacy opening lot. Do not retroactively assign an expiry date to balances whose grant provenance is unavailable.
5. Allocate future debits deterministically against available lots, earliest expiry first, then grant date and stable ID. Reject a debit if the allocatable lots cannot support the requested units, even if the aggregate ledger balance appears positive; surface any legacy/unallocated reconciliation discrepancy for review.
6. Create manual expiry batches for a user-selected as-of date. Snapshot eligible lots and remaining units, require a different user to approve, recheck lot balances at approval, and post immutable expiry movements and corresponding negative balance-ledger entries. No automatic scheduler or silent expiry.
7. Keep expiry disabled when its policy fields are blank. Policy values must be configured in an approved, effective-dated HR policy version. Proposed fields are `expiry_method` (`never` or `days_after_credit`) and `expiry_days` (required only for `days_after_credit`). Expiry is based on the credit's effective date; no grace period or other rule is assumed.
8. Add separate create/approve permissions, forced RLS, append-only audit history, idempotency constraints, concurrency locks, and isolated SQL regression tests.

## Important boundaries
- Expiry is a balance movement, not deletion of a credit or a direct update to an employee balance.
- Existing balances remain protected as non-expiring legacy lots until their provenance can be established; no retroactive expiry is inferred.
- Carry-forward credits receive the effective-dated expiry rule applicable to their credit date unless a separately approved carry-forward-specific rule is later introduced.
- A pending expiry batch cannot post if leave usage, adjustments, or other postings have changed the snapshotted lot availability.
- No employee records, policy values, role assignments, or production database changes are part of this design.

## Required verification before merge
- Application secret scan, audit, lint, typecheck, tests, and production build.
- Isolated database migration validation and SQL regression tests covering RLS, maker-checker, policy blanks, date boundaries, FIFO allocation, concurrent debits, legacy opening balances, stale batches, rejection, idempotency, and audit/append-only behavior.
- Review the generated migration and all changed routes/UI before opening a mergeable PR.
