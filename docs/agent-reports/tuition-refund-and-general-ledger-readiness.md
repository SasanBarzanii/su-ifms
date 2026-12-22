# Tuition Payments — Refund, Correction and General Ledger Readiness

Status: repository-backed implementation review  
Baseline: `main` at `5a0ba574726d668b5562d6ee2e85caf34c2ab59a`  
Scope: Tuition & Installments payment corrections, refunds and accounting integration. Budget Management is explicitly out of scope.

## Executive finding

Tuition payment collection is a controlled, append-only receipt register. The system validates payment amounts against the current installment balance, uses the approved effective-dated currency/payment-method policy, and preserves the policy-setting IDs used for new receipts.

The payment register is not yet a refund, bank-settlement or accounting-posting system:
- No tuition refund, payment-reversal or receipt-void workflow exists.
- A recorded receipt does not prove cash/bank settlement.
- Tuition assessments, adjustments and receipts do not automatically create journal entries or General Ledger postings.
- Accounting has a separate full corrective-journal workflow, but it is not linked to tuition payment records.

The repository's Student Finance completion report records that the University's published refund-policy page had an unconfirmed approval date. No refund or accounting-treatment rule is inferred here.

## Verified current payment behavior

### 1. Receipt creation

- `tuition_payments` stores a unique receipt number, installment reference, positive amount, currency, payment date, payment method, optional external reference, receiver identity and creation timestamp.
- Payment rows are append-only through the application workflow; the register does not expose a correction or deletion path.
- `record_tuition_payment` locks the target installment, calculates payments and discount/waiver adjustments already recorded, and rejects a payment that exceeds the outstanding installment balance.
- New receipts validate the payment method against the approved `tuition.options` policy effective on the payment date.
- The payment record stores the exact payment-method policy setting ID and the account's currency-policy setting ID.
- Receipt numbers are generated from the receipt sequence and payment date.
- The receipt view identifies the student, academic year, installment, amount, currency, method and receiver. It does not record bank settlement confirmation.

### 2. What does not exist

Repository inspection found no Tuition implementation for:
- Full or partial refunds.
- Payment reversals or bank-return events.
- Receipt voiding or cancellation.
- Refund requests, independent refund approval, rejection or cancellation.
- Refund settlement evidence, bank reference, refund execution date or reconciled status.
- A payment correction ledger that links every correction to the original receipt.
- A Tuition-to-General-Ledger posting event or accounting journal link.

The existing append-only receipt row must not be edited or deleted to simulate a refund, reversal or void. Those are distinct financial events and need their own immutable records.

### 3. Accounting journal capability is separate

The existing Accounting module supports manual journal entry creation, submission, posting and full corrective reversal:
- Journal creation validates active/postable Chart of Accounts entries, uses an idempotency request ID, and creates a Draft.
- Submission validates the journal's accounting period and balanced positive debit/credit totals.
- Posting requires approval permission, a valid open accounting period and balanced totals.
- A posted journal can have one full corrective journal linked by `reversal_of_id` with a recorded `reversal_reason`; the database prevents more than one full reversal of the same journal.

That correction workflow applies to journal entries. It does not reverse a Tuition receipt, return money to a student, restore a tuition balance, or reconcile a bank transaction. No foreign key or source-event reference links `tuition_payments`, `tuition_adjustments` or `student_tuition_accounts` to `journal_entries`.

### 4. Missing accounting mapping and event provenance

No operational Tuition accounting mapping was found for:
- Tuition assessment and receivable recognition.
- Tuition revenue recognition and its timing.
- Payment receipt debits to cash, bank or clearing accounts.
- Discounts, waivers and increases.
- Refunds, payment reversals, write-offs or receipt corrections.
- Currency valuation, realized/unrealized FX differences or rounding.
- Academic-year, faculty, department, study-level or study-mode dimensions.

The existing Chart of Accounts provides account codes and account types, and the journal workflow provides balanced journal posting. Those foundations do not determine which account should be debited or credited for a Tuition event. No debit/credit mapping is inferred from a payment method, account description or student attribute.

## Institutional decisions required before financial effects are automated

These are policy/configuration requirements, not reasons to omit software capability:

1. **Correction event definitions:** distinguish a receipt void, a payment reversal/bank return, and a refund paid back to a student. Define which events can be full or partial, and how each links to the original receipt.
2. **Student-balance treatment:** specify whether each event restores an installment balance, reduces a tuition charge, creates a student credit, or has another approved treatment. A cash refund must not automatically be assumed to increase or decrease receivables.
3. **Refund eligibility and limits:** define the configurable circumstances, effective dates, amount limits, cumulative partial-refund rules, evidence and exception handling. Keep values unset until approved.
4. **Approval authority:** define maker/checker permissions, approver roles/delegation, any thresholds and the required approval evidence. Do not infer authority from `tuition.adjust` or `tuition.approve_adjustments`.
5. **Execution and settlement:** define who records execution, what external evidence is required, how bank/cash settlement is confirmed, and how failed or returned transfers are represented.
6. **Revenue and receivable recognition:** define when assessment creates a receivable and when tuition becomes revenue, including treatment of withdrawals, deferrals, cancellations and academic-year changes.
7. **Accounting mappings:** configure effective-dated mappings for assessment, payment, discount, waiver, increase, refund, reversal and write-off events. Determine whether mappings vary by currency, faculty, department, study level, study mode, payment method or fund.
8. **Currency treatment:** define the source and effective time of FX rates, transaction-date versus settlement-date valuation, rounding, FX differences and reporting currency. The current configurable currency list does not itself define conversion or accounting valuation.
9. **Accounting-period handling:** define whether an event in a closed/locked period is blocked, routed to an open period, or handled by another approved correction process.
10. **Idempotency and reconciliation:** define duplicate receipt/correction detection, source-event identity, journal retry behavior and reconciliation between Tuition receipts, external settlement evidence and posted journals.

The institutional decision register reviewed for this report contains no approved Tuition-specific refund or accounting-posting semantics. The published refund-policy approval status is described as unconfirmed in `docs/agent-reports/student-finance-completion.md`.

## Safe engineering sequence

1. Define typed, effective-dated Tuition accounting/refund policy contracts. Keep every institutional value, mapping and threshold blank until an authorized user configures and approves it.
2. Add an immutable Tuition financial-event ledger that records the source receipt/assessment/adjustment, event type, transaction date, amount, currency, requester/approver, evidence and exact policy-setting version. Do not overwrite original receipt rows.
3. Add configurable accounting mappings with validation that every required debit/credit account is active and postable. An unset mapping must block posting with a clear needs-configuration result.
4. Implement idempotent journal generation from approved Tuition events, preserving source-event ID, mapping version, currency-policy version, amount inputs and accounting-period identity. Require balanced journals and an open period.
5. Implement distinct refund, reversal and void workflows only after their event semantics, approval authority, balance effects and settlement evidence are approved. Use append-only events and separate maker/checker actions.
6. Add reconciliation views that distinguish receipt issued, refund/reversal approved, execution recorded, settlement confirmed and journal posted. Never collapse these states into a single “paid/refunded” flag.
7. Add SQL and API security regressions for authorization, self-approval prevention, duplicate requests, partial/full corrections, period closure, missing mappings, idempotent retries and immutable audit evidence.

## Evidence inspected

- `supabase/migrations/20261218160000_tuition_installments.sql`
- `supabase/migrations/20261222250000_tuition_configurable_currencies_and_payment_methods.sql`
- `supabase/migrations/20261222260000_tuition_adjustment_maker_checker.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`
- `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql`
- `supabase/migrations/20261213100000_phase_6_correction_and_period_controls.sql`
- `app/api/accounting/journal-entries/route.ts`
- `app/api/accounting/journal-entries/[id]/submit/route.ts`
- `app/api/accounting/journal-entries/[id]/post/route.ts`
- `app/api/accounting/journal-entries/[id]/reverse/route.ts`
- `docs/agent-reports/student-finance-completion.md`
- `docs/agent-reports/tuition-installments-policy-readiness.md`

## Boundaries

- No refund eligibility, refund percentage, payment correction type, approval threshold, accounting mapping, FX rate or accounting treatment was invented or seeded.
- No student accounts, installment balances, adjustments, payments or journal entries were modified.
- No Budget Management changes.
- Documentation only; no application/database behavior changes.
- No production migration or deployment.
