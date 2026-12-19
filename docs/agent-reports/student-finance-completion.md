# Student Finance Completion Report

**Repository:** `SasanBarzanii/su-ifms`  
**Development branch:** `dev/journal-entries-complete`  
**Module:** Student Finance  
**Delivered scope:** Student Register and Academic-Year Enrollment History

## Summary

The Student Finance navigation tab now has a controlled student register and enrollment-history workflow. The repository and connected development database previously had no student or student-enrollment tables; the new schema is additive and contains no seeded or migrated student data.

This delivery establishes the student identity and academic enrollment foundation for the separate Tuition & Installments and Scholarships modules. It does not claim to implement those modules.

## Student register

The register supports:
- A manually entered, unique student number (case-insensitive uniqueness; no invented number-generation convention).
- Full name, Kurdish name, Arabic name, optional email and phone, and admission date.
- Search by student number or name.
- Creation of the student record together with its initial enrollment in one database transaction.
- Controlled edits to student identity and contact details.
- Soft archiving; student rows and all enrollment history are retained and cannot be deleted by authenticated clients.
- Active and archived register views.

No national ID, date of birth, home address, identity-document upload, or other unnecessary personal fields were added.

## Academic-year enrollment history

Each enrollment stores:
- Academic year in consecutive `YYYY-YYYY` format.
- Faculty and department labels entered as recorded values.
- Study level entered as recorded text.
- Study mode: morning, parallel, or evening.
- Enrollment start and optional end date.
- A current-enrollment marker.

The database enforces at most one current enrollment per student. Adding a new current enrollment clears the previous current marker while retaining the earlier enrollment row. It does not invent an end date for the previous enrollment.

Faculty and department are intentionally free-text values because the repository contains no authoritative University faculty/department catalogue or governed academic-structure mapping. The Student Finance UI supports English, Kurdish, and Arabic labels and RTL layout for Kurdish and Arabic.

## Security and authorization

New permission codes:
- `student_finance.view`
- `student_finance.create`
- `student_finance.edit`
- `student_finance.archive`
- `student_finance.manage_enrollments`
- `student_finance.view_audit`

The existing `student_finance.view` permission continues to gate access to the Student Finance tab. Create and edit/archive/enrollment/audit actions are separately gated. Student and enrollment tables have enabled and forced RLS, permission-checked SELECT policies, and explicit authenticated SELECT grants. Authenticated clients have no direct INSERT, UPDATE, or DELETE privileges on either table; writes occur through narrowly scoped database functions that verify the signed-in user's permissions. The database records student and enrollment audit events without copying names, contact information, or other student PII into audit metadata.

Audit history requires both `student_finance.view_audit` and `audit.view`.

The Supabase advisor reports the new write functions as authenticated-callable SECURITY DEFINER RPCs. This is intentional for these narrow transaction endpoints: each function checks `auth.uid()` and the specific permission before performing its operation; anonymous and PUBLIC execution is revoked. The student tables remain protected by forced RLS and direct client write grants are absent. The advisor also reports pre-existing warnings on the baseline `handle_new_user()` function, leaked-password protection, and several older RLS policies; those unrelated baseline settings were not changed in this module.

## API and application files

- `app/api/student-finance/students/route.ts` — register listing/search and atomic student-plus-initial-enrollment creation.
- `app/api/student-finance/students/[id]/route.ts` — student identity updates.
- `app/api/student-finance/students/[id]/archive/route.ts` — soft archive.
- `app/api/student-finance/students/[id]/enrollments/route.ts` — add enrollment.
- `app/api/student-finance/enrollments/[id]/route.ts` — update enrollment.
- `app/api/student-finance/students/[id]/audit-history/route.ts` — permission-gated audit history.
- `components/student-finance-panel.tsx` — English/Kurdish/Arabic student register UI.
- `src/lib/student-finance-validation.ts` — strict request validation.

## Explicitly outside this tab

The following are reserved for the separate Tuition & Installments and Scholarships tabs or later approved integration work:
- Tuition schedules, tuition charges, dormitory charges, fee waivers and adjustments.
- Installment plans, due dates, receivables, balances, arrears and payment collection.
- Receipts, refunds, cash/bank settlement and reconciliation.
- Scholarship programmes, eligibility, awards, renewals and scholarship disbursements.
- Automatic accounting journals or General Ledger integration.
- Integration with any existing admissions/student information system.
- University master catalogues for faculties, departments, programmes, academic levels or student-number generation.

Soran University's published 2026–2027 tuition schedule identifies morning, parallel and evening study modes and publishes annual fees and installment windows. Those fees and payment rules were deliberately not embedded in the Student Register; they belong to Tuition & Installments and must remain year-specific. Public source: https://main.soran.edu.iq/admission/tuition-fees. The published refund-policy page also exists, but its approval date is shown as unconfirmed: https://main.soran.edu.iq/about/policies/refund-policy. No refund rule was implemented here.

## Automated verification

The final successful GitHub Actions run for the implementation code:
- Secret-pattern scan passed; environment files were skipped without reading.
- Dependency audit reported zero vulnerabilities.
- ESLint passed.
- TypeScript typecheck passed.
- Vitest: 45 test files and 396 tests passed.
- Production build passed.
- Disposable PostgreSQL 17 database was created from an empty state.
- All 20 repository migrations applied in order.
- `student_finance_security.sql` passed, including permission separation, direct-write blocking, enrollment-history retention, current-enrollment uniqueness, archive behavior and PII-safe audit assertions.
- All existing SQL security regressions passed.
- Synthetic failed-migration forward-repair passed.
- Disposable database cleanup passed.

CI run: https://github.com/SasanBarzanii/su-ifms/actions/runs/50321996807

No manual user testing was performed, as requested.

## Development database deployment

Migration `20261218150000_student_finance_register.sql` was applied successfully to the connected **Soran University** development project (`qnlikwjxhwedebyjvncl`). Its migration history now contains 20 entries. Verification confirmed:
- Both new tables exist and have forced RLS.
- Six Student Finance permissions exist.
- Five workflow functions exist.
- Authenticated SELECT is granted.
- Authenticated direct INSERT and UPDATE are not granted.
- Student records and enrollment records both remain empty.

No role assignments were changed. New Student Finance action permissions must be included in the appropriate role configuration before users can create, edit, archive, manage enrollments, or view student audit history.

## Environment boundaries

- Only `dev/journal-entries-complete` was modified.
- `main` was not modified or merged.
- The connected development database received only the new Student Finance schema migration; no student records were inserted.
- The future production database was not touched.


## Academic-level coverage extension

The Student Finance enrollment form explicitly offers four supported academic levels: Bachelor's, Master's, PhD / Doctorate, and Higher Diploma. The database continues to retain the level as a recorded value rather than restricting the University to a fixed programme catalogue, so additional or renamed programmes can be represented without inventing an authoritative catalogue. The fee schedule workflow supports separate prices by study level, faculty, department, study mode, academic year, and effective date. Postgraduate fee amounts and employment-based exemptions are not seeded or presumed; they must be entered under an approved University policy and separately approved in the fee schedule workflow.
