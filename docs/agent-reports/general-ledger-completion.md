# General Ledger — Completion Review

**Repository:** `SasanBarzanii/su-ifms`  
**Branch:** `dev/journal-entries-complete`  
**Reviewed implementation commit:** `7ae54eac28c781e5b15815de40f2264d16eb5b3a`  
**Review date:** 2026-12-18

## Outcome

The General Ledger foundation has been reviewed and its database pagination boundary has been hardened. The module remains read-only and derives its figures from posted journal-entry lines.

## Verified capabilities

- Requires the `accounting.view` permission before the API creates a database client.
- Includes posted journal lines only; drafts, submitted entries, and reversed entries are excluded.
- Supports inclusive start-date and end-date filtering.
- Calculates debit and credit totals in PostgreSQL and returns exact decimal text values.
- Shows account-level debit and credit totals, parent-account context, and a debit/credit tie-out.
- Loads account activity in bounded pages (50 lines in the interface; API permits up to 100).
- Rejects malformed dates, account IDs, and pagination inputs at the API boundary.
- Uses request sequencing to prevent stale asynchronous responses from overwriting newer selections.

## Security and reliability correction

The database RPC `get_general_ledger_activity_page` previously compared pagination parameters using ordinary inequalities. In PostgreSQL, comparisons against NULL evaluate to UNKNOWN, so a direct authenticated RPC caller could bypass the intended bounds with a NULL limit or offset.

The additive migration `20261218110000_general_ledger_rpc_bounds_fix.sql` now explicitly rejects NULL account IDs, limits, and offsets; rejects out-of-range pagination; and rejects reversed date ranges.

The new SQL regression `general_ledger_rpc_bounds_security.sql` verifies those invalid cases are rejected and that the documented upper bounds remain accepted. The disposable database harness now executes this regression on every CI run.

## Scope and accounting-policy limitations

- The ledger reports posted journal-line activity, not an independently certified financial statement.
- Opening balances are intentionally unavailable because historical completeness has not been established. The interface does not invent them.
- The account selector contains accounts with posted activity in the selected date range; accounts with no matching activity are not included in the returned summary.
- The account activity table is paginated; it does not transfer an unbounded journal history to the browser.
- No running balance or net balance is presented. These must not be inferred without an approved opening-balance and historical-completeness basis.

These boundaries are explicit and should remain until the relevant accounting data and policy are established.

## Files changed for this review

- `supabase/migrations/20261218110000_general_ledger_rpc_bounds_fix.sql`
- `supabase/tests/general_ledger_rpc_bounds_security.sql`
- `scripts/disposable-database-check.mjs` (register the new SQL regression)

## Automated verification

GitHub Actions run [#18](https://github.com/SasanBarzanii/su-ifms/actions/runs/50275228508) completed successfully on commit `7ae54eac28c781e5b15815de40f2264d16eb5b3a`.

Both jobs passed:

- **application:** secret scan, dependency audit, lint, type-check, unit tests, and production build.
- **database-migrations:** clean disposable database, full migration ledger validation, SQL regression suite (including the new General Ledger RPC bounds test), concurrency regressions, synthetic migration failure/forward-repair, and cleanup.

## Delivery boundary

All changes are committed to `dev/journal-entries-complete`. The `main` branch and hosted database were not changed. This review does not authorize merging to `main`; wait for the user's approval before starting another module.
