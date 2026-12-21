# SU-IFMS — System-wide institutional policy enforcement inventory

Status: initial repository-backed inventory  
Branch: `audit/system-policy-enforcement-inventory`  
Scope: distinguish policy configuration storage from operational enforcement. This is not a full acceptance test and does not authorize production deployment.

## Governing design rule

The university owns its policies; SU-IFMS provides the technology to configure, approve, version, enforce and preserve them.

- Do not seed, invent or hardcode institutional policy values.
- Blank or unset values are intentional until authorized university users configure them.
- Missing software enforcement is a development gap and must not be disguised as an unset policy.
- Policy versions must be effective-dated and historical records must retain the version used.
- A configuration field is not complete merely because it can be saved. It must govern the corresponding operational workflow, with safe blocking or a clear needs-configuration/review state when required.
- This inventory records implementation status, not institutional policy decisions.

## Confirmed findings

| Module | Configuration / policy key | Confirmed enforcement | Known gaps or limits |
|---|---|---|---|
| Settings & Users → Institutional Configuration | Versioned institutional policy registry | Draft creation, independent approval, effective dates, version history and audit events exist. PR #52 adds bounded JSON import as drafts only; it is not merged yet. | Generic policy records do not automatically enforce themselves. Each module needs explicit validation and operational integration. |
| Student Grants | `student_grants.options` | Policy lookup is effective-date aware; a validation/consumption path exists for grant options. | Complete operational coverage of every option and workflow still needs module-by-module review. |
| Procurement | `procurement.options` | Effective-dated approved options are consumed by procurement workflows; currency synchronization and supplier requirement validation exist. | Approval thresholds and taxes/fees are documented as not applied to the current draft-only purchase-order workflow. Other purchasing approval and commitment controls require review. |
| Expenses | `expenses.options` | Approved categories, currencies and payment methods are connected to expense/payment workflows; optional supporting-document requirements are represented. | Approval thresholds, reimbursement rules, taxes and fees are configuration placeholders, not enforced controls. |
| Budget Management | `budget.options` | Blank configuration template is available. | Current workflow records annual account-level planned allocations only. Approval levels, transfers, commitments, spending limits, currency rules and allocation dimensions are not live controls. |
| Fixed Assets | `assets.options` | Approved asset categories, currencies and useful-life options are validated/consumed by the register; residual-value and supporting-document controls are represented. | Capitalization thresholds and depreciation-start conventions are placeholders. Current register calculates straight-line estimates only; full depreciation policy-engine coverage is not established. |
| Human Resources | `hr.options` | Effective-dated policy is consumed by employee, leave, accrual, carry-forward, expiry, separation and performance-review paths. | Full coverage across every employee category, every HR workflow, and every configured rule must be reviewed. |
| Attendance & Scheduling | `attendance.options`, `attendance.calculation_rules` | Approved effective-dated options and calculation-rule versions are used by register, schedule, evidence and calculation workflows. Dedicated financial policy versions and approval controls also exist. | Continue verifying rotating/split/overnight schedule calculations, overtime policy enforcement, bulk assignment and all leave/holiday interactions. Hardware-specific biometric connectors depend on actual device protocols. |
| Student Finance (tuition/installments) | To be inventoried | Existing tuition/installment functionality and policy-related migrations require a separate detailed review. | Do not infer complete policy enforcement from the presence of fee schedules or installment screens. Verify each fee, discount, exemption, installment, due-date and collection rule against an approved configurable policy source. |
| Accounting | To be inventoried | Existing accounting authorization and posting controls are present. | Separate review required for institution-defined accounting periods, currencies, exchange rates, approval limits, journals, closing and any configurable accounting policies. Do not treat accounting control rules as university policy values. |
| Payroll | To be inventoried | Attendance-to-Payroll handoff contract exists and preserves approved-period provenance. | Payroll calculation, salary components, allowances, deductions, overtime, tax and effective-dated employment policies need a dedicated review. Attendance does not calculate salary or post accounting journals. |
| Financial Reports / Audit | To be inventoried | Financial Reports foundation is limited to available posted accounting data and explicit report permissions. | Verify report-specific policy controls, retention, audit evidence and data-source boundaries after the core modules are reviewed. |

## Priority enforcement backlog

### P0 — prevent misleading or unsafe configuration

1. Keep PR #52 unmerged until the corrected unique migration version passes the complete disposable-database migration and security regression workflow.
2. For every policy setting, document the consumer workflow, validation point, effective-date resolver, missing-configuration behavior and historical policy reference.
3. Prevent a policy from appearing operational merely because its JSON was accepted or approved.
4. Where a required value is absent, block the affected operation or return an explicit needs-configuration/review result. Never substitute a guessed default or silently use zero.

### P1 — connect existing configuration to real workflows

1. Budget Management: implement policy-backed approval levels, transfer/revision controls, commitments, spending limits and allocation dimensions before describing those fields as active controls.
2. Expenses: implement approved thresholds, reimbursement calculations and taxes/fees only after their schema and operational decision points are explicit and testable.
3. Procurement: implement approved purchasing approval thresholds, taxes/fees and any other configured purchasing controls in the relevant approval and posting workflow. Do not imply that draft-only purchase orders enforce them.
4. Fixed Assets: determine and implement policy-backed capitalization eligibility and depreciation conventions; preserve existing records and historical calculations.
5. Student Finance: audit tuition/installment policy source, fee calculation, scholarships/discounts/exemptions, installment generation, due dates, late charges and collection controls. All rates and rules remain blank until configured.
6. Payroll: audit every salary component and calculation input against effective-dated approved policy, with immutable calculation snapshots and separate approval.

### P2 — complete cross-module traceability

1. Add a consistent policy reference to every transaction/calculation that depends on a policy version.
2. Preserve the exact policy version and inputs used in historical results; do not silently recalculate history when a policy changes.
3. Provide authorized reviewers with policy history, effective periods, approval evidence and the affected workflow records.
4. Ensure Kurdish and Arabic configuration labels and RTL workflows remain first-class wherever policy controls are exposed.

## Verification method

- Use source, migrations, APIs, tests and UI together. A template or documentation statement alone is not proof of enforcement.
- For each setting, trace: draft → validation → independent approval → effective-date resolution → operational use → immutable result/audit evidence.
- Add focused security and regression tests while implementation continues.
- Defer comprehensive system acceptance testing until the agreed module implementation and improvement work is complete.
- No production migration or deployment is authorized by this inventory.

## Evidence inspected in this pass

- `supabase/migrations/20261220100000_institutional_policy_configuration.sql`
- `supabase/migrations/20261220100500_student_grants_policy_configuration.sql`
- `supabase/migrations/20261220101000_procurement_policy_configuration.sql`
- `supabase/migrations/20261220102000_expenses_policy_configuration.sql`
- `supabase/migrations/20261220103000_budgets_assets_policy_configuration.sql`
- `supabase/migrations/20261220120000_human_resources_foundation.sql`
- `supabase/migrations/20261221100000_attendance_scheduling_foundation.sql`
- `supabase/migrations/20261222140000_attendance_calculation_rules_engine.sql`
- `supabase/migrations/20261222160000_attendance_financial_policies.sql`
- `components/institutional-policy-settings-panel.tsx`
- `docs/agent-reports/expenses-institutional-policy-configuration.md`
- `docs/agent-reports/budgets-assets-institutional-policy-integration.md`
- `docs/agent-reports/procurement-policy-configuration-integration.md`

This is an initial inventory, not a claim that all modules have been exhaustively reviewed or accepted.
