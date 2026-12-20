# HR Employee Separation & Exit

## Scope
Adds a controlled, append-only employee separation request and independent decision workflow within Human Resources. Attendance & Scheduling and Payroll remain separate and are not changed by this feature.

## Configurable policy
The blank HR Institutional Configuration template adds:
- `separation_types`
- `separation_reasons`

Both are optional arrays until an authorized user configures and approves them. Each option uses the existing multilingual option structure. The resulting employment status must be selected from the approved `employment_statuses` options effective on the proposed separation date. No separation categories, reasons, legal notice periods, dates, or final status values are seeded.

## Workflow
- Authorized HR staff create a request for an active employee who has no recorded separation date.
- Request captures configured separation type/reason, optional notice date, proposed separation date, resulting employment status, and notes.
- The request creator cannot approve or reject their own request.
- A separate approver may approve or reject once.
- Approval writes the approved separation date and configured employment status to the employee register in the same transaction as the decision. The database blocks direct separation-date edits; normal employee create/edit APIs cannot set or clear that date.
- Rejected requests remain in history; a new request can be created after rejection.
- Pending or approved duplicate requests are blocked under an employee row lock.
- All request and decision records are append-only, forced-RLS protected and audited.

## Boundaries
- No automatic payroll final settlement, benefits calculation, attendance closure, asset clearance, legal notice calculation, or document upload is performed.
- No employee record is physically deleted or automatically archived.
- Approval changes only the employee's effective separation date and configured employment status.
- No production database migration is deployed by this change.

## Permissions
- `hr.view_separations`
- `hr.manage_separations`
- `hr.approve_separations`

## Verification
SQL regression checks cover forced RLS, client append-only grants, workflow triggers, policy-option validation, employee update behavior, and permissions. Application checks and isolated migration/regression CI must pass before merge.
