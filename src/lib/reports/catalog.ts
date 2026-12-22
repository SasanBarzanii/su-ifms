import type {
  LocalizedText,
  ReportDefinition,
  ReportFeasibility,
  ReportFilterKey,
  ReportGroup,
  ReportLocale,
} from "./types";

type DependencyKey = keyof typeof dependencyText;
type ReportSeed = readonly [string, string, string, string, ReportFeasibility, readonly DependencyKey[]];

const groupText: Record<ReportGroup, LocalizedText> = {
  financial_statements: { en: "Financial Statements", ckb: "ڕاپۆرتە داراییەکان", ar: "القوائم المالية" },
  general_ledger: { en: "General Ledger Reports", ckb: "ڕاپۆرتەکانی کتێبی گشتی", ar: "تقارير دفتر الأستاذ العام" },
  revenue: { en: "Revenue Reports", ckb: "ڕاپۆرتەکانی داهات", ar: "تقارير الإيرادات" },
  expenses: { en: "Expense Reports", ckb: "ڕاپۆرتەکانی خەرجی", ar: "تقارير المصروفات" },
  budget: { en: "Budget Reports", ckb: "ڕاپۆرتەکانی بودجە", ar: "تقارير الموازنة" },
  payroll: { en: "Payroll Reports", ckb: "ڕاپۆرتەکانی مووچە", ar: "تقارير الرواتب" },
  assets: { en: "Assets Reports", ckb: "ڕاپۆرتەکانی سامانی جێگیر", ar: "تقارير الأصول" },
  audit: { en: "Audit Reports", ckb: "ڕاپۆرتەکانی وردبینی", ar: "تقارير التدقيق" },
  management: { en: "Management Reports", ckb: "ڕاپۆرتەکانی بەڕێوەبردن", ar: "تقارير الإدارة" },
};

export const GROUP_ORDER: readonly ReportGroup[] = [
  "financial_statements", "general_ledger", "revenue", "expenses",
  "budget", "payroll", "assets", "audit", "management",
];

export const GROUPS = groupText;

const dependencyText = {
  journal: { en: "Posted journal entries and lines", ckb: "تۆماری ژوورەوەی پەسەندکراو و هێڵەکانی", ar: "قيود اليومية المرحلة وبنودها" },
  coa: { en: "Chart of Accounts classifications", ckb: "پۆلێنکردنی نەخشەی هەژمارەکان", ar: "تصنيفات دليل الحسابات" },
  periods: { en: "Accounting periods and their approved date boundaries", ckb: "ماوە داراییەکان و سنووری بەرواری پەسەندکراویان", ar: "الفترات المحاسبية وحدودها الزمنية المعتمدة" },
  audit: { en: "Recorded audit events", ckb: "ڕووداوە تۆمارکراوەکانی وردبینی", ar: "أحداث التدقيق المسجلة" },
  supplierPo: { en: "Recorded purchase-order headers and supplier records", ckb: "سەری داواکارییەکانی کڕین و تۆماری دابینکەر", ar: "رؤوس أوامر الشراء المسجلة وسجلات الموردين" },
  budgetPlan: { en: "Planned budget rows by year and account", ckb: "هێڵەکانی بودجەی پلاندانراو بەپێی ساڵ و هەژمار", ar: "بنود الموازنة المخططة حسب السنة والحساب" },
  studentCharges: { en: "Student charge, tuition and receivable records", ckb: "تۆماری کرێی خوێندن، پسوڵە و قەرزی خوێندکار", ar: "سجلات الرسوم الدراسية والمبالغ المستحقة على الطلبة" },
  studentAccounts: { en: "Student accounts with dated charge/payment allocations", ckb: "هەژماری خوێندکار بە دابەشکردنی بەروارکراوی کرێ و پارەدان", ar: "حسابات الطلبة مع تخصيصات الرسوم والمدفوعات المؤرخة" },
  installments: { en: "Approved installment schedules and due dates", ckb: "خشتەی پەسەندکراوی قسط و بەرواری پێویست", ar: "جداول الأقساط المعتمدة وتواريخ الاستحقاق" },
  scholarships: { en: "Scholarship awards, eligibility, disbursements and accounting links", ckb: "خەڵات و مەرجەکانی بورسیە، دابەشکردن و بەستەری ژمێریاری", ar: "منح المنح الدراسية وأهليتها وصرفها وروابطها المحاسبية" },
  studentPayments: { en: "Student receipts, payment allocation, refunds and history", ckb: "پسوڵەی خوێندکار، دابەشکردنی پارەدان، گەڕاندنەوە و مێژوو", ar: "إيصالات الطلبة وتخصيص المدفوعات والمبالغ المستردة والسجل" },
  academicYear: { en: "Authoritative academic-year records and finance links", ckb: "تۆماری ساڵی ئەکادیمی و بەستەری داراییی پەسەندکراو", ar: "سجلات السنة الأكاديمية المعتمدة وروابطها المالية" },
  faculty: { en: "Dated faculty identity and journal/student attribution", ckb: "ناسنامەی بەروارکراوی کۆلێژ و پەیوەندیی ژوورەوە/خوێندکار", ar: "هوية الكلية المؤرخة وإسناد القيود أو الطلبة إليها" },
  department: { en: "Dated department/cost-centre identity and source attribution", ckb: "ناسنامەی بەروارکراوی بەش/ناوەندی تێچوو و پەیوەندی بە سەرچاوە", ar: "هوية القسم أو مركز التكلفة المؤرخة وإسناد المصدر" },
  expenseCategories: { en: "Approved expense-category mapping and source expense records", ckb: "پۆلێنکردنی پەسەندکراوی جۆری خەرجی و تۆماری خەرجی", ar: "تصنيف فئات المصروفات المعتمد وسجلات المصروفات المصدرية" },
  supplierInvoices: { en: "Supplier invoices, accepted receipts, liabilities and due dates", ckb: "فاکتووری دابینکەر، وەرگرتنی پەسەندکراو، قەرز و بەرواری پارەدان", ar: "فواتير الموردين والاستلامات المقبولة والالتزامات وتواريخ الاستحقاق" },
  supplierPayments: { en: "Authorized supplier payment and settlement records", ckb: "تۆماری پەسەندکراوی پارەدان و یەکلاکەرەوەی دابینکەر", ar: "سجلات مدفوعات الموردين وتسويتها المعتمدة" },
  poLines: { en: "Purchase-order lines, quantities, approved prices and receiving events", ckb: "هێڵی داواکاریی کڕین، بڕ، نرخ و ڕووداوی وەرگرتن", ar: "بنود أوامر الشراء والكميات والأسعار المعتمدة وأحداث الاستلام" },
  budgetApproval: { en: "Budget approval state, authorized approver and approved basis", ckb: "دۆخی پەسەندکردنی بودجە، پەسەندکاری دەسەڵاتدار و بنەمای بودجە", ar: "حالة اعتماد الموازنة والمعتمد المخول وأساس الموازنة" },
  budgetEvents: { en: "Budget allocations, commitments, releases and actual-spend rules", ckb: "دابەشکردن، پابەندبوون، ئازادکردن و یاسای خەرجی ڕاستەقینەی بودجە", ar: "تخصيصات الموازنة والارتباطات والإلغاءات وقواعد الإنفاق الفعلي" },
  payroll: { en: "Approved payroll runs, periods, employee pay components and payments", ckb: "خشتەی پەسەندکراوی مووچە، ماوە، پێکهاتە و پارەدانی کارمەند", ar: "مسيرات الرواتب المعتمدة وفتراتها ومكونات أجور الموظفين ومدفوعاتهم" },
  employees: { en: "Authoritative employee identity and dated organizational assignment", ckb: "ناسنامەی فەرمی کارمەند و دیاریکردنی بەروارکراوی ڕێکخراو", ar: "هوية الموظف المعتمدة وتعيينه التنظيمي المؤرخ" },
  payComponents: { en: "Benefits, allowances, deductions and overtime source records", ckb: "تۆماری سوود، پاداشت، لێبڕین و کاری زیادە", ar: "سجلات المزايا والبدلات والاستقطاعات والعمل الإضافي" },
  assetRegister: { en: "Fixed-asset register with identity, location and custodian", ckb: "تۆماری سامانی جێگیر بە ناسنامە، شوێن و بەرپرسیار", ar: "سجل الأصول الثابتة مع الهوية والموقع والعهدة" },
  assetValues: { en: "Asset acquisition cost, valuation, depreciation and disposal history", ckb: "تێچووی کڕین، نرخاندن، خاوکردنەوە و مێژووی لەدەستدان", ar: "تكلفة اقتناء الأصول وتقييمها واستهلاكها وسجل استبعادها" },
  cash: { en: "Cash/bank accounts, cash-equivalent classes and reconciled receipts/payments", ckb: "هەژماری نەقد/بانک، جۆری نەقد هاوتا و پسوڵە/پارەدانی یەکلاکراو", ar: "حسابات النقد والمصرف وتصنيفات معادلات النقد والمقبوضات والمدفوعات المطابقة" },
  opening: { en: "Certified opening balances and complete posted-journal history", ckb: "باڵانسی سەرەتایی پشتڕاستکراو و مێژووی تەواوی ژوورەوەی پەسەندکراو", ar: "الأرصدة الافتتاحية المعتمدة والسجل الكامل للقيود المرحلة" },
  accountingBasis: { en: "Approved accounting basis, statement mapping and closing policy", ckb: "بنەمای ژمێریاری پەسەندکراو، نەخشەی ڕاپۆرت و یاسای داخستن", ar: "الأساس المحاسبي المعتمد وربط القوائم وسياسة الإقفال" },
  cashFlowPolicy: { en: "Approved cash-flow method, activity classifications and reconciliation", ckb: "شێوازی پەسەندکراوی ڕەوتی نەقد، پۆلێنکردنی چالاکی و یەکلاکردنەوە", ar: "طريقة التدفقات النقدية المعتمدة وتصنيفات الأنشطة والتسوية" },
  funds: { en: "Approved fund/restricted-resource and net-asset treatment", ckb: "مامەڵەی پەسەندکراوی سندوق/سەرچاوەی سنووردار و سامانە پاکەکان", ar: "المعالجة المعتمدة للصناديق والموارد المقيدة وصافي الأصول" },
  revenueMap: { en: "Approved revenue and other-income account mapping", ckb: "نەخشەی پەسەندکراوی هەژماری داهات و داهاتی تر", ar: "ربط حسابات الإيرادات والإيرادات الأخرى المعتمد" },
  fiscalCalendar: { en: "Approved fiscal-year, quarter and comparative-period boundaries", ckb: "سنووری پەسەندکراوی ساڵی دارایی، چارەک و ماوەی بەراورد", ar: "حدود السنة المالية والربع وفترات المقارنة المعتمدة" },
  currency: { en: "Journal currency, approved exchange-rate linkage and rounding policy", ckb: "دراوی ژوورەوە، بەستەری نرخی ئاڵوگۆڕ و یاسای خڕکردنەوە", ar: "عملة القيد وربط سعر الصرف المعتمد وسياسة التقريب" },
  auditCoverage: { en: "Complete approved audit-event coverage, retention and redaction policy", ckb: "پۆششی تەواوی ڕووداوی وردبینی، ماوەی پاراستن و یاسای سڕینەوە", ar: "تغطية أحداث التدقيق المعتمدة وسياسة الاحتفاظ والتنقيح" },
  roleHistory: { en: "Audited role/permission assignments and delegated-authority history", ckb: "مێژووی تۆمارکراوی دیاریکردنی ڕۆڵ/مۆڵەت و دەسەڵاتی جێگرەوە", ar: "سجل تعيينات الأدوار والصلاحيات المفوضة المدقق" },
  riskRules: { en: "Approved risk indicators, thresholds, owners and response rules", ckb: "پێوەری مەترسی، سنوور، خاوەن و یاسای وەڵامی پەسەندکراو", ar: "مؤشرات المخاطر والحدود والمسؤولون وقواعد الاستجابة المعتمدة" },
  obligations: { en: "Authoritative receivable, payable and commitment lifecycle records", ckb: "تۆماری فەرمی قەرزی وەرگرتن، پارەدان و پابەندبوون", ar: "سجلات دورة الذمم المدينة والدائنة والارتباطات المعتمدة" },
  organization: { en: "Approved organizational taxonomy, effective dates and posting attribution", ckb: "پۆلێنکردنی پەسەندکراوی ڕێکخراو، بەرواری کاریگەری و دیاریکردنی ژوورەوە", ar: "التصنيف التنظيمي المعتمد وتواريخ السريان وإسناد القيود" },
  plannedBudget: { en: "Verified relationship between planned budget year and ledger date scope", ckb: "بەستەری پشتڕاستکراوی ساڵی بودجەی پلاندانراو و ماوەی بەرواری کتێبی", ar: "العلاقة المتحقق منها بين سنة الموازنة المخططة ونطاق تواريخ الأستاذ" },
} as const;

const reportSeeds: readonly ReportSeed[] = [
  ["income-statement", "Income Statement / Statement of Financial Performance", "ڕاپۆرتی داهات و خەرجی / ئەدای دارایی", "قائمة الإيرادات والمصروفات / الأداء المالي", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "accountingBasis", "revenueMap", "funds", "opening", "currency"]],
  ["balance-sheet", "Balance Sheet / Statement of Financial Position", "باڵانسی گشتی / دۆخی دارایی", "الميزانية العمومية / المركز المالي", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["journal", "coa", "opening", "accountingBasis", "funds", "currency"]],
  ["cash-flow-statement", "Cash Flow Statement", "ڕاپۆرتی ڕەوتی نەقد", "قائمة التدفقات النقدية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["cash", "cashFlowPolicy", "currency"]],
  ["trial-balance", "Trial Balance", "باڵانسی تاقیکردنەوە", "ميزان المراجعة", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "opening", "currency"]],
  ["general-ledger", "General Ledger", "کتێبی گشتی", "دفتر الأستاذ العام", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["account-activity", "Account Activity", "چالاکی هەژمار", "حركة الحساب", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["journal-entries", "Journal Entries Report", "ڕاپۆرتی ژوورەوە ژمێریارییەکان", "تقرير قيود اليومية", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "periods"]],
  ["posted-transactions", "Posted Transactions", "مامەڵە پەسەندکراوەکان", "العمليات المرحلة", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["account-balances", "Account Balances", "باڵانسی هەژمارەکان", "أرصدة الحسابات", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "opening"]],
  ["monthly-account-summary", "Monthly Account Summary", "پوختەی مانگانەی هەژمار", "ملخص الحساب الشهري", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["annual-account-summary", "Annual Account Summary", "پوختەی ساڵانەی هەژمار", "ملخص الحساب السنوي", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa", "fiscalCalendar"]],
  ["debit-credit-analysis", "Debit and Credit Analysis", "شیکردنەوەی قەرز و کرێدیت", "تحليل المدين والدائن", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["unposted-journals", "Unposted Journals", "ژوورەوە پەسەند نەکراوەکان", "القيود غير المرحلة", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal"]],
  ["period-closing-report", "Accounting Period Closing Report", "ڕاپۆرتی داخستنی ماوەی ژمێریاری", "تقرير إقفال الفترة المحاسبية", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["periods", "journal", "audit"]],
  ["tuition-revenue", "Tuition Revenue", "داهاتی کرێی خوێندن", "إيرادات الرسوم الدراسية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentCharges", "revenueMap"]],
  ["student-outstanding-balances", "Student Outstanding Balances", "باڵانسی قەرزی خوێندکاران", "الأرصدة المستحقة على الطلبة", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentAccounts", "studentCharges", "studentPayments"]],
  ["installment-collection", "Installment Collection", "کۆکردنەوەی قسط", "تحصيل الأقساط", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["installments", "studentPayments"]],
  ["scholarship-expenditure", "Scholarship Expenditure", "خەرجی بورسیە", "مصروفات المنح الدراسية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["scholarships", "studentPayments"]],
  ["student-payment-history", "Student Payment History", "مێژووی پارەدانی خوێندکار", "سجل مدفوعات الطالب", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentAccounts", "studentPayments"]],
  ["revenue-by-faculty", "Revenue by Faculty", "داهات بەپێی کۆلێژ", "الإيرادات حسب الكلية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentCharges", "faculty", "organization"]],
  ["revenue-by-department", "Revenue by Department", "داهات بەپێی بەش", "الإيرادات حسب القسم", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentCharges", "department", "organization"]],
  ["revenue-by-academic-year", "Revenue by Academic Year", "داهات بەپێی ساڵی ئەکادیمی", "الإيرادات حسب السنة الأكاديمية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["studentCharges", "academicYear"]],
  ["other-income", "Other Income", "داهاتی تر", "الإيرادات الأخرى", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["journal", "coa", "revenueMap"]],
  ["expenses-by-category", "Expenses by Category", "خەرجی بەپێی جۆر", "المصروفات حسب الفئة", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "expenseCategories"]],
  ["expenses-by-department", "Expenses by Department", "خەرجی بەپێی بەش", "المصروفات حسب القسم", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["journal", "department", "organization"]],
  ["supplier-payments", "Supplier Payments", "پارەدانی دابینکەر", "مدفوعات الموردين", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["supplierInvoices", "supplierPayments"]],
  ["purchase-orders", "Purchase Orders Register", "تۆماری داواکارییەکانی کڕین", "سجل أوامر الشراء", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["supplierPo"]],
  ["procurement-spending", "Procurement Spending", "خەرجییەکانی کڕین", "إنفاق المشتريات", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["poLines", "supplierInvoices", "supplierPayments"]],
  ["outstanding-supplier-liabilities", "Outstanding Supplier Liabilities", "قەرزی ماوەی دابینکەران", "التزامات الموردين القائمة", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["supplierInvoices"]],
  ["monthly-expense-comparison", "Monthly Expense Comparison", "بەراوردی مانگانەی خەرجی", "مقارنة المصروفات الشهرية", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "coa"]],
  ["annual-expense-comparison", "Annual Expense Comparison", "بەراوردی ساڵانەی خەرجی", "مقارنة المصروفات السنوية", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "fiscalCalendar", "currency"]],
  ["approved-budget", "Approved Budget", "بودجەی پەسەندکراو", "الموازنة المعتمدة", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["budgetPlan", "budgetApproval"]],
  ["planned-vs-actual", "Planned vs Actual", "بەراوردی پلاندانراو بە ڕاستەقینە", "المخطط مقابل الفعلي", "PARTIALLY_IMPLEMENTABLE", ["budgetPlan", "journal", "plannedBudget"]],
  ["budget-utilization", "Budget Utilization", "بەکارهێنانی بودجە", "استخدام الموازنة", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["budgetApproval", "budgetEvents"]],
  ["remaining-budget", "Remaining Budget", "بودجەی ماوە", "الموازنة المتبقية", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["budgetApproval", "budgetEvents"]],
  ["budget-variance", "Budget Variance", "جیاوازی بودجە", "انحراف الموازنة", "PARTIALLY_IMPLEMENTABLE", ["budgetPlan", "journal", "plannedBudget", "budgetApproval"]],
  ["departmental-budget-comparison", "Departmental Budget Comparison", "بەراوردی بودجەی بەشەکان", "مقارنة موازنات الأقسام", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["budgetPlan", "department", "organization"]],
  ["payroll-summary", "Payroll Summary", "پوختەی مووچە", "ملخص الرواتب", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll"]],
  ["salary-expenditure-by-department", "Salary Expenditure by Department", "خەرجی مووچە بەپێی بەش", "مصروفات الرواتب حسب القسم", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll", "employees", "department"]],
  ["benefits-and-allowances", "Benefits and Allowances", "سوود و پاداشتەکان", "المزايا والبدلات", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll", "payComponents"]],
  ["deductions", "Deductions", "لێبڕینەکان", "الاستقطاعات", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll", "payComponents"]],
  ["overtime", "Overtime", "کاری زیادە", "العمل الإضافي", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll", "payComponents"]],
  ["annual-staff-cost", "Annual Staff Cost", "تێچووی ساڵانەی کارمەندان", "تكلفة الموظفين السنوية", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["payroll", "employees", "payComponents"]],
  ["fixed-asset-register", "Fixed Asset Register", "تۆماری سامانی جێگیر", "سجل الأصول الثابتة", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister"]],
  ["asset-valuation", "Asset Valuation", "نرخاندنی سامان", "تقييم الأصول", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister", "assetValues"]],
  ["depreciation", "Depreciation", "خاوکردنەوەی سامان", "استهلاك الأصول", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister", "assetValues"]],
  ["asset-acquisitions", "Asset Acquisitions", "کڕینی سامان", "اقتناء الأصول", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister", "assetValues"]],
  ["asset-disposals", "Asset Disposals", "لەدەستدانی سامان", "استبعاد الأصول", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister", "assetValues"]],
  ["asset-distribution", "Asset Distribution", "دابەشکردنی سامان", "توزيع الأصول", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["assetRegister", "department", "organization"]],
  ["user-financial-activity", "User Financial Activity", "چالاکی داراییی بەکارهێنەر", "النشاط المالي للمستخدم", "PARTIALLY_IMPLEMENTABLE", ["audit", "auditCoverage"]],
  ["financial-changes-adjustments", "Financial Changes and Adjustments", "گۆڕانکاری و ڕێکخستنە دارایییەکان", "التغييرات والتسويات المالية", "PARTIALLY_IMPLEMENTABLE", ["audit", "journal", "auditCoverage"]],
  ["reversed-transactions", "Reversed Transactions", "مامەڵە ڕاستکراوەکان", "العمليات المعكوسة", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "audit"]],
  ["period-closing-reopening", "Period Closing and Reopening", "داخستن و کردنەوەی ماوە", "إقفال الفترة وإعادة فتحها", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["periods", "audit"]],
  ["authorization-approval-history", "Authorization and Approval History", "مێژووی دەسەڵات و پەسەندکردن", "سجل التفويض والموافقات", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["journal", "audit", "roleHistory"]],
  ["audit-trail", "Audit Trail", "شوێنپێی وردبینی", "مسار التدقيق", "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS", ["audit", "auditCoverage"]],
  ["monthly-financial-summary", "Monthly Financial Summary", "پوختەی مانگانەی دارایی", "الملخص المالي الشهري", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "currency", "opening"]],
  ["quarterly-financial-summary", "Quarterly Financial Summary", "پوختەی چارەکی دارایی", "الملخص المالي الفصلي", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "fiscalCalendar", "currency", "opening"]],
  ["annual-financial-summary", "Annual Financial Summary", "پوختەی ساڵانەی دارایی", "الملخص المالي السنوي", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "fiscalCalendar", "currency", "opening"]],
  ["revenue-vs-expenditure", "Revenue vs Expenditure", "بەراوردی داهات و خەرجی", "الإيرادات مقابل المصروفات", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "revenueMap", "currency"]],
  ["departmental-financial-performance", "Departmental Financial Performance", "ئەدای داراییی بەش", "الأداء المالي للقسم", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["journal", "department", "organization"]],
  ["financial-trends-comparisons", "Financial Trends and Comparisons", "ڕەوت و بەراوردی دارایی", "الاتجاهات والمقارنات المالية", "PARTIALLY_IMPLEMENTABLE", ["journal", "coa", "fiscalCalendar", "currency"]],
  ["outstanding-obligations", "Outstanding Obligations", "پابەندبوونە ماوەکان", "الالتزامات القائمة", "BLOCKED_BY_MISSING_SOURCE_MODULE", ["obligations"]],
  ["financial-risk-indicators", "Financial Risk Indicators", "نیشاندەرەکانی مەترسی دارایی", "مؤشرات المخاطر المالية", "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY", ["journal", "audit", "riskRules"]],
];

const groupFor = (number: number): ReportGroup => {
  if (number <= 4) return "financial_statements";
  if (number <= 14) return "general_ledger";
  if (number <= 23) return "revenue";
  if (number <= 31) return "expenses";
  if (number <= 37) return "budget";
  if (number <= 43) return "payroll";
  if (number <= 49) return "assets";
  if (number <= 55) return "audit";
  return "management";
};

const reportPermission: Record<ReportGroup, string> = {
  financial_statements: "reports.view_accounting",
  general_ledger: "reports.view_accounting",
  revenue: "reports.view_student_finance",
  expenses: "reports.view_accounting",
  budget: "reports.view_budget",
  payroll: "reports.view_payroll",
  assets: "reports.view_assets",
  audit: "reports.view_audit",
  management: "reports.view_accounting",
};

const reportExportPermission: Record<ReportGroup, string> = {
  financial_statements: "reports.export_accounting",
  general_ledger: "reports.export_accounting",
  revenue: "reports.export_student_finance",
  expenses: "reports.export_accounting",
  budget: "reports.export_budget",
  payroll: "reports.export_payroll",
  assets: "reports.export_assets",
  audit: "reports.export_audit",
  management: "reports.export_accounting",
};

const sourcePermission: Partial<Record<ReportGroup, string>> = {
  financial_statements: "accounting.view",
  general_ledger: "accounting.view",
  revenue: "student_finance.view",
  expenses: "accounting.view",
  budget: "budget.view",
  payroll: "payroll.view",
  assets: "assets.view",
  audit: "audit.view",
  management: "accounting.view",
};

const filterByGroup: Record<ReportGroup, readonly ReportFilterKey[]> = {
  financial_statements: ["start_date", "end_date", "account_id"],
  general_ledger: ["start_date", "end_date", "account_id", "period_id", "status"],
  revenue: ["start_date", "end_date", "financial_year"],
  expenses: ["start_date", "end_date", "account_id", "supplier_id"],
  budget: ["financial_year", "account_id"],
  payroll: ["start_date", "end_date", "financial_year"],
  assets: [],
  audit: ["start_date", "end_date", "action", "module", "user_id", "period_id"],
  management: ["start_date", "end_date", "period_id", "account_id"],
};

const supportedFilters: Partial<Record<number, readonly ReportFilterKey[]>> = {
  5: ["start_date", "end_date", "account_id"],
  6: ["start_date", "end_date", "account_id"],
  7: ["start_date", "end_date", "status"],
  8: ["start_date", "end_date", "account_id"],
  9: ["start_date", "end_date", "account_id"],
  10: ["start_date", "end_date", "account_id"],
  11: ["start_date", "end_date", "account_id"],
  12: ["start_date", "end_date", "account_id"],
  13: ["start_date", "end_date", "status"],
  14: ["period_id", "start_date", "end_date", "status"],
  24: ["start_date", "end_date", "account_id"],
  27: ["start_date", "end_date", "supplier_id", "status"],
  30: ["start_date", "end_date", "account_id"],
  31: ["start_date", "end_date", "account_id"],
  33: ["financial_year", "account_id"],
  36: ["financial_year", "account_id"],
  50: ["start_date", "end_date", "module", "action", "user_id"],
  51: ["start_date", "end_date", "module", "action", "user_id"],
  52: ["start_date", "end_date", "account_id"],
  53: ["period_id", "start_date", "end_date", "action"],
  54: ["start_date", "end_date", "module", "action", "user_id"],
  55: ["start_date", "end_date", "module", "action", "user_id"],
  56: ["start_date", "end_date", "account_id"],
  57: ["start_date", "end_date", "account_id"],
  58: ["start_date", "end_date", "account_id"],
  59: ["start_date", "end_date", "account_id"],
  61: ["start_date", "end_date", "account_id"],
};

const descriptionLead: Record<ReportLocale, string> = {
  en: "A read-only view of authorized source records. Results are limited to the scope and accounting caveats shown with this report.",
  ckb: "پیشاندانی تەنهاخوێندنەوەی تۆمارە دەسەڵاتپێدراوە سەرچاوەکانە. ئەنجامەکان بە سنوور و تێبینییە ژمێریارییەکانی ئەم ڕاپۆرتەوە سنووردارن.",
  ar: "عرض للقراءة فقط للسجلات المصدرية المصرح بها. تقتصر النتائج على النطاق والتحفظات المحاسبية المعروضة مع هذا التقرير.",
};

const partialNote: Record<ReportLocale, string> = {
  en: "Partial or provisional output. It is not a complete or officially approved financial statement.",
  ckb: "دەرئەنجامی بەشێکی یان کاتییە؛ ڕاپۆرتێکی دارایی تەواو یان پەسەندکراوی فەرمی نییە.",
  ar: "نتيجة جزئية أو أولية؛ وليست قائمة مالية كاملة أو معتمدة رسمياً.",
};

const blockedNote: Record<ReportLocale, string> = {
  en: "Unavailable until the listed source records or approved accounting policy exist. No financial figures are generated.",
  ckb: "تا تۆمارە سەرچاوەکان یان سیاسەتی ژمێریاریی پەسەندکراو نەبێت بەردەست نییە؛ هیچ ژمارەیەکی دارایی دروست ناکرێت.",
  ar: "غير متاح حتى تتوفر السجلات المصدرية أو السياسة المحاسبية المعتمدة المدرجة. لا تُنشأ أي أرقام مالية.",
};

const foundationNote: Record<ReportLocale, string> = {
  en: "Available only for the recorded source fields and filters listed here. It does not establish complete historical coverage, currency, or institutional approval.",
  ckb: "تەنها بۆ خانە و پاڵاوتنە تۆمارکراوەکانی سەرچاوەکە بەردەستە. تەواوی مێژوو، دراو یان پەسەندکردنی دامەزراوەیی پشتڕاست ناکاتەوە.",
  ar: "متاح فقط للحقول والمرشحات المصدرية المسجلة هنا. ولا يثبت اكتمال السجل التاريخي أو العملة أو الاعتماد المؤسسي.",
};

const partialLimitations: Partial<Record<number, LocalizedText>> = {
  1: { en: "Shows posted ledger movement on revenue and expense account types only. Account mapping, basis, fund treatment, closing and complete history are not certified; this is not an approved Income Statement.", ckb: "تەنها جوڵەی پەسەندکراوی کتێبی هەژماری داهات و خەرجی پیشان دەدات. نەخشە، بنەما، سندوق، داخستن و تەواوی مێژوو پشتڕاست نەکراون؛ ئەمە ڕاپۆرتی داهاتی پەسەندکراو نییە.", ar: "يعرض حركة الأستاذ المرحلة لحسابات الإيرادات والمصروفات فقط. لم يتم اعتماد الربط أو الأساس أو معالجة الصناديق أو الإقفال أو اكتمال السجل؛ وهذه ليست قائمة دخل معتمدة." },
  4: { en: "Shows posted-journal movement only. Opening balances and complete historical coverage are unverified, so this is not a complete or official Trial Balance.", ckb: "تەنها جوڵەی ژوورەوەی پەسەندکراو پیشان دەدات. باڵانسی سەرەتایی و تەواوی مێژوو پشتڕاست نەکراون؛ بۆیە باڵانسی تاقیکردنەوەی تەواو یان فەرمی نییە.", ar: "يعرض حركة القيود المرحلة فقط. لم يتم التحقق من الأرصدة الافتتاحية أو اكتمال السجل؛ لذلك ليس ميزان مراجعة كاملاً أو رسمياً." },
  9: { en: "Displays recorded posted movement by account, not an as-of balance. Complete inception history and opening balances are not established.", ckb: "جوڵەی پەسەندکراوی تۆمارکراو بەپێی هەژمار پیشان دەدات، نەک باڵانس لە بەروارێکدا. مێژووی تەواو و باڵانسی سەرەتایی پشتڕاست نەکراون.", ar: "يعرض الحركة المرحلة المسجلة حسب الحساب، وليس رصيداً في تاريخ محدد. لم يتم إثبات اكتمال السجل منذ بدايته أو الأرصدة الافتتاحية." },
  24: { en: "Groups posted expense-account movement by chart-of-accounts entry. It does not represent invoice, procurement category, liability or paid expense records.", ckb: "جوڵەی پەسەندکراوی هەژماری خەرجی بەپێی هەژماری نەخشەکە گرووپ دەکات. فاکتوور، جۆری کڕین، قەرز یان خەرجی پارەدراو ناگەیەنێت.", ar: "يجمع حركة حسابات المصروفات المرحلة حسب دليل الحسابات. ولا يمثل فواتير أو فئات مشتريات أو التزامات أو مصروفات مدفوعة." },
  31: { en: "Compares posted expense-account movements by calendar year only. Fiscal-year alignment, comparable currencies, full expense sources and approved account mapping are unresolved.", ckb: "جوڵەی هەژماری خەرجیی پەسەندکراو تەنها بەپێی ساڵی ساڵنامەیی بەراورد دەکات. ساڵی دارایی، دراوی هاوشێوە و سەرچاوەی تەواوی خەرجی دیاری نەکراون.", ar: "يقارن حركة حسابات المصروفات المرحلة حسب السنة الميلادية فقط. لم تُحدد مواءمة السنة المالية أو العملات المقارنة أو مصادر المصروفات الكاملة أو ربط الحسابات المعتمد." },
  33: { en: "Planned budget rows are not approved budgets. Any ledger movement comparison is provisional; matching basis, period alignment and expenditure definitions remain unapproved.", ckb: "هێڵی بودجەی پلاندانراو بودجەی پەسەندکراو نییە. بەراوردی جوڵەی کتێب تەنها کاتییە؛ بنەمای هاوتاکردن و ماوە و پێناسەی خەرجی پەسەند نەکراون.", ar: "بنود الموازنة المخططة ليست موازنات معتمدة. وأي مقارنة بحركة الأستاذ أولية؛ لم يعتمد أساس المطابقة أو مواءمة الفترات أو تعريف الإنفاق." },
  36: { en: "A numerical difference between planned rows and posted expense movement is provisional, not an approved budget variance; budget authorization and comparison rules are missing.", ckb: "جیاوازی ژمارەیی نێوان بودجەی پلاندانراو و جوڵەی خەرجی تەنها کاتییە، نەک جیاوازیی پەسەندکراوی بودجە؛ مۆڵەت و یاسای بەراورد نییە.", ar: "الفرق العددي بين البنود المخططة وحركة المصروفات المرحلة أولي وليس انحرافاً معتمداً؛ إذ تغيب صلاحية الموازنة وقواعد المقارنة." },
  50: { en: "Shows only audit events that were actually recorded. It cannot establish complete financial activity or reconstruct unlogged actions.", ckb: "تەنها ڕووداوەکانی وردبینیی تۆمارکراو پیشان دەدات. چالاکیی داراییی تەواو یان کردارە تۆمارنەکراوەکان ناسەلمێنێت.", ar: "يعرض أحداث التدقيق المسجلة فعلياً فقط. ولا يثبت النشاط المالي الكامل أو يعيد بناء الإجراءات غير المسجلة." },
  51: { en: "Shows only captured change events and their non-sensitive event metadata. Missing audit producers, retention and redaction policy prevent a complete adjustment history.", ckb: "تەنها ڕووداوی گۆڕانی تۆمارکراو و زانیاریی ناحەساسی ڕووداو پیشان دەدات. تۆمارکەری ڕووداو و پاراستن و سڕینەوەی زانیاری تەواو نییە.", ar: "يعرض أحداث التغيير المسجلة وبياناتها غير الحساسة فقط. غياب بعض مصادر التدقيق وسياسة الاحتفاظ والتنقيح يمنع سجل تسويات كاملاً." },
  56: { en: "Summarizes recorded posted revenue/expense account movement. Currency, opening history, approved mapping and formal statement basis are unverified.", ckb: "پوختەی جوڵەی پەسەندکراوی هەژماری داهات/خەرجی تۆمارکراوە. دراو، مێژووی سەرەتایی، نەخشە و بنەمای فەرمی پشتڕاست نەکراون.", ar: "يلخص حركة حسابات الإيرادات والمصروفات المرحلة المسجلة. لم يتم التحقق من العملة أو سجل الافتتاح أو الربط المعتمد أو أساس القوائم الرسمي." },
  57: { en: "Quarterly figures use stored accounting periods only where their boundaries exist; no approved fiscal-quarter definition, currency or complete history is established.", ckb: "ژمارەی چارەک تەنها ئەو ماوە ژمێریارییانە بەکاردەهێنێت کە سنووریان تۆمارکراوە؛ پێناسەی چارەکی دارایی و دراو دیاری نەکراون.", ar: "تستخدم أرقام الربع الفترات المحاسبية المسجلة حيث تتوفر حدودها فقط؛ ولم يعتمد تعريف الربع المالي أو العملة أو اكتمال السجل." },
  58: { en: "Summarizes posted movement by calendar year, not an approved fiscal year or complete annual financial statement; currency and history remain unverified.", ckb: "جوڵەی پەسەندکراو بەپێی ساڵی ساڵنامەیی پوختە دەکات، نەک ساڵی دارایی یان ڕاپۆرتی ساڵانەی تەواو؛ دراو و مێژوو پشتڕاست نەکراون.", ar: "يلخص الحركة المرحلة حسب السنة الميلادية، وليس السنة المالية المعتمدة أو قائمة سنوية كاملة؛ وما زالت العملة والسجل غير متحقق منهما." },
  59: { en: "Compares posted revenue and expense account movement only. It is not a cash result, complete statement, or certified comparison across currencies.", ckb: "تەنها جوڵەی هەژماری داهات و خەرجی بەراورد دەکات. ئەنجامی نەقد، ڕاپۆرتی تەواو یان بەراوردی پەسەندکراوی دراو نییە.", ar: "يقارن حركة حسابات الإيرادات والمصروفات المرحلة فقط. ولا يمثل نتيجة نقدية أو قائمة كاملة أو مقارنة معتمدة بين العملات." },
  61: { en: "Trend output is limited to comparable recorded posted-ledger periods selected by the user. Missing history, currency and account-mapping certification can make periods non-comparable.", ckb: "ڕەوت تەنها ماوە تۆمارکراوە پەسەندکراوە بەراوردپذیرەکانی هەڵبژێردراوی بەکارهێنەر دەگرێتەوە. مێژوو، دراو و نەخشەی پەسەندکراو پشتڕاست نییە.", ar: "يقتصر الاتجاه على فترات الأستاذ المرحلة المسجلة والقابلة للمقارنة التي يحددها المستخدم. وقد يجعل نقص السجل أو العملة أو اعتماد ربط الحسابات الفترات غير قابلة للمقارنة." },
};

const foundationLimitations: Partial<Record<number, LocalizedText>> = {
  7: { en: "This register can include draft, submitted, posted and reversed journal headers; every row carries its actual lifecycle status. It is not a posted-only actuals summary.", ckb: "ئەم تۆمارە دەتوانێت سەری ژوورەوەی ڕەشنووس، نێردراو، پەسەندکراو و هەڵوەشێنراو لەخۆبگرێت؛ هەر هێڵێک دۆخی ڕاستەقینەی خۆی هەیە. پوختەی ڕاستەقینەی پەسەندکراو نییە.", ar: "قد يتضمن هذا السجل قيوداً مسودة ومرسلة ومرحلة ومعكوسة؛ وتظهر الحالة الفعلية لكل صف. وليس ملخصاً للفعلي المرحل فقط." },
  11: { en: "Groups posted movement by calendar year. It does not assert University fiscal-year boundaries or a complete annual account balance.", ckb: "جوڵەی پەسەندکراو بەپێی ساڵی ساڵنامەیی گرووپ دەکات. سنووری ساڵی دارایی زانکۆ یان باڵانسی تەواوی ساڵانە پشتڕاست ناکاتەوە.", ar: "يجمع الحركة المرحلة حسب السنة الميلادية. ولا يثبت حدود السنة المالية للجامعة أو رصيداً سنوياً كاملاً." },
  13: { en: "Draft and submitted journals are operational records only. Their amounts are not included in posted actuals or financial statements.", ckb: "ژوورەوەی ڕەشنووس و نێردراو تەنها تۆماری کارگێڕین. بڕەکانیان لە ڕاستەقینەی پەسەندکراو و ڕاپۆرتی دارایی ناخرێنە ژمێر.", ar: "القيود المسودة والمرسلة سجلات تشغيلية فقط. ولا تدخل مبالغها في الفعلي المرحل أو القوائم المالية." },
  14: { en: "Shows current stored period state and counts; it does not reconstruct every close, lock or reopen event unless that event was captured in audit_logs.", ckb: "دۆخی ئێستای ماوە و ژمارەی تۆمارکراو پیشان دەدات؛ هەموو ڕووداوی داخستن، قفڵکردن یان کردنەوە دووبارە دروست ناکاتەوە ئەگەر لە audit_logs تۆمار نەکرابێت.", ar: "يعرض حالة الفترة الحالية والأعداد المسجلة؛ ولا يعيد بناء كل أحداث الإقفال أو القفل أو إعادة الفتح ما لم تكن مسجلة في audit_logs." },
  27: { en: "This is a factual purchase-order header register only. The schema has no PO lines or total amount; no spending, liability or payment totals are produced.", ckb: "ئەمە تەنها تۆماری ڕاستەقینەی سەری داواکاریی کڕینە. لە شێما هێڵ یان کۆی بڕی داواکاری نییە؛ کۆی خەرجی، قەرز یان پارەدان دروست ناکرێت.", ar: "هذا سجل واقعي لرؤوس أوامر الشراء فقط. لا تحتوي البنية على بنود أو إجمالي للأمر؛ لذلك لا تُنتج إجماليات إنفاق أو التزامات أو مدفوعات." },
  30: { en: "Compares posted expense-account movement by calendar month. This is not invoice, commitment or supplier-spending data and does not define fiscal months.", ckb: "جوڵەی پەسەندکراوی هەژماری خەرجی بەپێی مانگی ساڵنامەیی بەراورد دەکات. داتای فاکتوور، پابەندبوون یان خەرجی دابینکەر نییە و مانگی دارایی دیاری ناکات.", ar: "يقارن حركة حساب المصروفات المرحلة حسب الشهر الميلادي. ولا يمثل بيانات فواتير أو ارتباطات أو إنفاق موردين، ولا يحدد الأشهر المالية." },
  52: { en: "Lists corrective journals linked to originals. Draft/submitted corrections are shown as operational only; posted-only totals exclude them until posting. The original posted journal remains in its own date and is not suppressed.", ckb: "ژوورەوەی ڕاستکردنەوە بەستراو بە سەرچاوەکانیان پیشان دەدات. ڕاستکردنەوەی ڕەشنووس/نێردراو تەنها کارگێڕییە و لە کۆی پەسەندکراو ناخرێت تا پەسەند بکرێت. ژوورەوەی سەرەکی لە بەرواری خۆی دەمێنێتەوە.", ar: "يعرض القيود التصحيحية المرتبطة بالأصل. تظهر التصحيحات المسودة أو المرسلة كسجلات تشغيلية فقط ولا تدخل الإجماليات المرحّلة حتى ترحيلها. ويبقى القيد الأصلي في تاريخه دون إخفاء." },
  53: { en: "Shows only recorded period-transition audit events. Current period state is separately available in the Accounting Period Closing Report; unlogged transitions cannot be reconstructed.", ckb: "تەنها ڕووداوە تۆمارکراوەکانی گۆڕانی ماوە پیشان دەدات. دۆخی ئێستا لە ڕاپۆرتی داخستنی ماوەدا جیاوازە؛ گۆڕانی تۆمارنەکراو دووبارە دروست ناکرێتەوە.", ar: "يعرض أحداث انتقال الفترات المسجلة فقط. وتظهر الحالة الحالية في تقرير إقفال الفترة؛ ولا يمكن إعادة بناء الانتقالات غير المسجلة." },
  54: { en: "Limited to recorded audit events in the accounting/authorization/roles modules. It does not establish comprehensive permission assignment, delegation or approval history.", ckb: "سنووردارە بە ڕووداوە تۆمارکراوەکانی مۆدیولی ژمێریاری/دەسەڵات/ڕۆڵ. مێژووی تەواوی مۆڵەت، جێگرەوە یان پەسەندکردن ناسەلمێنێت.", ar: "يقتصر على أحداث التدقيق المسجلة في وحدات المحاسبة والتفويض والأدوار. ولا يثبت سجلاً شاملاً لتعيين الصلاحيات أو التفويض أو الموافقات." },
  55: { en: "Shows captured audit event metadata only; sensitive old/new JSON values are omitted. Coverage, retention and redaction are not certified as complete.", ckb: "تەنها زانیاریی ڕووداوی وردبینیی تۆمارکراو پیشان دەدات؛ نرخی JSONی کۆن/نوێی هەستیار لابراون. تەواوی پۆششی، پاراستن و سڕینەوە پشتڕاست نەکراوەتەوە.", ar: "يعرض بيانات أحداث التدقيق المسجلة فقط؛ وتم حذف قيم JSON القديمة والجديدة الحساسة. ولم يتم اعتماد اكتمال التغطية أو الاحتفاظ أو التنقيح." },
};

function localizedDependencies(keys: readonly DependencyKey[]): LocalizedText[] {
  return keys.map((key) => dependencyText[key]);
}

function availability(feasibility: ReportFeasibility) {
  return feasibility === "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS"
    ? "available" as const
    : feasibility === "PARTIALLY_IMPLEMENTABLE" ? "partial" as const : "unavailable" as const;
}

export const REPORT_CATALOG: readonly ReportDefinition[] = reportSeeds.map((seed, index) => {
  const [slug, english, sorani, arabic, feasibility, depKeys] = seed;
  const number = index + 1;
  const group = groupFor(number);
  const title = { en: english, ckb: sorani, ar: arabic };
  const outputFormats = feasibility.startsWith("BLOCKED_") ? [] : ["pdf", "xlsx"] as const;
  const hasDataQuery = !feasibility.startsWith("BLOCKED_");
  const requiredPermissions = [reportPermission[group], sourcePermission[group], ...([33, 36, 52].includes(number) ? ["accounting.view"] : [])].filter((permission): permission is string => Boolean(permission));
  const description: LocalizedText = {
    en: `${english}. ${descriptionLead.en}`,
    ckb: `${sorani}. ${descriptionLead.ckb}`,
    ar: `${arabic}. ${descriptionLead.ar}`,
  };
  const limiting = partialLimitations[number] ?? foundationLimitations[number] ?? (feasibility === "PARTIALLY_IMPLEMENTABLE" ? partialNote : feasibility === "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS" ? foundationNote : blockedNote);
  return {
    number,
    id: `financial-${String(number).padStart(2, "0")}-${slug}`,
    group,
    title,
    description,
    feasibility,
    availability: availability(feasibility),
    dependencies: localizedDependencies(depKeys),
    limitations: limiting,
    requiredPermissions,
    requiredExportPermission: number === 13 ? "reports.export_operational" : reportExportPermission[group],
    filters: supportedFilters[number] ?? (hasDataQuery ? filterByGroup[group] : []),
    outputFormats,
    drillDown: [5, 6, 7, 8, 52].includes(number),
    querySupported: hasDataQuery,
  } satisfies ReportDefinition;
});

export const REPORT_BY_ID = new Map(REPORT_CATALOG.map((definition) => [definition.id, definition]));

export const REPORT_BY_NUMBER = new Map(REPORT_CATALOG.map((definition) => [definition.number, definition]));

export function localize<T extends LocalizedText>(value: T, locale: ReportLocale): string {
  return value[locale];
}

export function isReportLocale(value: string): value is ReportLocale {
  return value === "en" || value === "ckb" || value === "ar";
}
