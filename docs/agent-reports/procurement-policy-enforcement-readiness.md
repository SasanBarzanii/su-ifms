# Procurement — Policy Enforcement Readiness

Status: repository-backed implementation review  
Baseline: `main` at `cbe5cbc6632201d621b92056a225efacad9a6edf`  
Scope: Suppliers and Purchase Orders only. Budget Management is explicitly out of scope.

## Executive finding

Procurement currently provides a supplier register and draft purchase-order foundation. Effective-dated policy controls enforce procurement method, purchasing category and currency for new purchase orders. Supplier contact requirements are intended to be policy-driven, but the current SQL helper treats absent, null or malformed requirement flags as `false` (not required). Consequently, supplier creation can pass when the requirement policy is not configured or is malformed. This is a fail-open policy gap.

The configuration also contains payment terms, approval thresholds, taxes/fees and supplier eligibility requirements that are not operational because the current purchase-order workflow has no lines, quantities, prices, totals, approval/commitment lifecycle or payment execution.

No institutional values or approval rules are inferred in this review.

## Verified current behavior

### 1. Supplier register

- Suppliers store code, name, contact person, email, phone, address, tax ID, active flag and creator/timestamps.
- Supplier creation requires `procurement.create`, records creator identity, and uses RLS.
- The currently effective `procurement.options` policy is consulted using the current date for supplier requirement checks.
- When an individual requirement flag is explicitly `true`, the corresponding contact field must be present.
- Supplier creation is audited; contact details and supplier PII are excluded from audit metadata.
- The current API/UI has no supplier update, qualification-review or document-upload workflow.

### 2. Purchase-order foundation

- Purchase orders currently store PO number, supplier, order date, status, description, currency, procurement method and purchasing category.
- New PO creation omits status so the database default sets `draft`; client-supplied status is rejected.
- The database independently requires the method, category and currency to be allowed by the approved policy effective on the order date.
- The UI loads options for the selected order date; the API and RLS both enforce the allowed values.
- PO creation is audited without copying free-form descriptions into audit metadata.
- The register is limited to the current supplier and draft-PO foundation; there are no PO line items, quantities, unit prices, totals, receipts, invoices, approvals, commitments or payment execution.

### 3. Fail-open supplier requirement behavior

The current `private.procurement_supplier_requirements_met` helper uses `COALESCE(flag = 'true', false)` and treats a missing/non-object `supplier_requirements` object as `false`. Each such result is then interpreted as “requirement not enabled”.

Therefore:
- If no effective Procurement policy exists, all four supplier fields are treated as optional.
- If a flag is null, it is treated as optional.
- If a flag contains an invalid value such as the string `"yes"`, it is treated as optional.
- The policy activation path has no Procurement-specific structural validator to reject these malformed values.

This conflicts with the required institutional configuration behavior: an unset requirement must not silently become “not required”. Supplier creation should be blocked with a clear needs-configuration state until an effective policy exists and each of the four requirement flags is explicitly set to true or false. Malformed active policy drafts should be rejected before activation.

### 4. Configuration that is not operational

The `procurement.options` template includes:
- `payment_terms`
- `approval_thresholds`
- `taxes_and_fees`
- `supplier_eligibility_requirements`

These structures are stored but are not applied to the current workflows. Specifically:
- No monetary approval ceiling, authority level, delegation or category/fund/organizational scope is enforced.
- No PO payment-term field or due-date calculation is present.
- No PO line-level tax, fee, withholding or total calculation exists.
- No supplier eligibility checklist, evidence review, qualification decision or expiry/revalidation process exists.
- PO status values include later lifecycle labels, but the current API only creates drafts and exposes no submit/approve/complete/cancel transition workflow.

The presence of these JSON keys must not be described as operational control.

## Policy provenance gap

New purchase orders store the selected method, category and currency, but do not store the exact approved policy-setting ID/version or an immutable snapshot used at the order date. Supplier records also do not retain the exact supplier-requirements policy version used at creation.

The effective date and policy history may help reconstruct which version should apply, but the transaction itself lacks direct immutable evidence of the policy version used.

## Safe next engineering slices

1. Add a Procurement-specific activation validator for the fields currently consumed:
   - Require a JSON object and arrays for procurement methods, purchasing categories and currencies.
   - Validate each option entry and require three-letter uppercase currency codes.
   - Require a supplier-requirements object with all four flags explicitly boolean before activation; null may remain in drafts but must not become an active “false”.
   - Keep payment terms, thresholds, taxes/fees and eligibility structures as blank/uninterpreted placeholders until their workflows and semantics are defined.
2. Change supplier requirement evaluation to fail closed when there is no effective policy or any required flag is unset/invalid.
3. Give the supplier form/API a clear needs-configuration message and show which fields are required by the policy effective today.
4. Add disposable-database SQL security regressions for missing policy, null/malformed flags, explicit true/false flags, and direct authenticated inserts.
5. Add immutable policy-version provenance for suppliers and purchase orders; preserve existing rows as legacy/unlinked without guessed backfills.
6. Implement PO lines, pricing, totals, payment terms, approval and receipt/payment lifecycle only after their institutional rules and event semantics are established.

## Evidence inspected

- `supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql`
- `supabase/migrations/20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`
- `supabase/migrations/20261220101000_procurement_policy_configuration.sql`
- `supabase/tests/procurement_creation_audit.sql`
- `app/api/procurement/suppliers/route.ts`
- `app/api/procurement/purchase-orders/route.ts`
- `app/api/procurement/policy-options/route.ts`
- `src/lib/procurement-validation.ts`
- `components/procurement-panel.tsx`
- `docs/agent-reports/procurement-policy-configuration-integration.md`

## Recent defect correction

PR #56 corrected the over-escaped date regular expression in `app/api/procurement/policy-options/route.ts`. The endpoint now accepts valid ISO dates and has route-level regression tests for valid dates, invalid dates, permissions and effective-date resolution.

## Boundaries

- No procurement method, category, currency, supplier requirement, payment term, approval, tax or fee values were invented or seeded.
- No supplier or purchase-order records were modified.
- No Budget Management changes.
- No production migration or deployment is performed or authorized.
