# Tuition & Installments — Completion Report

**Status:** Implemented and CI-verified  
**Branch:** `dev/journal-entries-complete`  
**Completion commit:** `4280ff1a651465289afc0222a7ec753f29f267bf`  
**CI run:** [50337762456](https://github.com/SasanBarzanii/su-ifms/actions/runs/50337762456)

## Delivered scope

The Tuition & Installments tab now provides:

- Versioned tuition fee schedules by academic year, faculty, department, study level, study mode, currency, effective date and source reference.
- Configurable installment plans with user-defined labels, percentages and due dates. The percentages must total exactly 100%; the final installment absorbs rounding differences so the scheduled installments reconcile exactly to the annual tuition amount.
- Student tuition account assessment against the student's current enrollment and the matching active fee schedule and installment plan. A student enrollment can receive only one tuition account, preventing duplicate annual assessments after a fee-schedule revision.
- A searchable student selector and tuition register filters for academic year, study mode, installment status and due-date range.
- Payment registration with exact decimal amounts, supported payment methods, references, row locking and outstanding-balance checks.
- Immutable payment records with unique receipt numbers. Receipts can be printed immediately after payment and reprinted from the receipt register.
- Individual installment discounts, waivers and increases, entered as percentages or fixed amounts, with effective dates, reason, policy reference and mandatory approval reference.
- A payment receipt register, including search, date/academic-year filters and currency-separated totals.

## Official receipt

The print receipt uses the official Soran University logo, navy/gold branding, the university heading and motto, student and enrollment information, academic year, installment, receipt number, payment date, received amount and currency, payment method and reference. It includes cashier/authorized-signature and university-seal placeholders.

Receipt headings are localized in English, Kurdish and Arabic. The logo is displayed at the recorded official dimensions (2.41 cm wide × 2.97 cm high). The university's official logo-use guidance was checked before using the logo asset.

## Financial Reports integration

The Financial Reports tab now includes tuition reports for:

- Monthly and annual tuition assessments.
- Monthly and annual tuition collections, grouped by actual payment date.
- Monthly and annual outstanding installment balances.
- Discounts and waivers.
- Tuition increases.
- Payment receipt register.

Report rows preserve IQD and USD separately and display the currency alongside each amount. The receipt register is also available within Tuition & Installments for receipt lookup and reprinting.

## Controls and integrity

- Tuition tables use enabled and forced row-level security.
- Authenticated users have SELECT access only; direct INSERT, UPDATE and DELETE are not granted on tuition tables.
- Writes run through narrowly scoped database functions with explicit permission checks and a fixed search path.
- Anonymous execution is revoked from tuition RPC functions.
- Payment recording locks the installment row and rejects overpayment.
- Paid installments cannot be adjusted.
- Combined discounts and waivers cannot exceed the installment amount.
- Adjustment effective dates must include the installment due date; an approval reference and reason are mandatory.
- Receipts cannot be edited or deleted by authenticated clients.
- Audit events record tuition schedule, plan, assessment, adjustment and payment operations.
- Amounts remain exact decimal strings; no JavaScript floating-point conversion is used for financial calculations.

## Policy and configuration decisions

The installment plan is configurable rather than hardcoded to a fixed number of payments. Soran University's published 2026–2027 schedule and a later reported Ministry installment update do not provide a safe basis for hardcoding one universal installment count. Administrators must create the applicable annual fee schedule and installment plan from the approved policy in force.

No fee rates, discount rates or increase rates were preloaded. This avoids silently turning a published schedule into a permanent system rule. Discount/increase adjustments are recorded against a specific student's specific installment, with an effective period and approval reference.

## Deliberate exclusions

- No automatic late-payment penalties or interest.
- No automated refunds; the published refund policy still contains incomplete approval/percentage details.
- No automatic journal posting until tuition-to-ledger mapping and accounting recognition policy are defined.
- Recording a payment in SU-IFMS is not a bank transfer or bank reconciliation.
- No automatic foreign-exchange conversion; IQD and USD remain separate.
- No bulk cohort-wide discount/increase rule editor in this release.
- The approval reference is recorded and the adjustment action is permission-controlled; a separate in-system maker-checker approval workflow for adjustments is not included.
- Scholarships remain in the separate Scholarships tab.

## Permissions and deployment

New tuition permissions are defined: `tuition.view`, `tuition.manage_schedules`, `tuition.create_accounts`, `tuition.adjust`, `tuition.record_payments` and `tuition.view_audit`. Existing role assignments were not changed. The development database currently has zero role assignments for these new tuition permissions, so the relevant roles must be granted the required permissions before users can access the module.

The authorized hosted development project has the tuition migrations applied. Verification confirmed all seven tuition tables have RLS enabled and forced; authenticated users have SELECT but no direct INSERT/UPDATE/DELETE privileges; all tuition tables currently contain zero records. No fee schedules, plans, tuition accounts, installments, adjustments or payments were seeded.

## Verification

CI run [50337762456](https://github.com/SasanBarzanii/su-ifms/actions/runs/50337762456) passed:

- Secret scan and dependency audit (zero reported vulnerabilities).
- ESLint, TypeScript and production build.
- Vitest: 45 test files / 396 tests passed.
- Disposable PostgreSQL 17 database created from empty state; all 24 migrations applied.
- Tuition security regression passed, including cumulative discount limits, mandatory approval reference, effective-date validation, exact installment rounding, duplicate-assessment prevention, receipt creation/register, payment overrun prevention and receipt immutability.
- Existing SQL security regressions, synthetic failed-migration forward repair and database cleanup passed.

The original `main` branch and future production database were not modified. No manual user testing was requested at this module-completion stage.
