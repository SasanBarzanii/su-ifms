# HR Performance Reviews

## Scope
Adds an employee performance review register with a submit-and-approve workflow within Human Resources.

## Configurable policy
The blank Institutional Configuration template adds:
- `performance_review_types`
- `performance_rating_scales`

Both arrays remain empty until authorized users configure and approve them. Values and optional EN/KU/AR labels are institution-defined. No review types, rating values, criteria, weights, thresholds, formulas, cycles or review schedules are seeded.

## Workflow
- Authorized reviewers submit a review for an employee with explicit period start/end dates.
- Review type and rating must match one exact approved HR policy version that covers the entire review period; that policy version ID is snapshotted on the review.
- The employee must be employed for the entire review period; partial-period reviews are not assumed.
- Review captures an overall configured rating, summary, strengths, development areas, goals and notes.
- A different authorized user approves or rejects the review.
- The creator cannot approve their own review.
- Pending and approved duplicates for the same employee, review type and exact period are blocked under an employee row lock. Rejected reviews remain in history and may be replaced.
- Requests and decisions are append-only, forced-RLS protected and audited.

## Boundaries
- No numeric score conversion, weighted calculations, ranking, automated appraisal cycles, manager hierarchy assumptions or compensation consequences are implemented.
- No employee data or policy values are seeded.
- No production database migration is deployed.
- Attendance & Scheduling and Payroll remain separate and untouched.

## Permissions
- `hr.view_performance_reviews`
- `hr.manage_performance_reviews`
- `hr.approve_performance_reviews`

## Verification
SQL regression checks cover forced RLS, client append-only grants, policy option validation, period coverage, employee row locking, maker-checker approval and permissions. CI must pass application checks and isolated database migrations/regressions before merge.
