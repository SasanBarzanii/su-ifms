# HR Leave Administration — implementation report

## Scope delivered
- Added employee leave request registration and review inside the Human Resources module.
- Added effective-dated policy options for leave types and measurement units, plus a blank entitlement-rules placeholder in the Institutional Configuration template.
- Added approve/reject decisions and request-creator withdrawal for pending requests.
- Added employee/date overlap prevention for pending and approved requests.
- Added English, Kurdish and Arabic UI strings with RTL handling.
- Added distinct permissions for viewing, creating, approving/rejecting and cancelling leave requests.

## Controls
- Leave request categories and measurement units must match approved `hr.options` values effective on the request start date.
- Requests require an active employee and positive requested units; date range is validated.
- Request and decision tables use forced RLS and append-only records.
- Approval/rejection requires a separate approver; a request creator cannot approve or reject their own request.
- Cancellation is limited to the request creator and requires cancellation permission.
- Audit events are recorded for requests and decisions.
- Existing approved HR policy snapshots remain valid when the new optional leave keys are absent.

## Explicit boundaries
- No leave categories, measurement units, entitlements, rates, balances, carry-forward rules, accrual schedules, holidays, working-day calendars or eligibility rules are seeded.
- No entitlement or remaining-balance calculation is active. The requested amount is stored with its configured measurement unit; it is not converted into days or hours.
- Entitlement rules are a blank configuration placeholder pending a separately validated calculation and balance ledger.
- No employee records, permission assignments or production database changes are made by this PR.
- Attendance & Scheduling and Payroll are not part of this change.

## Verification
- Added `supabase/tests/hr_leave_administration.sql` for forced RLS, append-only grants/triggers, permissions, effective policy access and validator coverage.
- Full application and isolated database checks are delegated to the repository CI before merge.
