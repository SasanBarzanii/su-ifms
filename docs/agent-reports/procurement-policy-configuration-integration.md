# Procurement — Institutional Configuration Integration

**Repository:** `SasanBarzanii/su-ifms`  
**Branch:** `dev/procurement-institutional-policy`  
**Pull request:** #17  
**Scope:** Connect the existing supplier register and draft purchase-order creation to effective-dated, separately approved institutional policy settings.

## Policy setting

- Key: `procurement.options`
- Location: Settings & Users → Institutional Configuration
- Value type: JSON
- Default: no setting is seeded; all option arrays and requirement flags begin blank/unset.
- Draft creation and activation use the existing maker-checker workflow. The draft creator cannot approve their own version.
- Options are resolved for the requested effective date using active/superseded version history.

## Configurable policy structure

- `procurement_methods`: allowed procurement method values and labels.
- `purchasing_categories`: allowed purchase categories and labels.
- `currencies`: allowed three-letter currency codes and labels.
- `payment_terms`: institution-defined payment term options.
- `approval_thresholds`: institution-defined threshold/approval rules.
- `taxes_and_fees`: institution-defined tax and charge rules.
- `supplier_eligibility_requirements`: configurable future supplier qualification checklist.
- `supplier_requirements`: nullable flags for requiring email, phone, address, or tax ID.

## Enforced now

- New draft purchase orders must select a procurement method, purchasing category, and currency allowed by the approved policy effective on the order date.
- The selected method and category are stored on the purchase order and included in the register and creation audit metadata.
- The browser form loads the policy options for the selected order date and does not hardcode currency or procurement choices.
- Database RLS independently checks the same method/category/currency policy, so direct authenticated database inserts cannot bypass the approved policy.
- Supplier creation enforces the currently effective policy's required email, phone, address, and tax ID fields at the database boundary.
- Approved currency entries are synchronized into the shared `currencies` catalogue. Historical currency rows are retained; removing a currency from a future policy prevents new use under that policy but does not delete referenced currency rows.

## Not yet operationally enforced

The current Procurement module is still the suppliers register and draft-PO foundation. It has no PO lines, quantities, prices, totals, payment execution, supplier qualification workflow, or PO approval/commitment lifecycle. Therefore payment terms, approval thresholds, taxes/fees, and supplier eligibility checklist values can be configured and versioned now, but they are not represented as active transaction controls until the relevant workflows and data structures are implemented. The integration does not invent those workflows or imply that they already exist.

## Preservation and security

- Existing supplier and purchase-order rows are not rewritten.
- Existing purchase-order status defaults and draft-only restrictive policy remain in force.
- Creator attribution and permission checks remain in force.
- Supplier contact details and free-form PO descriptions remain excluded from audit metadata.
- New PO columns are nullable for legacy rows; the insert policy requires valid configured values for every new PO.
- No role assignments are changed.
- No hosted/production database migration is deployed.

## Verification target

CI must pass secret-history scan, dependency audit, lint, TypeScript, Vitest, production build, fresh migration replay, and SQL regression checks for draft-only status, creator identity, policy-effective options, currency catalogue synchronization, and audit integrity before merge.
