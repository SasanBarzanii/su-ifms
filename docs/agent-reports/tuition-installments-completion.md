# Tuition & Installments — Completion Report

**Status:** Implemented and automated checks passed  
**Branch:** `dev/journal-entries-complete`  
**Scope:** Tuition fee schedules, installment plans, student tuition accounts, adjustments, collections, receipts, and tuition reporting.

## Delivered

- Versioned annual fee schedules by academic year, faculty, department, study level, study mode, currency, effective date, and source reference.
- Configurable installment plans with any supported number of installments, individual percentages, labels, and due dates. The plan must total 100%; rounding is reconciled to the exact annual fee.
- Tuition assessment against a student's current enrollment, with a single tuition account per enrollment.
- Per-installment discounts, full waivers, and increases. Adjustments support percentage or fixed amounts, effective dates, reasons, policy references, and mandatory approval references. Paid installments cannot be adjusted; combined discounts cannot exceed the installment amount.
- Payment registration for cash, bank transfer, POS, and other recorded methods. Each payment creates a unique, append-only receipt record.
- Search and filters for student number/name, academic year, study mode, installment status, due-date range, and receipt register. The receipt register has a bounded latest-results window.
- Printable Soran University receipt with the official university logo, university name and motto, receipt number, student and enrollment details, installment, payment date/method/reference, amount received, and cashier/authorized-signature/university-seal placeholders. Reprints use the same receipt number.
- Tuition reports surfaced in the Financial Reports tab, with monthly and annual views for assessed fees, collections, and outstanding balances, plus discount/waiver, increase, and installment/receipt registers.
- English, Kurdish, and Arabic UI strings with RTL layout for Kurdish and Arabic.

## Financial Reports catalogue

| Report | Coverage |
|---|---|
| 15 | Monthly tuition assessed |
| 16 | Annual tuition assessed |
| 17 | Monthly tuition collections |
| 18 | Annual tuition collections |
| 19 | Monthly outstanding balances |
| 20 | Annual outstanding balances |
| 21 | Discounts and waivers |
| 22 | Tuition increases |
| 23 | Installment and receipt register |

IQD and USD totals are kept separate; no implicit currency conversion is performed.

## Security and accounting controls

- New `tuition` permissions: `view`, `manage_schedules`, `create_accounts`, `adjust`, `record_payments`, and `view_audit`.
- Tuition access also requires the existing `student_finance.view` permission. Tuition reporting requires the relevant Financial Reports and Student Finance view permissions.
- Write operations use narrowly scoped database functions with explicit authentication and permission checks. Direct authenticated table writes to protected payment records are denied. Payment records are immutable.
- Receipt/report reads use caller permissions and RLS-protected source tables.
- Exact PostgreSQL numeric amounts are retained; monetary amounts are not converted to JavaScript floating-point numbers for accounting calculations.
- Registering a payment records it in SU-IFMS; it does not confirm bank settlement or cash reconciliation.

## Soran University policy decisions

- Installment plans are configurable rather than hardcoded. The university's published 2026–27 fee information and a later Ministry installment announcement do not provide a safe basis for freezing one installment count in software.
- Fee schedules are versioned by academic year and programme dimensions. No tuition rate has been invented or seeded; the approved official schedule must be entered as a dated, sourced fee schedule.
- Discounts and increases require recorded reasons and approval references. No late-payment penalty or automatic interest is applied.
- Scholarships remain a separate module. Refund processing is not automated because the published refund policy is incomplete; no automatic journal posting is performed until the university's accounting mapping and recognition rules are defined.

## Deferred integrations

- No automated bank-feed reconciliation or transfer settlement.
- No automatic FX conversion or exchange-rate gain/loss posting.
- No automatic journal entry creation from tuition assessments or payments.
- No automatic refund workflow.
- No bulk, policy-wide discount application; adjustments are recorded against the affected student installment.
- No fee schedule seeded from the public website; the fee catalogue is ready for authorized entry of the approved schedule.

## Database and test evidence

- Migrations: `20261218160000_tuition_installments.sql`, `20261218170000_tuition_receipt_register.sql`, `20261218180000_tuition_foreign_key_indexes.sql`, and `20261218190000_tuition_adjustment_effective_dates.sql`.
- SQL regression: `supabase/tests/tuition_installments_security.sql`.
- CI run: https://github.com/SasanBarzanii/su-ifms/actions/runs/50337762456
- CI passed: secret scan, dependency audit, ESLint, TypeScript, 45 test files / 396 tests, production build, all 24 migrations from an empty disposable PostgreSQL database, tuition security regression, synthetic failed-migration repair, and disposable database cleanup.
- Hosted development project received the tuition migrations and the forward effective-date correction. Verification found 10 tuition functions and zero student, enrollment, fee-schedule, tuition-account, payment, or adjustment records.
- No role assignments were changed. New tuition permissions must be assigned to the appropriate roles before those users can access the tab.
- The original/main branch and future production database were not changed.
