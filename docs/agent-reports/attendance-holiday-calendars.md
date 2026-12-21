# Attendance Holiday Calendars — implementation report

## Scope delivered
- Added versioned, effective-dated holiday calendars with multilingual names.
- Added explicit holiday entries with institution-configured holiday types and date ranges.
- Added effective-dated employee-to-calendar assignments.
- Added independent maker-checker approval for calendars, holiday entries and employee assignments.
- Added multilingual English, Kurdish and Arabic administration UI.

## Configurable policy
- `holiday_types` must contain the selected holiday type.
- `allow_overlapping_holidays` must be explicitly true or false before a holiday entry can be approved.
- `allow_overlapping_calendar_assignments` must be explicitly true or false before an employee calendar assignment can be approved.
- Null/unset overlap settings do not silently permit or prohibit overlaps; approval is blocked until an authorized policy version defines the setting.
- Each calendar must be covered by one approved effective-dated Attendance policy version. Entries inherit that exact calendar policy version.

## Controls
- Calendar versions are immutable and carry the approved policy version.
- Holiday entries must fall within their calendar's effective period and use a configured holiday type.
- Employee assignments must fall within both the calendar period and the employee's recorded employment period.
- Overlap approvals serialize on the calendar or employee record before checking other approved entries/assignments.
- Creators cannot approve their own calendars, holiday entries or assignments.
- Forced RLS, restricted client grants, append-only history, audit events categorized under `attendance` and an invoker-secured approved-holidays view are enforced.
- Employee calendar assignment and approval require HR employee-register view permission.

## Explicit exclusions
- No public, national, religious, academic or University holiday dates are seeded.
- No recurring holiday generation, external calendar imports or automatic absence/attendance status changes.
- No payroll, overtime, salary or journal calculations.
- No employee data or policy values are seeded.
- No production database migration is deployed.

## Verification
- CI application checks and isolated database migration/security regression tests must pass before merge.
- SQL regression checks cover forced RLS, append-only grants, policy overlap settings, maker-checker approval, employee/calendar date boundaries, serialized overlap checks, dedicated audit triggers and invoker-secured approved-holidays view.
