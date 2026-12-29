/**
 * Product facts, not predetermined answers or University policy.
 * Values and policy versions are always retrieved at question time.
 */
export const AI_MODULES = [
  { id:"dashboard",name:"Executive Dashboard",permissions:["dashboard.view"],guide:"Choose the financial year, activity dates and obligation date. Distinguish approved budget, spending, obligations and posted ledger activity. Open the relevant source module to investigate a discrepancy." },
  { id:"ledger",name:"General Ledger",permissions:["accounting.view"],guide:"Only posted, balanced journal lines affect the ledger. Filter by date and account, and use source journal reconciliation for operational events. Corrections preserve original entries; never change a posted journal in place." },
  { id:"journals",name:"Journal Entries",permissions:["accounting.view"],guide:"Use active postable accounts, exact monetary amounts, balanced debit and credit, and an open accounting period. Save a draft and submit separately. The creator cannot independently approve/post their own journal. Reversal/replacement preserves lineage." },
  { id:"periods",name:"Accounting Periods",permissions:["accounting.view"],guide:"Choose the actual financial year and date interval; only an open period permits new postings. Closing, locking or reopening is an authorized, audited financial workflow." },
  { id:"accounts",name:"Chart of Accounts",permissions:["accounting.view"],guide:"Account hierarchy, classification, normal balance and postability determine use. Posted history must not be silently reclassified; use controlled changes and accounting corrections." },
  { id:"currencies",name:"Currencies & Exchange Rates",permissions:["accounting.view"],guide:"Use the approved currency pair, effective date, verified conversion rate and source evidence. Do not combine totals across currencies or assume an exchange rate." },
  { id:"students",name:"Student Finance",permissions:["student_finance.view"],guide:"Student identity and enrollment are separate. Study levels and modes come from approved academic options. Archive rather than erase financial history. Use exact student search and authorized enrollment workflows." },
  { id:"tuition",name:"Tuition & Installments",permissions:["student_finance.view","tuition.view"],all:true,guide:"Resolve the official fee schedule and installment plan for the enrollment date. Review assessment, collected and outstanding balance, approved adjustments, receipts, refunds and reversals. Never duplicate a payment; account for effective corrections and currency." },
  { id:"grants",name:"Student Grants & Financial Assistance",permissions:["student_finance.view","student_grants.view"],all:true,guide:"Check approved program and award entitlement periods, funding and cumulative disbursements. Independent approval and corrections preserve actual payment and recovery history." },
  { id:"hr",name:"Human Resources",permissions:["hr.view"],guide:"The workforce register includes all employee categories. HR records effective-dated employment contracts, organizational assignments, leave, professional records, performance and separation. Verify the selected employee and approved options for the action date; independently approve sensitive decisions." },
  { id:"attendance",name:"Attendance & Scheduling",permissions:["attendance.view"],guide:"Manual entry works without a biometric device; automatic mode requires configured devices and employee mappings. Use the employee's approved schedule and mode on the evaluated day. Incomplete or disputed evidence requires review, not automatic absence. Export only approved financial impacts to payroll." },
  { id:"payroll",name:"Payroll",permissions:["payroll.view"],guide:"Select the authorized organizational unit, period, run and currency. Verify eligible employees, exact compensation, approved inputs, attendance, deductions, independent approval, finance mapping, settlement and reconciliation. Payroll policies and rates may be scope-specific: inspect the approved policy in the Payroll screen before calculating." },
  { id:"procurement",name:"Procurement",permissions:["procurement.view","purchase_requisitions.view_own","purchase_requisitions.review"],guide:"Link approved requisitions to purchase orders; use independent approval, accepted receipts and invoice-line matching. Compare received/invoiced quantities and configured tolerances. Reconcile final financial closure and unused commitment." },
  { id:"expenses",name:"Expenses & Suppliers",permissions:["expenses.view"],guide:"Use approved expense category, currency, supplier evidence, workflow thresholds and independent review. Payment evidence is not a bank transfer. Settled corrections preserve originals and reconcile recovery, replacement, accounting and budget." },
  { id:"budget",name:"Budget Management",permissions:["budget.view"],guide:"Select financial year and organizational scope. Approved allocations, revisions and transfers are distinct from commitments and spent amounts. Check current availability and source events; avoid double-counting commitment and expenditure." },
  { id:"assets",name:"Fixed Assets",permissions:["assets.view"],guide:"Verify capitalization, custody and location, approved useful life/depreciation policy and accounting mappings. Transfers preserve omitted custodian fields. Disposal and depreciation are independently controlled; historical records remain immutable." },
  { id:"reports",name:"Financial Reports",permissions:["reports.view"],guide:"Select the authorized report, dates, currency, organization and approved statement package where required. Distinguish cash and accrual, reporting and transaction dates, and verify exports against operational records. Report/export permissions are independent." },
  { id:"audit",name:"Audit & Compliance",permissions:["audit.view"],guide:"Audit evidence records actor, action, time and record identity. Filter by authorized source and exact ID. Audit history is immutable, and does not itself establish correctness of a financial transaction." },
  { id:"settings",name:"Settings & Users",permissions:["users.view","users.manage","roles.view","roles.manage","audit.view","policy_settings.view","policy_settings.manage","policy_settings.approve"],guide:"Separate Users, Roles & Permissions, Administration Audit and Institutional Configuration. Only authorized staff create and independently approve policy versions. Drafts and expired policies do not govern operations. AI-S.I.B cannot change users, roles, policies, values or approvals." },
] as const;

export type AiModuleId = typeof AI_MODULES[number]["id"];
export type AiLanguage = "EN"|"KU"|"AR";
export type AiModule = typeof AI_MODULES[number];

export function authorizedAiModules(permissions:readonly string[]):AiModule[] {
  return AI_MODULES.filter(m=>("all" in m&&m.all)?m.permissions.every(p=>permissions.includes(p)):m.permissions.some(p=>permissions.includes(p)));
}
export function aiModuleById(id:unknown):AiModule|undefined {
  return typeof id==="string"?AI_MODULES.find(m=>m.id===id):undefined;
}
