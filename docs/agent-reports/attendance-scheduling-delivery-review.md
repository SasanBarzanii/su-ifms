# Attendance & Scheduling — Delivery Review

## Repository baseline
- Delivery baseline: `main` after merge of PR #50.
- Main commit: `103c23c03e824a456fcb403d8a4926130edd0bd3`.
- Post-merge GitHub CI: application and isolated database migration/regression jobs both succeeded.
- No production database migration was applied.

## Implemented scope

### Workforce and access
- Attendance & Scheduling is a separate module from Human Resources and Payroll.
- The module is exposed as its own navigation entry and requires `attendance.view`; protected workflows additionally require the specific Attendance permissions and HR visibility.
- Employee choices are sourced from the HR employee register, not from an academic-only list or hard-coded job categories.

### Scheduling and assignments
- Effective-dated schedule templates with approval and historical preservation.
- Individual employee assignments.
- Selected group and department shared assignments, approved group membership, and preview of affected employees.
- Resolution precedence: individual employee, selected group, department. A missing or ambiguous assignment is not silently resolved.
- Individual assignments remain possible as exceptions to shared assignments.
- Future-effective changes and assignment history are retained.

### Attendance operations
- Manual attendance register, review, decisions and append-only corrections.
- Versioned holiday calendars and employee calendar assignment.
- Approved leave / HR evidence is consumed by the calculation workflow.
- Effective-dated operating modes with employee, group, department and university scopes.
- Vendor-neutral biometric device, employee identity mapping, batch intake, sync tracking and event exception review. No biometric templates, face images, credentials or raw vendor payloads are stored.

### Rules and financial impact
- Configurable, approved calculation rules; lateness, early departure, partial absence and full-day absence remain distinct.
- Evidence-based calculation runs retain their schedule, mode, rule and event provenance.
- Board-designated role permissions manage versioned employee classifications and financial policies. Amounts and financial rules are not seeded as university policy.
- Financial impact calculations and employee periods are separately reviewable and approvable, with transparent breakdowns, currency consistency, versioning and rounding configuration.
- No Attendance action changes salary records, runs Payroll, or posts accounting journals.

### Payroll boundary
- PR #50 adds only an auditable Attendance-to-Payroll handoff contract.
- Only latest approved complete financial-impact periods can be exported.
- The immutable payload, checksum, idempotency, replacement lineage and external acknowledgement are retained.
- This is not a Payroll implementation or a live Payroll connector.

## Verification
The CI run on the post-merge main commit `103c23c03e824a456fcb403d8a4926130edd0bd3` completed successfully:
- Application: dependency install, secret-history scan, npm audit, lint, typecheck, unit tests and production build.
- Database: isolated database creation, migration validation and SQL regression tests.

Attendance SQL regression suites are present for scheduling, shared assignments, attendance register, holiday calendars, operating modes, biometric integration, calculation rules/evidence integrity, financial policies, financial workflow/periods and Payroll handoff.

## Explicit external dependency
The biometric integration is vendor-neutral by design. A production connector for a specific device cannot be completed or tested until the actual manufacturer/model and its supported API/protocol or integration documentation are available. The application currently provides the adapter/intake framework and review controls without pretending to have tested a physical device.

## Deployment boundary
All migrations are committed and covered by isolated CI database validation. They have not been applied to the production Supabase project. Production deployment requires its own explicit authorization and deployment procedure.
