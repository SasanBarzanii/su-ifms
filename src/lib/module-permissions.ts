import { settingsLandingPermissions } from "./settings-navigation";

export const modulePermissions: Record<string, string[]> = {
  "Executive Dashboard": ["dashboard.view"],
  "AI-S.I.B":["ai_sib.use"],
  "General Ledger": ["accounting.view"],
  "Journal Entries": ["accounting.view"],
  "Accounting Periods": ["accounting.view"],
  "Chart of Accounts": ["accounting.view"],
  "Student Finance": ["student_finance.view"],
  "Tuition & Installments": ["student_finance.view", "tuition.view"],
  "Student Grants & Financial Assistance": ["student_finance.view", "student_grants.view"],
  "Human Resources": ["hr.view"],
  "Attendance & Scheduling": ["attendance.view"],
  "Payroll": ["payroll.view"],
  "Procurement": ["procurement.view", "purchase_requisitions.view_own", "purchase_requisitions.review"],
  "Expenses & Suppliers": ["expenses.view"],
  "Budgets & Assets": ["budget.view", "assets.view"],
  "Financial Reports": ["reports.view"],
  "Audit & Compliance": ["audit.view"],
  "Settings & Users": settingsLandingPermissions,
};

export function canAccessModule(
  moduleName: string,
  permissions: string[]
): boolean {
  const required = modulePermissions[moduleName];

  if (!required) return false;

  return moduleName === "Tuition & Installments" || moduleName === "Student Grants & Financial Assistance"
    ? required.every((permission) => permissions.includes(permission))
    : required.some((permission) => permissions.includes(permission));
}
