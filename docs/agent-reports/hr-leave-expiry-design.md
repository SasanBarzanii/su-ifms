# HR Leave Expiry — implementation report

## Current delivery
Implementation is in PR #34 on `dev/hr-leave-expiry-allocation-v2`. It has not been merged or deployed. CI is running against the latest commits.

## Implemented
- Added grant lots linked to positive leave-balance ledger entries.
- Added append-only lot movement records for debit and expiry allocation.
- Existing net positive balances are represented as non-expiring legacy opening lots; no original grant dates are invented.
- Future positive credits create expiry lots only when the approved effective-dated HR entitlement rule explicitly sets `expiry_method: "days_after_credit"`, a whole-number `expiry_days`, and an explicit `allocation_method`.
- Expiry method may be `never`, or remain blank/unset. Expiry days without an explicit method are rejected.
- A grant's expiry date is calculated from its effective credit date and the approved rule version applicable to that credit.
- Debit allocation is explicitly configurable as `earliest_expiry`, `oldest_credit` or `newest_credit`; the policy has no default. Legacy opening lots remain non-expiring and are considered after dated grant lots. If expiring lots exist but the effective policy has no allocation method, debit posting is blocked until the method is configured. When all remaining lots are non-expiring, chronological grant-date allocation is used only to keep the ledger reconciled; it does not choose among expiry lots or establish a policy default.
- When a policy permits negative balances, excess debits remain reflected in the authoritative balance ledger; subsequent credits first offset the negative amount before creating an expirable lot.
- Manual expiry batches are created for a date no later than today. They snapshot eligible grant lots and available units.
- Approval requires a different user from the batch creator, checks for changed or newly eligible lots, locks grant lots during posting, and creates negative ledger entries tied to the exact expiry item.
- Rejected batches can be replaced; pending or approved duplicates for the same leave type, unit and date are blocked.
- Added separate manage/approve permissions, forced RLS, append-only history, audit triggers and guarded RPCs.
- Added expiry APIs and EN/KU/AR controls to Leave Balances.
- Added blank expiry fields to the HR policy template.

## Important boundaries
- No automated expiry scheduler or silent posting exists. An authorized user creates the batch and a separate approver approves it.
- Existing legacy opening balances do not expire because their grant dates are unknown.
- Already-created grant expiry dates remain attached to their original policy version. Changing the current rule to `never` stops future lots from expiring but does not erase prior grant expiry dates.
- Expiry is a ledger movement, not deletion or mutation of historic credits.
- This PR does not implement per-year carry-forward allocation. Carry-forward remains total-balance scope as documented in its own workflow.
- No employee data, policy values, role assignments or production database migrations have been seeded or deployed.

## Verification
- Application CI: secret scan, npm audit, lint, typecheck, tests and production build.
- Database CI: isolated Supabase migration validation and SQL regression assertions for RLS, permissions, immutable records, guarded RPCs, idempotency, configurable allocation method, legacy-balance exclusion and stale-batch checks.
- Merge only after both jobs pass on the latest PR head.
