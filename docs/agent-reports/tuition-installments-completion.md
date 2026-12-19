# Tuition & Installments Completion Report

**Status:** Implementation complete; automated CI and hosted development-database migration verification passed.  
**Branch:** `dev/journal-entries-complete`  
**Completion date:** 18 December 2026

## Delivered scope

The Tuition & Installments tab is now a configurable tuition assessment and collection workflow connected to the existing Student Finance register.

- **Versioned tuition fee schedules:** academic year, faculty, department, study level, study mode, annual fee, currency, effective date and source/policy reference. Fee schedules are activated explicitly; an active schedule is not silently overwritten.
- **Flexible installment plans:** configurable installment count, percentages and due dates rather than a hard-coded two-, three-, four- or five-payment policy. Plan lines are validated before activation.
- **Student tuition accounts:** assessment against an existing student enrollment and the selected approved fee schedule/installment plan.
- **Installment register:** student-number/name search and filters for academic year, study mode, installment status and due-date range; installment amount, paid amount, outstanding amount, due date and status are presented using exact decimal strings.
- **Controlled adjustments:** discounts, waivers and increases may be recorded as percentage or fixed amounts with effective dates, a reason, policy reference and approval reference. Adjustments are attributable and audited; previously received payments and issued receipts are not rewritten.
- **Payment registration:** payment method, date and reference are recorded against an installment. The database validates payment limits and serializes updates to prevent concurrent overpayment. Payment records are immutable receipt events; they do not assert that a bank transfer has settled.
- **Receipt retrieval and printing:** every successful payment creates a unique receipt number. The printable receipt includes the official Soran University logo (displayed at 2.41 cm wide × 2.97 cm high), university heading and motto, student number/name, academic year, faculty/department, installment, payment date/method/reference and amount received, with cashier, signature and university-seal placeholders. Reprinting retrieves the same saved receipt rather than issuing a new one.
- **Language direction:** the panel includes English, Kurdish and Arabic labels and sets RTL layout for Kurdish and Arabic.

## Financial Reports integration

The Financial Reports area now exposes tuition-specific reports (IDs 15–23), using the report request/audit path and requiring the applicable Financial Reports, Student Finance and Tuition view permissions:

| ID | Report |
|---|---|
| 15 | Monthly tuition assessed |
| 16 | Annual tuition assessed |
| 17 | Monthly tuition collections |
| 18 | Annual tuition collections |
| 19 | Monthly outstanding balances |
| 20 | Annual outstanding balances |
| 21 | Discounts and waivers |
| 22 | Tuition increases |
| 23 | Payment receipt register |

Reports support academic-year and date-range filters. Currency totals remain separated; IQD and USD are never silently combined or converted.

## Security and data integrity

- Added six permissions: `tuition.view`, `tuition.manage_schedules`, `tuition.create_accounts`, `tuition.adjust`, `tuition.record_payments`, and `tuition.view_audit`.
- Tuition tables have row-level security enabled and forced. Client-side direct writes to protected payment tables are not granted; writes use narrowly scoped database functions with authentication and permission checks.
- Receipt retrieval is available to authenticated users with the required Tuition and Student Finance view permissions; anonymous execution is revoked.
- Monetary values remain PostgreSQL exact numeric values and are serialized as decimal text, not JavaScript floating-point values.
- Existing student, enrollment, schedule, plan, adjustment and payment events are auditable without treating a receipt as a bank settlement.
- No role assignments were changed. All six new Tuition permissions currently have zero role assignments in the development database; the existing role model must be configured before users can access the new module.
- No student, enrollment, fee schedule, installment plan, tuition account or payment records were inserted by this implementation.

## Soran University policy research and configuration decision

The published Soran University 2026–2027 tuition page gives annual fees by department/study mode and describes installment options. A later Ministry announcement in October 2026 reports a five-installment arrangement for parallel/evening fees, which does not match the earlier two/three/four-installment options on the University page. The module therefore supports policy-versioned fee schedules and arbitrary installment plans and does **not** hard-code one payment count or automatically seed rates that may have been superseded.

Sources reviewed:
- Soran University, 2026–2027 tuition fees: https://main.soran.edu.iq/admission/tuition-fees
- Soran University refund policy (currently incomplete / approval marked to be confirmed): https://main.soran.edu.iq/about/policies/refund-policy
- Ministry installment announcement reported 19 October 2026: https://www.vartv.net/detail?id=3627&lang=en
- KRG Department of Media and Information tuition reduction information: https://gov.krd/dmi-en/publications/news-service

The public sources describe possible reductions (including parallel/evening and certain family/eligibility categories), but they do not establish a complete, unambiguous set of current student-level eligibility records and approval controls for this application. The system therefore provides configurable discounts/waivers/increases with documented policy and approval references rather than silently applying a presumed universal discount. The incomplete refund policy is not automated. Late-payment penalties and automatic interest are not implemented. Scholarships remain a separate module.

## Deliberate boundaries

- No automatic tuition journal posting: accounting recognition, revenue accounts, receivables mapping and period treatment require a separately approved accounting policy.
- No bank/cash settlement reconciliation; recording a payment is not proof of settlement.
- No automatic refunds while the published refund policy remains incomplete.
- No automatic exchange-rate conversion or cross-currency totals.
- No tuition rates or installment plan are seeded. An authorized user must enter and activate the applicable approved academic-year policy.
- Discounts, waivers and increases are recorded per student installment; a bulk cohort-wide adjustment rule editor is not included.
- Adjustments require a permissioned user, reason and approval reference, but a separate in-system maker-checker approval workflow is not included.
- This module does not implement Scholarships, which remains a separate tab.

## Verification

GitHub Actions run [50337762456](https://github.com/SasanBarzanii/su-ifms/actions/runs/50337762456) passed both jobs:

- Application: secret scan passed (260 repository files), dependency audit found 0 vulnerabilities, ESLint passed, TypeScript passed, Vitest **45 files / 396 tests passed**, and production build passed.
- Database: **24 migrations** applied from an empty disposable PostgreSQL database; `tuition_installments_security.sql` and all other registered SQL regressions passed; synthetic failed-migration forward-repair and disposable database cleanup passed.

The hosted development Supabase project also received the Tuition migrations. A direct verification query confirmed:
- all seven Tuition data tables have RLS enabled and forced;
- authenticated users cannot directly insert tuition payments;
- authenticated users can execute the receipt-register function while anonymous users cannot;
- six Tuition permissions exist and none have been assigned to roles;
- students, enrollments, fee schedules, installment plans, tuition accounts and payments all remain at zero rows.

**Environment boundary:** changes were made only on `dev/journal-entries-complete` and the authorized development Supabase project. The `main` branch and any future production project were not modified.


## Fee schedule approval governance extension

The Student Finance expansion adds a separate `tuition.approve_schedules` permission. A schedule manager can create a new draft version with a revised amount and effective date; a separately authorized approver must activate it using a non-empty official approval reference. The database records the approver, approval timestamp, reference, and previous/new fee details in the audit log. The legacy activation RPC without an approval reference is revoked from client roles.

Student tuition assessment now requires an approved active schedule whose effective period covers the enrollment start date. Each assessment snapshots its annual amount and currency. A later schedule revision does not alter any existing account, installment, payment, or receipt.

No official rates are seeded. Fee amounts, currency, academic year, faculty, department, study level, study mode, effective date, and source/approval references remain entered and governed inside SU-IFMS. This is a configurable mechanism, not a claim that a particular fee or exemption is official. The new approval permission must be assigned to the appropriate approver role; no role assignments are changed automatically.

Automated regression coverage is added for separation of schedule-management and approval permissions, rejection of the legacy activation entry point, approval metadata/audit, and preservation of previously assessed tuition after a fee revision.
