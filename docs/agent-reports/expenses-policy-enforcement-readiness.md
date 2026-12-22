# Expenses — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `29d1182261efdb6a5e0e5798932881fd3c67e681`  
Scope: Expenses only. Budget Management is explicitly out of scope.

## Executive finding

Expenses is more than a configuration screen: it has an operational expenditure register, controlled draft/submission/approval/payment RPCs, effective-dated approved category/currency/payment-method enforcement, supporting-reference checks, forced RLS, and audit events.

It is not yet a complete institutional expense-policy engine. The configured `approval_thresholds`, `reimbursement_rules`, and `taxes_and_fees` arrays are stored but are not consumed by the expense workflow. Existing approvals are permission-based, not amount/expense-type/fund-scoped policy routing. Reimbursement drafts identify the signed-in claimant, but no configured eligibility, limit, rate, or calculation is applied.

No institutional values or approval rules are inferred in this review.

## Verified current behavior

### 1. Expense and payment records

The database contains:
- `expense_records` for direct university expenses, supplier invoices, and employee reimbursement claims.
- `expense_payments` for one or more recorded payments against an approved expense.
- Exact decimal amount columns (`numeric(20,2)`) and currency foreign keys.
- Supplier and purchase-order header references for applicable records.
- Status and actor timestamps for draft, submitted, approved, rejected, and cancelled states.

The current UI/API exposes creation, submission, approval, rejection, cancellation, audit-history viewing, and payment recording. Payment recording is explicitly a record of a payment already made; it does not initiate a bank transfer.

### 2. Controls that are operational

- A new expense must use a category and currency present in the approved `expenses.options` policy effective on its expense date.
- A payment must use a payment method present in the approved policy effective on its payment date.
- The supporting-reference field is required only when the effective policy explicitly sets `require_supporting_document` to true. This checks a reference string; file upload/storage is not implemented.
- A maker cannot approve their own expense.
- Only submitted records can be approved or rejected; rejection requires a reason.
- Only approved expenses can receive payment records.
- Payment currency must match the expense currency, and cumulative payments cannot exceed the expense amount.
- Authenticated clients have read access controlled by permission/RLS, but direct expense/payment writes are revoked; writes go through permission-checked RPCs.
- Expense lifecycle and payment audit events are written by database triggers.
- Approved policy currency options are synchronized to the shared currency catalogue so the expense currency foreign key can be satisfied.

### 3. Configuration that is not operational

The `expenses.options` template includes:
- `approval_thresholds`
- `reimbursement_rules`
- `taxes_and_fees`

The current SQL, API, and UI do not apply these structures. Their presence in JSON must not be described as an active control.

There is also no Expenses-specific activation-time validator for the `expenses.options` document. The generic policy registry checks that JSON can be parsed, but unlike the Assets policy it does not validate the shape and types of the currently enforced fields before activation. Consumers generally fail closed when option arrays are absent or unusable, but a malformed `require_supporting_document` value can fail during a later expense insert. The policy should be rejected as an invalid draft/activation before it can disrupt operations.

In particular:
- Approval is governed by the `expenses.approve` permission and maker/checker separation; no monetary ceiling, multi-level routing, delegated authority, expense-type scope, or organizational/fund scope is enforced.
- Reimbursement creation sets the claimant to the authenticated user and prevents self-approval, but does not evaluate eligibility, claimable categories, limits, mileage/per-diem rates, percentage rules, or other reimbursement calculations.
- Taxes, fees, retentions, withholding, and tax-base calculations are not computed or included in payable totals.
- No automatic journal posting or budget reservation/availability calculation occurs.
- Supplier invoice linkage is to the current purchase-order header; the current PO model has no line-level matching/receiving workflow.

## Traceability gap

The insert-time policy trigger validates against the effective approved policy, but `expense_records` and `expense_payments` do not store the exact policy-setting ID/version or a transaction-level policy snapshot.

The date and current policy history may help reconstruct which version should apply, but the transaction itself does not carry direct immutable evidence of the exact policy version used. This is a safe engineering gap to close without choosing any institutional rates or rules.

## Safe next engineering slice

Implement two safe engineering controls before operational calculations:

**A. Validate the currently consumed policy structure at activation.**
1. Require the known `categories`, `currencies`, and `payment_methods` values to be arrays of objects with valid nonblank option values; validate currency codes as three uppercase letters.
2. Require `require_supporting_document` to be boolean or null.
3. Require the currently reserved `approval_thresholds`, `reimbursement_rules`, and `taxes_and_fees` keys to remain arrays when present, without assigning semantics or values to their contents.
4. Reject malformed policy drafts before activation; keep all values unset/empty until authorized configuration.
5. Add SQL regression coverage for malformed array/item/boolean/currency shapes and valid empty placeholders.

**B. Add transaction-level policy provenance.**
1. On expense creation, resolve the exact approved `expenses.options` record effective on `expense_date` and persist its setting ID, version, and immutable policy snapshot/reference.
2. On payment recording, do the same using `payment_date`.
3. Preserve existing historical records without backfilling guessed provenance; legacy rows remain explicitly unlinked.
4. Prevent transaction policy-provenance fields from being altered after insertion.
5. Add disposable-database security regressions for effective-date resolution, correct version linkage, snapshot preservation after a later policy version is activated, and unauthorized mutation.
6. Keep the current category/currency/payment-method and supporting-reference enforcement unchanged.

This slice records which already-approved configuration governed a transaction. It does not invent or apply approval thresholds, reimbursement calculations, taxes, fees, or other institutional policy.

## Decisions required before operational policy calculations

The following must remain unset until an authorized institutional policy is entered and the required semantics are defined:
- Approval basis (gross/net amount, currency, expense type, aggregation period), authority levels, delegation, and scope.
- Reimbursement eligibility, eligible expense types/categories, claimant classes, caps, rates, mileage/per-diem basis, evidence, rounding, and effective-date behavior.
- Tax/fee/retention types, taxable base, inclusion/exclusion order, rates, compounding, rounding, currency treatment, and accounting treatment.
- Whether and how any approved expense or payment connects to a budget allocation, supplier invoice matching, or accounting journal.

These are not reasons to omit the configuration capability. The system should support the approved rules once their complete meaning is known, and block or clearly mark affected workflows as needing configuration rather than silently assuming zero or a default.

## Evidence inspected

- `supabase/migrations/20261218120000_expenses_supplier_workflow.sql`
- `supabase/migrations/20261220102000_expenses_policy_configuration.sql`
- `supabase/migrations/20261220102500_expenses_payment_method_policy.sql`
- `supabase/tests/expenses_workflow_security.sql`
- `app/api/expenses/route.ts`
- `app/api/expenses/policy-options/route.ts`
- `app/api/expenses/[id]/actions/route.ts`
- `app/api/expenses/[id]/payments/route.ts`
- `app/api/expenses/[id]/audit-history/route.ts`
- `src/lib/expense-validation.ts`
- `components/expenses-panel.tsx`
- `docs/agent-reports/expenses-institutional-policy-configuration.md`

## Boundaries

- No expense, payment, tax, fee, reimbursement, or approval-policy values were invented or seeded.
- No Budget Management changes.
- No existing records are rewritten.
- No production migration or deployment is performed or authorized by this review.
