# Tuition & Installments — Completion Report

**Status:** Implemented and validated in the development branch  
**Branch:** `dev/journal-entries-complete`  
**Validation run:** GitHub Actions run [#117](https://github.com/SasanBarzanii/su-ifms/actions/runs/50337762456)  
**Validated commit:** `4280ff1a651465289afc0222a7ec753f29f267bf`

## Delivered scope

The Tuition & Installments tab now provides:

- Versioned annual fee schedules by academic year, faculty, department, study level and study mode.
- Flexible installment plans with 1–24 lines, exact 100% allocation, individual due dates and labels. Rounding residuals are assigned to the final installment so the schedule reconciles exactly to the annual amount.
- Student tuition assessment tied to the current Student Finance enrollment. A student enrollment can have only one active tuition assessment.
- Search and filters for student number/name, academic year, study mode, installment status and due-date range.
- Partial and full payment registration with IQD/USD retained separately, exact PostgreSQL numeric amounts, outstanding-balance checks and overpayment prevention.
- Immutable receipt records with unique receipt numbers, searchable receipt register and reprinting.
- Branded printable receipts using the official Soran University logo asset, the university navy/gold identity, the university motto, and cashier/authorized-signature/university-seal placeholders.
- Discount, waiver and increase adjustments for selected unpaid installments. Each adjustment requires a reason and approval reference; cumulative discounts cannot exceed the installment amount. Adjustment dates must include the target installment's due date. Historical payments and issued receipts are not rewritten.
- Audit events for schedule, assessment, adjustment and payment actions.

The UI includes English, Kurdish and Arabic content with RTL handling for Kurdish and Arabic.

## Financial Reports integration

The Financial Reports tab now includes tuition reporting:

| Report | Period basis |
|---|---|
| Tuition assessed — monthly and annual | Installment due date |
| Tuition collections — monthly and annual | Actual payment date |
| Outstanding balances — monthly and annual | Current installment balances |
| Discounts and waivers | Adjustment records |
| Tuition increases | Adjustment records |
| Payment receipt register | Actual payment date and receipt |

Currency totals are kept separate; IQD and USD are never combined into one total.

## Research decisions for Soran University

- Soran's published 2026–2027 tuition schedule is dated 1 September 2026 and includes a 45% reduction for parallel/evening study and a four-installment schedule.
- A later Ministry announcement dated 19 October 2026 describes a five-installment method for parallel/evening tuition. Because the published sources differ, the system does **not** hardcode a single installment plan. Administrators can configure the approved plan for each academic year and fee cohort.
- Government publications describe additional family-based reductions and specific waivers. They are not automatically activated as Soran entitlements; each adjustment requires an approval reference and reason.
- Soran's published refund-policy page contains incomplete/“to be confirmed” policy information. Automated refunds have therefore not been implemented.
- No late-payment penalty or interest rule has been assumed.
- Soran is a public university; private-university regulations were not treated as Soran policy.

Official references:
- Soran University tuition fees: https://main.soran.edu.iq/admission/tuition-fees
- Ministry installment announcement: https://www.vartv.net/detail?id=3627&lang=en
- KRG Department of Media and Information publications: https://gov.krd/dmi-en/publications/news-service
- Soran University refund policy: https://main.soran.edu.iq/about/policies/refund-policy
- Official logo asset used by the receipt: https://main.soran.edu.iq/img/logos/mini_logo.png

## Database and security

Migrations added:

- `20261218160000_tuition_installments.sql`
- `20261218170000_tuition_receipt_register.sql`
- `20261218180000_tuition_foreign_key_indexes.sql`
- `20261218190000_tuition_adjustment_effective_dates.sql`

All seven tuition tables have forced RLS. Authenticated read access is permission-gated. Write operations use narrowly scoped database functions with an empty search path and explicit permission checks; anonymous execution is revoked. Authenticated clients have no direct insert/update/delete privilege on tuition payment records.

Six `tuition` permissions were added: `view`, `manage_schedules`, `create_accounts`, `adjust`, `record_payments`, and `view_audit`. **No existing role assignments were changed.** These permissions currently have no roles assigned; access must be configured when the system's role setup is finalized.

The development Supabase project received the four migrations. Verification confirmed:
- Zero student or enrollment records were created.
- Zero tuition fee schedules, plans, accounts or payments were created.
- All seven tuition tables have RLS enabled and forced.
- Anonymous execution of the receipt-register function is denied.
- Authenticated direct insertion into tuition payments is denied.
- The tuition adjustment function enforces the effective-date and cumulative-discount guards.

The performance advisor no longer reports unindexed foreign keys for the tuition tables. Remaining advisor findings concern pre-existing modules and unused indexes in this empty development database.

## Automated validation

GitHub Actions run #117 passed:
- Secret scan
- Dependency audit
- ESLint
- TypeScript
- Vitest: **45 test files, 396 tests passed**
- Production build
- Disposable PostgreSQL 17 validation from an empty database: **24 migrations applied**
- `tuition_installments_security.sql` and the other SQL security regressions
- Synthetic failed-migration forward-repair check
- Disposable database cleanup

## Explicitly deferred

- Importing annual fee amounts: the module is configurable but starts with an empty fee catalogue; no unverified fee values were seeded.
- Scholarships remain in the separate Scholarships tab.
- No automatic bank settlement, cashbook reconciliation or journal posting.
- No automated refunds until an approved Soran refund policy is complete.
- No automatic late fees or interest.
- No FX conversion or combined IQD/USD totals.
- No PO matching, student finance master-data expansion or document upload workflow.

No manual user testing was requested or performed. The user plans to test modules after the full system implementation is complete.

The original `main` branch and any future production Supabase project were not modified.
