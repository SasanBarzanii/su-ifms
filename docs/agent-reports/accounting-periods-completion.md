# Accounting Periods — Completion Review

**Repository:** `SasanBarzanii/su-ifms`  
**Branch:** `dev/journal-entries-complete`  
**Review date:** 2026-12-18  
**Scope:** Accounting Periods register, creation, close, lock, reopen, and audit-history access.

## Outcome

The Accounting Periods module has been reviewed and hardened within its existing accounting-policy boundary. No new database migration was required: the existing PostgreSQL transition function, lifecycle trigger, overlap exclusion constraint, audit trigger, and authorization controls already provide the core persistence safeguards.

## Verified capabilities

- Lists accounting periods across open, closed, and locked states.
- Creates monthly, quarterly, and annual periods using an explicit field allowlist; new periods start open.
- Rejects invalid dates, reversed date ranges, unsupported period types, duplicate period identity, and overlapping inclusive date ranges.
- Closes an open period only with `accounting.close_period`; pending draft or submitted journals prevent closure.
- Locks a closed period only with `accounting.close_period`.
- Reopens a closed or locked period only with `accounting.reopen_period` and a mandatory recorded reason.
- Uses a row-locked database transition RPC and database lifecycle trigger to enforce valid state transitions and database-managed actor/time metadata.
- Provides scoped audit history only to users with both accounting-period view access and `audit.view`; the API returns only the approved action, description, and timestamp fields.
- Uses request-version tracking to prevent stale list responses from overwriting newer transitions or period creation.

## Corrections made

### Reopen action visibility

The register previously used one conditional branch for the audit-history cell. When a user had both `audit.view` and `accounting.reopen_period`, the audit-history branch hid the reopen control. The reopen action is now rendered independently in the Period Actions column, so both controls remain available when both permissions are present.

### Transition concurrency and feedback

- Added an explicit reopening progress state.
- Prevented close, lock, and reopen actions from running concurrently in the UI.
- Displays `Reopening...` while the request is active and retains safe success/error feedback.
- Added UI regression coverage for reopen visibility with and without audit-history permission and for reopening progress.

### Period creation input boundaries

- Period names are now limited to the database column's 100-character maximum.
- Financial years must be whole numbers in the supported positive 1–9999 range.
- Added API regression cases for fractional, zero, out-of-range years, and overlong names.

## Database and accounting boundaries preserved

- The inclusive date-range exclusion constraint prevents overlapping accounting periods.
- The transition RPC locks the target period row before changing state.
- Closing remains blocked while draft or submitted journals are assigned to the period.
- A period cannot be reopened without a nonblank reason; the reason is retained in `status_reason`.
- The original posted journals and accounting history are not rewritten by period transitions.
- No opening balance, posting policy, financial-year calendar convention, or institutional accounting policy has been inferred or changed.
- No hosted database or production configuration was accessed or modified.

## Files changed

- `components/accounting-periods-panel.tsx`
- `components/accounting-periods-panel.test.tsx`
- `app/api/accounting/periods/route.ts`
- `app/api/accounting/periods/route.test.ts`

## Automated verification

The repository CI workflow runs the application checks (secret scan, dependency audit, ESLint, TypeScript, Vitest, and production build) and the isolated disposable PostgreSQL migration/security/concurrency suite. The final CI run for the report commit is linked in the delivery message.

## Delivery boundary

All changes are committed to `dev/journal-entries-complete`. The `main` branch and hosted database were not changed. Accounting Periods is delivered as a bounded repository implementation review; this is not institutional accounting-policy approval or production release authorization.
