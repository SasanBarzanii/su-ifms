# Attendance Financial Impact Periods

## Purpose
The period summary consolidates approved daily Attendance calculations and their independently approved financial impacts into one append-only employee/pay-period result. Period start and end dates are entered explicitly; no payroll calendar or period boundaries are assumed.

## Completeness and safeguards
- Every scheduled work date within the employee's employment period must have a latest approved daily Attendance calculation.
- Missing daily calculations, unresolved schedules, unapproved calculations, missing financial policies, incomplete monetary values, unapproved daily impacts or mixed currencies prevent a final total.
- Missing attendance data is never converted into an absence or a zero-value financial adjustment.
- Scheduled holiday and approved-leave exemptions must be represented by an approved daily Attendance calculation using the configured calendar/leave rules; the period aggregator does not infer exemptions or absences itself.
- Only approved daily financial impacts for the selected latest approved daily calculation runs are included.
- The total is produced only when every expected event impact is calculated and independently approved and all impacts use one currency.
- Different currencies are not added together. Explicit currency conversion is outside this feature.
- A period is versioned and supersedes the prior version. Overlapping, differently bounded periods for the same employee are rejected.
- A calculated period requires a different user with the period-approval permission. Period summaries and decisions are append-only and audited.

## Rounding
Each configured event rule must specify its own rounding scale and rounding method. Supported methods are half-up, truncate, ceiling and floor. The values are not seeded. Rounding is applied to the daily proposed impact before period aggregation. Each immutable impact breakdown retains the original unrounded amount, selected scale and method, and final rounded amount.

## Historical employees
Schedule and operating-mode resolution for historical dates remains available for archived employees when the date falls within the recorded employment dates. Current employee options and historical records remain separate.

## Payroll boundary
The period summary is an auditable proposed impact only. It does not change salary, create Payroll records, or post accounting journals. A future Payroll handoff must use only the latest approved period version and must preserve source calculation, impact and policy references.

## Access control
All financial workflow writes require the Attendance view permission in addition to the action-specific permission. Operations that create or decide employee classifications, additional employee events, or financial impacts also require HR employee view access. The same requirements are enforced in the API, row-level policies and database triggers; action permissions alone do not bypass the visibility boundary.
