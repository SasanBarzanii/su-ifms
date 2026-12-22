# Tuition & Installments — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `5a0ba574726d668b5562d6ee2e85caf34c2ab59a`  
Scope: Tuition & Installments only. Budget Management is explicitly out of scope.

## Executive finding

Tuition & Installments now has independent approval for fee schedules, installment plans and adjustments; effective-dated configurable currency/payment-method options; student assessments; append-only payment receipts; and financial reports.

The remaining material gaps are:
- Installment plans have independent approval evidence but no explicit version/effective-date model for controlled revisions.
- Implemented in this PR: new adjustment requests retain the exact effective adjustment-policy and account-currency policy-setting IDs, the calculated amount and currency; approved adjustment rows copy both policy IDs. Existing requests and adjustments remain unlinked rather than receiving guessed historical versions.
- Refund, payment reversal and receipt-void workflows are not implemented.
- Tuition events do not automatically create accounting journals or post to the General Ledger.
- A receipt is evidence of a university-side payment record, not proof of bank settlement or reconciliation.
- Policy provenance is captured for fee-schedule currency and payment events, but a complete version model across plans and adjustments remains outstanding.

## Verified current behavior

### 1. Tuition fee schedules

- Schedules are keyed by academic year, faculty, department, study level and study mode.
- Each schedule stores an annual fee, currency, effective start/end dates, source reference, version and status.
- A separate `tuition.approve_schedules` permission is required to activate a fee schedule.
- Activation requires an approval-reference string, records approver and timestamp, and supersedes the previous active schedule for the same key.
- Assessment checks that the active schedule matches the student's current enrollment and that the enrollment start date falls inside the schedule's effective period.
- The assessed tuition account copies the annual fee, currency and exact currency-policy setting ID; later fee schedule or currency-policy changes do not rewrite existing accounts.

The maker/checker boundary is enforced in `20261222240000_tuition_plan_approval_controls.sql`; the security test covers both missing approval permission and same-user approval denial.

### 2. Installment plans

- Plan creation accepts a configurable set of 1–24 lines, each with a percentage, due date and label.
- The database validates positive percentages and requires the plan percentages to total 100%.
- A separate `tuition.approve_plans` permission is required to activate a plan.
- Activation requires an approval reference and records `approved_by` and `approved_at`.
- The creator cannot approve their own plan; a database trigger independently prevents activation without separate approval evidence.
- Existing active plans without approval metadata remain visible as legacy records but cannot be used for new assessments until independently reviewed.
- Tuition assessment requires an approved active plan for the student's academic year and creates installment amounts using exact numeric calculations, with rounding reconciliation on the final installment.
- The plan table still has no explicit version or effective-date range for controlled revisions.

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

1. **Installment-plan versioning:** addressed in the current implementation PR with series/version identity, explicit effective dates, immutable approved lines, independent revision approval, and assessment-date selection. Legacy plan dates remain unset rather than being inferred.
2. **Adjustment policy provenance:** addressed in this PR for new requests and approvals. Historical rows remain unlinked; policy-setting rows are protected by foreign keys against deletion.
3. **No refund, payment-reversal or receipt-void workflow:** payment rows are immutable, but no controlled correction or refund event lifecycle exists.
4. **No General Ledger integration:** assessment, adjustment, receipt, refund or reversal events do not create accounting journals or receivable/revenue/cash postings.
5. **No bank settlement/reconciliation integration:** a receipt records university-side collection evidence only.

## Safe next engineering slices

1. Implemented in the current PR: effective-dated installment-plan versions with immutable predecessor records; verify CI and test-database regressions before merge.
2. Adjustment policy provenance is implemented in this PR; the remaining work is to verify it after merge and preserve the no-backfill rule for historical rows.
3. Define refund, payment-reversal and receipt-void event types, authority, evidence, settlement and student-balance treatment before implementing financial effects.
4. Define the University's tuition accounting mappings, revenue/receivable recognition, payment clearing, discounts/waivers, currency valuation and period treatment before creating automatic journals.
5. Implement idempotent source-event-to-journal posting only after approved mappings and event semantics exist; never infer debit/credit accounts from descriptions or payment methods.
6. Keep tuition amounts, installment dates, refund rules, accounting mappings, thresholds and all other institution-defined values unset until authorized users enter approved values.

## Evidence inspected

- `supabase/migrations/20261218160000_tuition_installments.sql`
- `supabase/migrations/20261219200000_tuition_fee_schedule_approval.sql`
- `supabase/migrations/20261218190000_tuition_adjustment_effective_dates.sql`
- `supabase/tests/tuition_installments_security.sql`
- `supabase/tests/tuition_fee_schedule_approval_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`
- `docs/agent-reports/student-finance-completion.md`
- `supabase/migrations/20261222240000_tuition_plan_approval_controls.sql`
- `supabase/migrations/20261222250000_tuition_configurable_currencies_and_payment_methods.sql`
- `supabase/migrations/20261222260000_tuition_adjustment_maker_checker.sql`
- `supabase/migrations/20261222290000_tuition_adjustment_policy_provenance.sql`
- `supabase/tests/tuition_installments_security.sql`
- `app/api/tuition/route.ts`
- `components/tuition-installments-panel.tsx`

## Test database reconciliation

- The connected Soran University database is the agreed development/test database, not the future production database.
- Its schema had earlier experimental Tuition adjustment objects from the now-closed PR #64. The canonical PR #63 maker-checker request workflow and this PR's policy-provenance schema are now present.
- The unused experimental decision table, trigger, and status/submission columns were removed from the test database after confirming they contained zero rows. The test database contained no student, tuition-account, installment, adjustment, request, or institutional-policy records.
- Both Tuition SQL regression suites were run against this test database inside rollback transactions; both passed and left no synthetic rows behind.
- The test database retains historical migration-ledger entries from the earlier experiments. It must not be treated as a production baseline; the future production database should be initialized from the clean, reviewed `main` migration chain.

## Boundaries

- No tuition amounts, currency/payment-method options, installment rules, discounts, waivers, approval thresholds or institutional policies were invented or seeded.
- No student accounts, installments, adjustments or payment receipts were modified.
- No Budget Management changes.
- No production migration or deployment is performed or authorized by this review.
