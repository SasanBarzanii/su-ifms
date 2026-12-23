import { tReport } from "@/src/lib/reporting-workspace";

const modules = {
  accounting: ["Accounting", "ژمێریاری", "المحاسبة"],
  assets: ["Assets", "سامانەکان", "الأصول"],
  attendance: ["Attendance", "ئامادەبوون", "الحضور"],
  budget: ["Budget", "بودجە", "الموازنة"],
  expenses: ["Expenses", "خەرجییەکان", "المصروفات"],
  exchange_rates: ["Exchange Rates", "نرخی ئاڵوگۆڕ", "أسعار الصرف"],
  hr: ["Human Resources", "سەرچاوە مرۆییەکان", "الموارد البشرية"],
  payroll: ["Payroll", "مووچە", "الرواتب"],
  procurement: ["Procurement", "کڕین و دابینکردن", "المشتريات"],
  settings_users: ["Settings & Users", "ڕێکخستن و بەکارهێنەران", "الإعدادات والمستخدمون"],
  policy_settings: ["Institutional Configuration", "ڕێکخستنی دامەزراوەیی", "الإعدادات المؤسسية"],
  student_finance: ["Student Finance", "داراییی خوێندکاران", "الشؤون المالية للطلبة"],
  student_grants: ["Student Grants", "بەخشینەکانی خوێندکاران", "المنح الطلابية"],
  reports: ["Financial Reports", "ڕاپۆرتە دارایییەکان", "التقارير المالية"],
  audit: ["Audit & Compliance", "چاودێری و پابەندبوون", "التدقيق والامتثال"],
  users: ["Users", "بەکارهێنەران", "المستخدمون"],
  roles: ["Roles", "ڕۆڵەکان", "الأدوار"],
  settings: ["System Administration", "بەڕێوەبردنی سیستەم", "إدارة النظام"],
  dashboard: ["Executive Dashboard", "داشبۆردی بەڕێوەبردن", "لوحة القيادة"],
  tuition: ["Tuition", "کرێی خوێندن", "الرسوم الدراسية"],
} as const;

export const auditModuleCodes = Object.keys(modules);

const actions = {
  INSERT: ["Created", "دروست کرا", "أُنشئ"],
  UPDATE: ["Updated", "نوێ کرایەوە", "حُدّث"],
  DELETE: ["Deleted", "سڕایەوە", "حُذف"],
  CREATE: ["Created", "دروست کرا", "أُنشئ"],
  SUBMIT: ["Submitted", "پێشکەش کرا", "قُدّم"],
  APPROVE: ["Approved", "پەسەند کرا", "اعتُمد"],
  REJECT: ["Rejected", "ڕەت کرایەوە", "رُفض"],
  POST: ["Posted", "تۆمار کرا", "رُحّل"],
  REVERSE: ["Reversed", "پێچەوانە کرایەوە", "عُكس"],
  CLOSE: ["Closed", "داخرا", "أُغلق"],
  LOCK: ["Locked", "قفڵ کرا", "أُقفل"],
  REOPEN: ["Reopened", "دووبارە کرایەوە", "أُعيد فتحه"],
  CREATE_DRAFT: ["Draft created", "ڕەشنووس دروست کرا", "أُنشئت مسودة"],
  APPROVE_ACTIVATE: ["Approved and activated", "پەسەند و چالاک کرا", "اعتُمد وفُعّل"],
  UPDATE_PERMISSIONS: ["Permissions updated", "مۆڵەتەکان نوێ کرانەوە", "حُدّثت الصلاحيات"],
  ASSIGN_ROLE: ["Role assigned", "ڕۆڵ دیاری کرا", "أُسند الدور"],
  REVOKE_ROLE: ["Role revoked", "ڕۆڵ لابرا", "أُلغي إسناد الدور"],
} as const;

const tables = {
  roles: ["Roles", "ڕۆڵەکان", "الأدوار"],
  role_permissions: ["Role permissions", "مۆڵەتەکانی ڕۆڵ", "صلاحيات الأدوار"],
  user_roles: ["User roles", "ڕۆڵەکانی بەکارهێنەر", "أدوار المستخدمين"],
  institutional_policy_settings: ["Institutional policies", "سیاسەتە دامەزراوەییەکان", "السياسات المؤسسية"],
  accounting_periods: ["Accounting periods", "ماوە ژمێریارییەکان", "الفترات المحاسبية"],
  chart_of_accounts: ["Chart of accounts", "پلانی هەژمارەکان", "دليل الحسابات"],
  journal_entries: ["Journal entries", "تۆمارەکانی ڕۆژنامە", "قيود اليومية"],
  journal_entry_lines: ["Journal lines", "هێڵەکانی ڕۆژنامە", "بنود قيود اليومية"],
} as const;

export function auditModuleLabel(value: string, language: string) {
  return Object.hasOwn(modules, value) ? tReport(modules[value as keyof typeof modules], language) : value;
}

export function auditActionLabel(value: string, language: string) {
  const key = value.toUpperCase();
  return Object.hasOwn(actions, key) ? tReport(actions[key as keyof typeof actions], language) : value;
}

export function auditTableLabel(value: string, language: string) {
  return Object.hasOwn(tables, value) ? tReport(tables[value as keyof typeof tables], language) : value;
}

const administrationDescriptions: Readonly<Record<string, readonly [string,string,string]>> = {
  "Created a custom role.": ["Created a custom role.", "ڕۆڵێکی تایبەت دروست کرا.", "أُنشئ دور مخصص."],
  "Updated a custom role.": ["Updated a custom role.", "ڕۆڵێکی تایبەت نوێ کرایەوە.", "حُدّث دور مخصص."],
  "Replaced permissions for a custom role.": ["Replaced permissions for a custom role.", "مۆڵەتەکانی ڕۆڵێکی تایبەت گۆڕدران.", "استُبدلت صلاحيات دور مخصص."],
  "Assigned a role to a user.": ["Assigned a role to a user.", "ڕۆڵێک بۆ بەکارهێنەرێک دیاری کرا.", "أُسند دور إلى مستخدم."],
  "Revoked a role from a user.": ["Revoked a role from a user.", "ڕۆڵێک لە بەکارهێنەرێک لابرا.", "أُلغي إسناد دور إلى مستخدم."],
  "Created an institutional setting draft.": ["Created an institutional setting draft.", "ڕەشنووسی ڕێکخستنێکی دامەزراوەیی دروست کرا.", "أُنشئت مسودة إعداد مؤسسي."],
  "Approved and activated an institutional setting version.": ["Approved and activated an institutional setting version.", "وەشانێکی ڕێکخستنی دامەزراوەیی پەسەند و چالاک کرا.", "اعتُمد إصدار من الإعدادات المؤسسية وفُعّل."],
};

// Translate exact system-generated templates only; operator notes stay unmodified.
export function auditDescriptionLabel(value: string, language: string, module?: string) {
  if (language !== "KU" && language !== "AR") return value;
  if ((module==="settings_users"||module==="policy_settings")&&Object.hasOwn(administrationDescriptions,value)) return tReport(administrationDescriptions[value],language);
  const match = /^(INSERT|UPDATE|DELETE) operation on ([a-z_]+)$/.exec(value);
  if (!match || !Object.hasOwn(tables, match[2])) return value;
  const table = auditTableLabel(match[2], language);
  if (language === "KU") return match[1] === "INSERT" ? `تۆمارێک لە ${table} دروست کرا.` : match[1] === "UPDATE" ? `تۆمارێک لە ${table} نوێ کرایەوە.` : `تۆمارێک لە ${table} سڕایەوە.`;
  return match[1] === "INSERT" ? `أُنشئ سجل في ${table}.` : match[1] === "UPDATE" ? `حُدّث سجل في ${table}.` : `حُذف سجل من ${table}.`;
}
