# Attendance Register & Corrections — implementation report

## Scope delivered
- Added a daily Attendance register separate from Human Resources and Payroll.
- Added manual status entry against approved Attendance policy options.
- Added optional schedule-assignment linkage and timestamped sessions.
- Added independent record approval/rejection when the approved policy requires it.
- Added append-only correction requests and independent decisions; the effective view projects the latest approved correction without modifying the original record.
- Added employee directory access guarded by both Attendance view and HR employee-register view permissions.
- Added English, Kurdish and Arabic register, approval and correction UI.

## Configurable policy requirements
- `manual_attendance_allowed` must be explicitly true before manual records can be entered.
- `attendance_approval_required` must be explicitly true or false; null/unset blocks recording.
- `attendance_statuses` must contain the selected status. A status may optionally define `session_requirement` as `required`, `forbidden` or `optional`.
- Multiple sessions require `allow_split_shifts` to be explicitly true.
- A next-day check-out requires `allow_overnight_shifts` to be explicitly true and the assigned schedule's weekday pattern to contain an overnight shift.
- Sessions use ISO timestamps with explicit timezone offsets and are interpreted in the assigned schedule's configured time zone.
- No absence, lateness, early departure, overtime, payable hours, rounding, break deductions or salary impact is calculated.

## Controls
- Employee employment-period and approved schedule-assignment dates are checked by the database.
- Daily record attempts are serialized by locking the employee row. A pending or effective record blocks duplicates; rejected records may be replaced with a new immutable version.
- Record creators cannot approve their own records. Correction requesters cannot approve their own corrections.
- Corrections preserve the original record and decision history. The effective view uses invoker security and returns only records that do not require approval or have been approved.
- Register, decision and correction tables use forced RLS, restricted grants, append-only triggers and dedicated `attendance` audit events.
- Employee directory access requires both `attendance.view` and `hr.view`; recording requires both `attendance.record` and `hr.view`.

## Explicit exclusions
- Holiday and non-working-day calendars are not included in this delivery slice.
- No automatic absence generation or scheduled attendance processing.
- No biometric/GPS/device capture, external integrations, payroll export, salary calculation, deductions or journal posting.
- No employee records, attendance entries or policy values are seeded.
- No production database migration is deployed.

## Verification
- CI application checks and isolated database migration/security regression tests must pass before merge.
- The SQL regression suite checks forced RLS, append-only grants, validation triggers, maker-checker controls, invoker-secured effective view, dedicated Attendance auditing and RPC grants.