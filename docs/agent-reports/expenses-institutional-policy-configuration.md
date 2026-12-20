# Expenses — Institutional Configuration integration

## Scope
Connected Expenses to the versioned, maker-checker Institutional Configuration registry through the `expenses.options` JSON setting. No institutional values are seeded, no existing expense/payment records are rewritten, no production migration is deployed, and no role assignments are changed.

## Configurable options
- `categories`: approved expense categories.
- `currencies`: approved three-letter currency codes and labels. On activation, codes are synchronized to the shared currency reference table so the existing foreign key remains valid; historical currency rows are retained.
- `payment_methods`: approved payment method identifiers and labels.
- `require_supporting_document`: optional boolean requirement for an existing supporting-document reference.
- `approval_thresholds`, `reimbursement_rules`, and `taxes_and_fees`: blank configuration structures reserved for future workflow enforcement.

All arrays start empty and the requirement flag starts null. The setting must be entered as a draft, assigned an effective date, and activated by a different authorized approver. Options are evaluated against the expense date or payment date, as applicable.

## Enforcement
- New expense records require an approved category and currency effective on the expense date.
- A supporting reference is required only when the effective policy explicitly sets `require_supporting_document` to true.
- New payment records require a payment method approved for the payment date.
- The UI retrieves effective policy options and does not supply a default payment method.
- API validation accepts institutionally defined three-letter currency codes and payment method identifiers; database constraints and policy triggers remain authoritative.
- Approved currencies are synchronized to the shared currency catalogue before they can be used in expense rows.

## Preserved workflows
Existing draft, submit, approve/reject, cancellation, payment recording, supplier links, maker-checker approval, payment bounds and audit behavior remain in place. Existing rows are not retroactively checked against newly activated policies.

## Explicit limitations
Approval thresholds, multi-level approvals, reimbursement eligibility/limits, taxes, fees, retentions, uploaded file requirements, budget reservation/availability and automatic journal posting are not enforced by this integration. The JSON fields are configurable placeholders for later work, not live controls. Supporting-document enforcement currently checks for an existing reference string; file upload/storage is not implemented. Payment recording logs a payment already made and does not initiate a bank transfer.

## Regression coverage
- Application tests cover configurable currency and payment-method values while retaining exact decimal validation.
- SQL security regression seeds a synthetic approved policy inside a rollback transaction, verifies that unconfigured categories and payment methods are rejected, and verifies that an institutionally configured custom payment method is accepted.
- Full application and disposable-database CI checks are required before merge.

## Deployment
Migrations `20261220102000_expenses_policy_configuration.sql` and `20261220102500_expenses_payment_method_policy.sql` are additive. The second migration removes the original built-in payment-method constraint and delegates acceptance to the effective-dated policy trigger. The previously merged Expenses foundation migration remains unchanged. It must only be applied through the normal reviewed migration deployment process after merge and explicit production deployment authorization.
