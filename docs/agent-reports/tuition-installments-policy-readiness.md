# Tuition & Installments — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `5a0ba574726d668b5562d6ee2e85caf34c2ab59a`  
Scope: Tuition & Installments only. Budget Management is explicitly out of scope.

## Executive finding

Tuition & Installments has a substantial operational foundation: effective-dated and versioned fee schedules, separate fee-schedule approval permission, installment plans, student assessments, independently approved adjustments, configurable currency/payment-method options, append-only payment receipts and financial reports.

The remaining material gaps are:
- Installment plans can be activated by the same `tuition.manage_schedules` permission used to create them; there is no independent approver, approval reference, version or approval history on a plan.
- Fee schedule activation requires a separate permission and approval reference, but the database function does not prevent the schedule creator from approving their own schedule.
- Refund, payment reversal and receipt-void workflows are not implemented.
- Tuition events do not automatically create accounting journals or post to the General Ledger.
- A receipt is evidence of a university-side payment record, not proof of bank settlement or reconciliation.
- Policy provenance is now captured for fee-schedule currencies and payment receipts, but plan versions and adjustment-to-policy linkage still need a complete immutable model.

No fee amounts, payment methods, currencies, installment percentages, due-date rules, discounts or approval authorities are inferred in this review.

## Verified current behavior

### 1. Tuition fee schedules

- Schedules are keyed by academic year, faculty, department, study level and study mode.
- Each schedule stores an annual fee, currency, effective start/end dates, source reference, version and status.
- A separate `tuition.approve_schedules` permission is required to activate a fee schedule.
- Activation requires an approval-reference string, records approver and timestamp, and supersedes the previous active schedule for the same key.
- Assessment checks that the active schedule matches the student's current enrollment and that the enrollment start date falls inside the schedule's effective period.
- The assessed tuition account copies the annual fee, currency and exact currency-policy setting ID; later fee schedule or currency-policy changes do not rewrite existing accounts.

Important approval gap: `activate_tuition_fee_schedule` does not compare `created_by` with `auth.uid()`. A user who has both schedule-management and schedule-approval permissions can create and approve their own schedule. The current security test verifies that a manager without approval permission cannot activate a schedule, but does not test same-user maker/checker separation.

### 2. Installment plans

- Plan creation accepts a configurable set of 1–24 lines, each with a percentage, due date and label.
- The database validates positive percentages and requires the plan percentages to total 100%.
- Plan activation currently requires only `tuition.manage_schedules`, the same permission used for creation.
- The plan table has no version, effective dates, approval reference, approver or approval timestamp.
- The activation function does not require a different user from the creator.
- Tuition assessment links the account to an active plan for the same academic year and creates installment amounts using exact numeric calculations, with rounding reconciliation on the final installment.

A plan is therefore an operational schedule, but not an independently approved, versioned institutional policy object. Existing assessed accounts retain their plan reference; there is no plan revision/approval workflow for future assessments.

### 3. Adjustments — independent approval workflow

Implemented in PR #63:

- `tuition.adjust` submits a pending request; it no longer applies a discount, waiver or increase immediately.
- `tuition.approve_adjustments` is a separate permission. The requester cannot approve or reject their own request.
- The approver must supply an approval reference. Rejection requires a reason; the requester can cancel a pending request.
- Approval re-locks and revalidates the account and installment, checks that no payment has been recorded, verifies the effective-date range, recalculates the amount and enforces the cumulative discount/waiver ceiling before applying it.
- The applied adjustment retains its request link, requester identity, approver identity, approval timestamp and approval reference. Database constraints enforce complete maker/checker evidence.
- The former one-step `add_tuition_adjustment` RPC is revoked for application roles.
- Existing adjustment rows remain unchanged; no historical approver is invented or backfilled.

### 4. Payment receipts

- Payment records are append-only and issue unique receipt numbers.
- Payments cannot exceed the outstanding installment balance.
- Receipt register and financial reports group collection by actual payment date and currency.
- The UI correctly explains that a recorded receipt does not prove bank settlement.
- Currency and payment-method options are now read from the effective-dated `tuition.options` institutional policy; the policy template is blank until authorized users configure and approve it.
- Fee schedules and assessed accounts retain the currency-policy setting ID used for the effective date. New receipts retain both the currency-policy and payment-method policy setting IDs used for the transaction date.
- Legacy schedules, accounts and receipts remain unchanged; no policy IDs are guessed or backfilled.

## Policy and lifecycle gaps

1. **Fee schedule maker/checker gap:** the creator can approve their own fee schedule if they also have the approval permission.
2. **Installment plan approval gap:** plan activation has no separate approval permission, reference, approver, version or timestamp.
3. **Remaining policy provenance gap:** fee schedules, assessed accounts and receipts retain currency/payment-method policy IDs, and adjustments retain their maker-checker request/approval evidence. Installment plans still lack independent versioned approval, and adjustment requests do not yet link to an exact tuition-policy setting version.
4. **No refund, payment-reversal or receipt-void workflow:** payment rows are immutable, but no controlled correction or refund event lifecycle exists.
5. **No General Ledger integration:** assessment, adjustment, receipt, refund or reversal events do not create accounting journals or receivable/revenue/cash postings.
6. **No bank settlement/reconciliation integration:** a receipt records university-side collection evidence only.

## Safe next engineering slices

1. Enforce maker/checker separation for fee schedule activation and add regression tests proving the creator cannot approve their own schedule.
2. Give installment plans independent approval metadata, versioning and a separate approval permission; preserve the original plan version and prevent silent edits after activation.
3. Complete immutable policy provenance for installment-plan versions and link adjustment requests to the exact policy version, without guessing historical links.
4. Define refund, payment-reversal and receipt-void event types, authority, evidence, settlement and student-balance treatment before implementing financial effects.
5. Define the University's tuition accounting mappings, revenue/receivable recognition, payment clearing, discounts/waivers, currency valuation and period treatment before creating automatic journals.
6. Implement idempotent source-event-to-journal posting only after approved mappings and event semantics exist; never infer debit/credit accounts from descriptions or payment methods.
7. Keep tuition amounts, installment dates, refund rules, accounting mappings, thresholds and all other institutional values unset until authorized users enter approved values.

## Evidence inspected

- `supabase/migrations/20261218160000_tuition_installments.sql`
- `supabase/migrations/20261219200000_tuition_fee_schedule_approval.sql`
- `supabase/migrations/20261218190000_tuition_adjustment_effective_dates.sql`
- `supabase/tests/tuition_installments_security.sql`
- `supabase/tests/tuition_fee_schedule_approval_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`
- `docs/agent-reports/student-finance-completion.md`
- `supabase/migrations/20261222250000_tuition_configurable_currencies_and_payment_methods.sql`
- `supabase/migrations/20261222260000_tuition_adjustment_maker_checker.sql`
- `supabase/tests/tuition_installments_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`

## Boundaries

- No tuition amounts, currency/payment-method options, installment rules, discounts, waivers, approval thresholds or institutional policies were invented or seeded.
- No student accounts, installments, adjustments or payment receipts were modified.
- No Budget Management changes.
- No production migration or deployment is performed or authorized by this review.
