# Tuition & Installments — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `cbe5cbc6632201d621b92056a225efacad9a6edf`  
Scope: Tuition & Installments only. Budget Management is explicitly out of scope.

## Executive finding

Tuition & Installments has a substantial operational foundation: effective-dated and versioned tuition fee schedules, separate fee-schedule approval permission, installment plans, student assessments, discounts/waivers/increases, append-only payment receipts and financial reports.

However, important policy and approval controls remain incomplete:
- Currency and payment methods are fixed in database constraints rather than institution-configurable options.
- Installment plans can be activated by the same `tuition.manage_schedules` permission used to create them; there is no independent approver, approval reference, version or approval history on a plan.
- Fee schedule activation requires a separate permission and approval reference, but the database function does not prevent the schedule creator from approving their own schedule.
- Adjustments are applied immediately by a user with `tuition.adjust`; an entered approval-reference string is stored, but no independent approver identity or approval workflow is recorded.
- Tuition records do not consistently retain an immutable reference to the exact policy/configuration version governing each operation.

No fee amounts, payment methods, currencies, installment percentages, due-date rules, discounts or approval authorities are inferred in this review.

## Verified current behavior

### 1. Tuition fee schedules

- Schedules are keyed by academic year, faculty, department, study level and study mode.
- Each schedule stores an annual fee, currency, effective start/end dates, source reference, version and status.
- A separate `tuition.approve_schedules` permission is required to activate a fee schedule.
- Activation requires an approval-reference string, records approver and timestamp, and supersedes the previous active schedule for the same key.
- Assessment checks that the active schedule matches the student's current enrollment and that the enrollment start date falls inside the schedule's effective period.
- The assessed tuition account copies the annual fee and currency; later fee schedule changes do not rewrite existing accounts.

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

Current fixed constraints:
- Currency is restricted to `IQD` and `USD` in tuition schedules, accounts, installments and payments.
- Payment method is restricted to `cash`, `bank_transfer`, `pos` and `other` in the database and UI.
- No `tuition.options` institutional configuration key currently exists.

These options should be institution-configurable rather than treated as permanent software constants. No additional currency or payment method should be assumed.

## Policy and lifecycle gaps

1. **No Tuition policy integration:** there is no effective-dated `tuition.options` setting for payment methods, currencies or other institution-defined collection options.
2. **Fee schedule maker/checker gap:** the creator can approve their own fee schedule if they also have the approval permission.
3. **Installment plan approval gap:** plan activation has no separate approval permission, reference, approver or timestamp.
4. **Adjustment approval gap:** a reference string is required, but no separate approver or approval record is created.
5. **Policy provenance gap:** assessed accounts retain fee-schedule and plan IDs, but payments and adjustments do not consistently carry immutable policy-version snapshots. The account should preserve the exact approved schedule/plan versions used, and future configurable payment/currency rules should be version-linked to their payment events.
6. **No refund, reversal or receipt-void workflow:** payment rows are immutable, but the reviewed schema does not provide a controlled refund/reversal/void event lifecycle.
7. **No General Ledger integration:** assessment, adjustment, receipt and refund events do not create accounting journals or receivable/payable postings.
8. **No bank settlement/reconciliation integration:** a receipt records university-side collection evidence only.

## Safe next engineering slices

1. Add a typed, effective-dated `tuition.options` policy for currencies and payment methods. Keep its values blank until authorized users configure and approve them. Enforce the same approved policy in UI, API and database for the relevant transaction date.
2. Enforce maker/checker separation for fee schedule activation when the institutional approval model requires it; add regression tests proving the creator cannot approve their own schedule.
3. Give installment plans independent approval metadata and a separate approval permission; preserve the original plan version and prevent silent edits after activation.
4. Independent adjustment request approval is now implemented in PR #63. Any additional external evidence or authority thresholds remain unset until the University establishes their semantics.
5. Add immutable policy/version provenance to assessed accounts, installment plans, adjustments and payment receipts; do not backfill historical rows with guessed versions.
6. Define refund/reversal/void workflows and accounting integration only after the University-approved events, authority, periods and accounting treatment are specified.
7. Keep current tuition amounts, installment dates, adjustment values and all other institution-defined rules unset until authorized users enter the official values.

## Evidence inspected

- `supabase/migrations/20261218160000_tuition_installments.sql`
- `supabase/migrations/20261219200000_tuition_fee_schedule_approval.sql`
- `supabase/migrations/20261218190000_tuition_adjustment_effective_dates.sql`
- `supabase/tests/tuition_installments_security.sql`
- `supabase/tests/tuition_fee_schedule_approval_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`
- `docs/agent-reports/student-finance-completion.md`
- `supabase/migrations/20261222260000_tuition_adjustment_maker_checker.sql`
- `supabase/tests/tuition_installments_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`

## Boundaries

- No tuition amounts, currency/payment-method options, installment rules, discounts, waivers, approval thresholds or institutional policies were invented or seeded.
- No student accounts, installments, adjustments or payment receipts were modified.
- No Budget Management changes.
- No production migration or deployment is performed or authorized by this review.
