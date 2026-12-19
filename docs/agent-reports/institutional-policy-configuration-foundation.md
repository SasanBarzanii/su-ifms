# Institutional Policy Configuration Foundation

**Module:** Settings & Users — Institutional configuration  
**Branch:** `dev/institutional-policy-configuration-foundation`

## Delivered foundation

- Added an institutional policy registry with category, stable setting key, display label, description, typed text value, effective dates, version, status, creator, approver, timestamp and approval reference.
- Policy values are not seeded. A draft may remain blank until an authorized user enters the value.
- Added separate permissions to view, create drafts and approve/activate versions.
- Draft creation and activation are database-controlled RPC operations. The draft creator cannot approve their own change.
- Activation requires a non-empty value, effective start date and approval reference.
- A newly approved version supersedes the prior active version for the same setting key while retaining the prior version record.
- Configuration creation and approval are written to the central audit log.
- Added an EN/KU/AR interface inside Settings & Users for drafting, approval, active values and version history.

## Important integration boundary

This is the shared configuration foundation. Student Grants & Financial Assistance is the first module integration, using the `student_grants.options` key for institution-defined lists and payer rules. Other modules will be connected one at a time so existing financial records remain intact and no new default policy is silently applied. Existing records are not rewritten by the integration migration.

## Operational boundary

The migration adds permission codes but does not assign them to existing roles, deploy to the hosted database, or seed institutional policy values. The production and hosted database environments are unchanged by this source-only change.

## Verification status

Automated checks are expected through the repository GitHub Actions workflow on the pull request. No manual user testing was performed.
