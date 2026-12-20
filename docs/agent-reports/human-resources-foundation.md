# Human Resources foundation
## Scope
This delivery establishes the employee register and append-only employment contract register. Attendance & Scheduling and Payroll are explicitly out of scope and remain separate modules.
## Included
- Employee identity limited to employee number, names, work contact details, job title, employment type/status, appointment date and optional separation date.
- Employment contracts with references, type/status and effective dates.
- Effective-date-aware institutional HR options under `hr.options`, configured through Settings & Users → Institutional Configuration with separate approval.
- Permission-checked APIs, RLS, append-only contract records, employee archiving and metadata-only audit events.
- EN/KU/AR labels and RTL layout in the HR panel.
## Configuration
All HR option arrays start empty. Authorized policy managers enter approved values and a separate authorized approver activates them. No employment categories, grades, contract types, leave entitlements, salaries, work schedules or other University rules are assumed or seeded.
## Boundaries
No national ID, date of birth, home address, bank data, health/family data, biometric data or actual document files are stored. Document storage is not implemented. Organizational units remain empty and are not assigned to employees. No payroll, leave, attendance, recruitment, performance, promotion, or employee self-service workflow is claimed.
## Operational note
The SQL migration is additive and has not been applied to production. Existing university data and role assignments are not modified.
## Employee record maintenance
- Active employee records can be updated through a separate `hr.edit`-protected API operation; archived records remain read-only.
- Employee number uniqueness and effective-dated employment type, status and job-title options are enforced on edits as well as creation.
- Contract history remains append-only; corrections must be represented by a new contract record rather than overwriting history.
