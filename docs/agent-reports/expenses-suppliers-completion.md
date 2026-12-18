# Expenses & Suppliers — Implementation Review

**Repository:** \`SasanBarzanii/su-ifms\`  
**Branch:** \`dev/journal-entries-complete\`  
**Implementation commit:** \`6aa2bb137ef596b5c24655daa5844e4ecb79cc76\`  
**Review date:** 2026-12-18  
**Scope:** Direct university expenses, supplier invoices, employee reimbursements, approval lifecycle, payment recording, authorization and audit.

## Outcome

The Expenses & Suppliers navigation item now opens a working expense register and creation workflow. The module supports three distinct record types: direct expenses, supplier invoices/payables and employee reimbursements. Records are created as drafts, submitted through a permission-controlled workflow, approved by a different user, rejected with a reason, or cancelled while still eligible. Approved records can receive full or partial payment records.

The implementation is a controlled operational foundation. It does not claim to replace the Kurdistan Financial Management System, Procurement, Treasury, the University's official approval policy, or the accounting system of record.

## Implemented capabilities

- Expense register for the latest 500 records.
- Direct university expense drafts.
- Supplier invoice/payable drafts linked to the existing Procurement supplier master.
- Duplicate supplier invoice number prevention per supplier.
- Reimbursement drafts attributed to the authenticated claimant.
- IQD and USD transaction currencies from the existing currency catalogue.
- Exact decimal strings through API validation; monetary values are not converted to JavaScript floating-point numbers.
- Optional expense due date and supporting voucher/document reference.
- Submit, approve, reject and cancel transitions.
- Maker-checker enforcement: the record creator cannot approve their own record.
- Rejection requires a recorded reason.
- Payment recording for approved expenses, including partial payments, payment date, method and reference.
- Database row locking and outstanding-balance validation prevent concurrent overpayment.
- Expense creation, status changes and payment events create database audit entries.
- Audit history endpoint, subject to both Expenses audit and Audit permissions.
- Existing Procurement supplier access remains separately permission-gated.

## Authorization and database safeguards

New permission catalogue entries are created for:

- \`expenses.view\`
- \`expenses.create\`
- \`expenses.submit\`
- \`expenses.approve\`
- \`expenses.reject\`
- \`expenses.cancel\`
- \`expenses.pay\`
- \`expenses.view_audit\`

No role assignments were added. Existing role permissions are not silently expanded. The expense tables use forced RLS, expose authenticated SELECT only, and deny direct client INSERT/UPDATE/DELETE. Mutations go through narrowly granted SECURITY DEFINER functions that check the authenticated user's permissions and enforce lifecycle rules. Audit trigger functions are postgres-owned with an empty search path and no client execute privilege.

The new migration is additive:
- \`supabase/migrations/20261218120000_expenses_supplier_workflow.sql\`

The SQL regression is registered in the disposable-database harness:
- \`supabase/tests/expenses_workflow_security.sql\`
- \`scripts/disposable-database-check.mjs\`

## Deliberate boundaries and remaining work

The repository does not establish the University's delegated financial authority limits, accounting treatment, tax/retention rules, departmental budget allocation model, document retention rules, or Treasury execution procedures. The implementation therefore does not invent them.

The following are not represented as completed:

- **Budget commitment and availability:** current \`budget_lines\` are annual account-level planned amounts; they do not define departmental allocation, encumbrance, commitment or reservation rules. The module does not claim an expense is within budget or reserve funds.
- **Accounting posting:** no automatic journal entry is generated. A controlled mapping and accounting recognition policy are needed before posting expenses into the General Ledger.
- **Tax and retention:** no fixed percentage or tax deduction is hardcoded.
- **Document uploads:** the form records an optional supporting voucher/document reference. It does not yet upload or store file attachments.
- **Purchase-order matching:** the schema can retain a PO reference, but the current interface does not implement line-item matching, goods receipt or invoice-to-PO reconciliation. The existing PO foundation has no line items or monetary totals.
- **Department/staff master data:** reimbursement claimant identity uses the authenticated SU-IFMS account. The organizational-unit foundation is empty and no HR employee master is available to establish department allocations or staff employment validation.
- **Draft editing:** this slice creates and transitions drafts; it does not yet provide a draft-edit screen.
- **External payment execution:** recording a payment is an internal SU-IFMS record only. It does not initiate a bank transfer or cash disbursement.

Supplier invoices require access to the existing Procurement supplier register. This preserves one supplier master and avoids creating a second supplier database.

## Automated verification

GitHub Actions run **50280026835** completed successfully on 2026-12-18.

- Secret scan: passed.
- Dependency audit: passed with zero reported vulnerabilities.
- ESLint: passed.
- TypeScript typecheck: passed.
- Vitest: **35 test files / 351 tests passed**.
- Production build: passed.
- Disposable PostgreSQL 17.11 database: created from an empty database and all **17 migrations** applied in order.
- Existing SQL security regressions passed.
- New \`expenses_workflow_security.sql\` passed, covering maker-checker, permission enforcement, direct-write blocking, payment limits and audit events.
- Synthetic failed-migration forward-repair check passed.
- Disposable database cleanup passed.

## Delivery boundary

All changes are on \`dev/journal-entries-complete\`. The implementation did not modify \`main\`, the hosted Supabase database, production records, or production configuration. No actual role assignments were changed.

This review records the implemented and tested foundation accurately; the deferred integrations above must not be described as active until separately implemented and verified.
