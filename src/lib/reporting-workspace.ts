import { brandCopy, PRINT_BRAND_CSS, printBrandMarks } from "@/src/lib/brand";
import { isStatementNumber, statementSetups, statementUsesAsOf } from "@/src/lib/reports/statement-setup";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";

export type ReportLanguage = "EN" | "KU" | "AR";
export type ReportDomain = "accounting" | "audit" | "budget" | "procurement" | "student_finance" | "payroll" | "assets";
type Localized = readonly [string, string, string];
export const tReport = (value: Localized, language: string) => value[language === "KU" ? 1 : language === "AR" ? 2 : 0];

const accounting = ["account_code","account_name","account_type","debit","credit","net_movement"] as const;
const posted = ["date","journal_number","account_code","account_name","journal_description","debit","credit"] as const;
const budget = ["planned_year","account_code","account_name","planned_amount","posted_expense","provisional_difference"] as const;
const audit = ["created_at","module","action","table_name","record_id","description"] as const;

export type Register = {
  n: number; domain: ReportDomain; name: Localized; columns: readonly string[];
  slug: string; source?: readonly string[]; provisional?: boolean; operational?: boolean; note?: Localized;
};

const statementNote = ["Shows an independently approved, dated version. Set up missing periods under Settings & Users → Financial report setup.","وەشانێکی بەرواردار و پەسەندکراوی سەربەخۆ پیشان دەدات. ماوە ونبووەکان لە ڕێکخستنی ڕاپۆرتە داراییەکان دابنێ.","يعرض إصداراً مؤرخاً ومعتمداً بمراجعة مستقلة. أعدّ الفترات الناقصة في إعداد التقارير المالية."] as const;
const statementColumns = {
  2:["section","statement_line","currency","amount"],
  3:["section","statement_line","currency","amount"],
  60:["organization","unit_code","currency","revenue","expense","net_result"],
  62:["category","currency","records","gross_amount","settled_amount","outstanding_amount"],
  63:["indicator_code","indicator","indicator_unit","observed","comparison","threshold","threshold_breached","owner_reference","response"],
} as const;
const approvedStatements: Register[] = ([2,3,60,62,63] as const).map(n=>({
  n,domain:"accounting",slug:"approved-statement",name:statementSetups[n].title,columns:[...statementColumns[n],"statement_version"],note:statementNote,
}));
const statementValues:Record<string,Localized>={
 assets:["Assets","سامانەکان","الأصول"],liabilities:["Liabilities","پابەندییەکان","الالتزامات"],
 net_assets:["Net assets / equity","سامانەی پاک / مافی خاوەندارێتی","صافي الأصول / حقوق الملكية"],
 unclosed_result:["Unclosed result","ئەنجامی داخراونەبوو","النتيجة غير المقفلة"],
 opening_cash:["Opening cash","نەقدینەی سەرەتا","النقد الافتتاحي"], cash_activity:["Cash activity","چالاکیی نەقدینە","النشاط النقدي"],
 net_result:["Posted result","ئەنجامی تۆمارکراو","النتيجة المرحلة"], operating_adjustment:["Operating adjustment","ڕێکخستنی کارپێکردن","تسوية تشغيلية"],
 net_operating_cash:["Net operating cash","نەقدینەی پاکی کارپێکردن","صافي النقد التشغيلي"],
 cash_change:["Net cash movement","جوڵەی پاکی نەقدینە","صافي حركة النقد"],closing_cash:["Closing cash","نەقدینەی کۆتایی","النقد الختامي"],
 true:["Yes","بەڵێ","نعم"], false:["No","نەخێر","لا"],
};

// Each label describes the actual SQL output, not an unverified statutory statement.
const budgetSnapshot = ["financial_year","organization","account_code","account_name","currency","allocated","reserved","committed","spent","available","closed"] as const;
const payrollTotals = ["period_name","date","event","organization","currency","employee_count","gross_pay","deductions","net_pay","employer_contributions","staff_cost"] as const;
const assetFields = ["asset_tag","asset_name","category","date","currency"] as const;
const invoices = ["date_basis","date","transaction_date","confirmation_date","journal_date","invoice","po_number","supplier_name",
  "reference","event","currency","amount","journal_currency","journal_amount","journal_status"] as const;
export const settlementDateBases = {
  accounting:["Accounting date","بەرواری ژمێریاری","التاريخ المحاسبي"],
  transaction:["Payment or return date","بەرواری پارەدان یان گەڕاندنەوە","تاريخ الدفع أو الإرجاع"],
  confirmation:["Confirmation date","بەرواری پشتڕاستکردنەوە","تاريخ التأكيد"],
} as const;
export const isSettlementDateReport=(n:number)=>n===26||n===28;
const settledOnly:Localized=[
 "Settlements stay on their original date. Reversals appear as negative movements on the reversal date. No employee-level details or journal posting status are shown.",
 "یەکلاکردنەوەکان بە بەروارە سەرەتاییەکەیان دەمێننەوە. پێچەوانەکردنەوەکان بە بڕی نەرێنی لە بەرواری خۆیان پیشان دەدرێن. وردەکاریی کارمەند یان دۆخی تۆمارکردنی ژمێریاری پیشان نادرێت.",
 "تبقى التسويات بتاريخها الأصلي، وتظهر القيود المعكوسة كحركات سالبة في تاريخ العكس. لا تظهر تفاصيل الموظفين أو حالة الترحيل المحاسبي.",
];
const budgetCurrent:Localized=["Current approved allocation and spending counters for the selected financial year, separately by currency. Not a historic as-of statement.","ژمارەکانی بودجەی پەسەندکراو و خەرجیی ئێستا بۆ ساڵی هەڵبژێردراو، بە جیا بەپێی دراو.","أرصدة التخصيص المعتمدة والإنفاق الحالية للسنة المختارة، مفصّلة حسب العملة؛ ليست كشفاً تاريخياً."];
const settlementOnly:Localized=[
 "Accounting-date view uses the journal date when linked, otherwise the payment or effective return date. Confirmed returns are negative; amounts in transaction currency and ledger currency are separate.",
 "بینینی ژمێریاری بەرواری تۆماری پەیوەندیدار بەکاردەهێنێت، ئەگەر نەبێت بەرواری پارەدان یان گەڕاندنەوە بەکاردێت. گەڕاندنەوەی پشتڕاستکراو نەرێنییە؛ بڕەکانی دراوی مامەڵە و دراوی دەفتەر جیاوازن.",
 "يستخدم العرض المحاسبي تاريخ القيد المرتبط، وإلا تاريخ الدفع أو الإرجاع الفعلي. المرتجعات المؤكدة سالبة، وتُعرض مبالغ عملة المعاملة وعملة الأستاذ منفصلة.",
];
const expensesBooked:Localized=["Includes approved expenses with a recorded budget allocation and organizational unit only; not a cash or department-wide liability statement.","تەنها خەرجیی پەسەندکراو بە بودجە و یەکەی تۆمارکراو؛ نەک بەیاننامەی لایەنی نەقد.","يشمل المصروفات المعتمدة ذات التخصيص والوحدة المسجلين فقط؛ لا يمثل كشفاً للنقد أو الالتزامات."];
const tuitionMovements:Localized=["Recorded Tuition receipts and effective monetary corrections by event date, using the fee schedule's recorded classification. Not total University revenue or accrued income.","پسوڵە و ڕاستکردنەوەی پارەیی کرێی خوێندن بەپێی بەرواری ڕووداو؛ نەک کۆی داهاتی زانکۆ.","إيصالات الرسوم وتصحيحاتها المالية الفعّالة حسب تاريخ الحدث وتصنيف الجدول المسجل؛ ليست إجمالي إيرادات الجامعة أو الإيراد المستحق."];
const historicalLedger:Localized=["Opening and closing amounts are computed from recorded posted journal lines only. Unrecorded historical opening balances are not assumed.","بڕی سەرەتایی و کۆتایی تەنها لە هێڵە تۆمارکراوەکانی دەفتەر هەژمار دەکرێت.","أرصدة الافتتاح والإقفال من القيود المرحلة المسجلة فقط، ولا تُفترض أرصدة تاريخية غير مسجلة."];
export const reportRegisters: readonly Register[] = [
  ...approvedStatements,
  {n:1, domain:"accounting",slug:"income-expense-movement",name:["Income & expense movements","جوڵەی داهات و خەرجی","حركة الإيرادات والمصروفات"],columns:accounting},
  {n:4, domain:"accounting",slug:"trial-movement",name:["Trial balance movements","جوڵەی ترازوی پشکنین","حركة ميزان المراجعة"],columns:accounting},
  {n:5, domain:"accounting",slug:"posted-journal-lines",name:["Posted journal lines","هێڵە تۆمارکراوەکانی ڕۆژنامە","سطور القيود المرحلة"],columns:posted},
  {n:7, domain:"accounting",slug:"journal-register",name:["Journal register","تۆماری ڕۆژنامە","سجل القيود"],columns:["entry_date","entry_number","description","status","line_count","debit","credit"]},
  {n:10,domain:"accounting",slug:"monthly-ledger",name:["Monthly ledger movements","جوڵەی مانگانەی دەفتەر","حركة دفتر الأستاذ الشهرية"],columns:["period",...accounting]},
  {n:11,domain:"accounting",slug:"annual-ledger",name:["Annual ledger movements","جوڵەی ساڵانەی دەفتەر","حركة دفتر الأستاذ السنوية"],columns:["period",...accounting]},
  {n:13,domain:"accounting",slug:"unposted-journals",name:["Unposted journals","ڕۆژنامە ڕانەگوازراوەکان","القيود غير المرحلة"],columns:["entry_date","entry_number","description","status","line_count"]},
  {n:14,domain:"accounting",slug:"period-register",name:["Accounting period register","تۆماری ماوەکانی ژمێریاری","سجل الفترات المحاسبية"],columns:["period_name","financial_year","start_date","end_date","status","posted_journals","pending_journals"]},
  {n:27,domain:"procurement",slug:"purchase-order-register",name:["Purchase order register","تۆماری فەرمانی کڕین","سجل أوامر الشراء"],columns:["order_date","po_number","supplier_code","supplier_name","status","description"]},
  {n:29,domain:"procurement",slug:"recorded-supplier-outstanding",name:["Recorded outstanding supplier invoices","فاکتورە ماوە تۆمارکراوەکانی دابینکەر","فواتير المورد المستحقة المسجلة"],columns:["invoice","po_number","supplier_name","due_date","currency","invoice_amount","settled_amount","reopened_amount","outstanding_amount"],source:["expenses.view"],operational:true,
    note:["As of the end date, including older open invoices. Confirmed reissues reopen the balance; permanent recoveries do not. In-flight payments do not count as settlements.","تا بەرواری کۆتایی، لەگەڵ فاکتورە کراوە کۆنەکان. دووبارە دەرکردنی پشتڕاستکراوە باڵانس دەکاتەوە.","حتى تاريخ النهاية، بما يشمل الفواتير السابقة المفتوحة. إعادة الإصدار المؤكدة تعيد فتح الرصيد، والمدفوعات الجارية ليست تسويات."]},
  {n:30,domain:"accounting",slug:"monthly-expenses",name:["Monthly posted expenses","خەرجییە تۆمارکراوەکانی مانگ","المصروفات المرحلة شهرياً"],columns:["period",...accounting]},
  {n:31,domain:"accounting",slug:"annual-expenses",name:["Annual posted expenses","خەرجییە تۆمارکراوەکانی ساڵ","المصروفات المرحلة سنوياً"],columns:["period",...accounting]},
  {n:33,domain:"budget",slug:"planned-expense-comparison",name:["Planned budget vs posted expenses","بودجەی پلانکراو بەرامبەر خەرجیی تۆمارکراو","الموازنة المخططة مقابل المصروفات المرحلة"],columns:budget,source:["accounting.view"],provisional:true},
  {n:50,domain:"audit",slug:"recorded-audit-events",name:["Recorded audit events","ڕووداوە تۆمارکراوەکانی وردبینی","أحداث التدقيق المسجلة"],columns:audit},
  {n:52,domain:"audit",slug:"reversal-journal-activity",name:["Journal reversal activity","جوڵەی پێچەوانەکردنەوەی ڕۆژنامە","نشاط عكس القيود"],columns:[...posted,"journal_status"],source:["accounting.view"]},
  {n:53,domain:"audit",slug:"accounting-period-activity",name:["Recorded accounting period activity","جوڵەی تۆمارکراوی ماوەی ژمێریاری","نشاط الفترات المحاسبية المسجل"],columns:audit},
  {n:54,domain:"audit",slug:"recorded-authorization-history",name:["Recorded authorization history","مێژووی تۆمارکراوی دەسەڵات","سجل الصلاحيات المسجل"],columns:audit},
  {n:56,domain:"accounting",slug:"monthly-income-expense",name:["Monthly income & expense movements","جوڵەی مانگانەی داهات و خەرجی","حركة الإيرادات والمصروفات الشهرية"],columns:["period",...accounting]},
  {n:57,domain:"accounting",slug:"quarterly-income-expense",name:["Quarterly income & expense movements","جوڵەی وەرزی داهات و خەرجی","حركة الإيرادات والمصروفات ربع السنوية"],columns:["period",...accounting]},
  {n:58,domain:"accounting",slug:"annual-income-expense",name:["Annual income & expense movements","جوڵەی ساڵانەی داهات و خەرجی","حركة الإيرادات والمصروفات السنوية"],columns:["period",...accounting]},
  {n:6,domain:"accounting",slug:"account-activity",name:["Posted account activity","چالاکیی تۆمارکراوی هەژمار","حركة الحساب المرحلة"],columns:posted},
  {n:8,domain:"accounting",slug:"posted-transactions",name:["Posted transactions","مامەڵە گوازراوەکان","المعاملات المرحلة"],columns:posted},
  {n:9,domain:"accounting",slug:"recorded-account-balances",name:["Recorded opening and closing balances","باڵانسی سەرەتایی و کۆتایی تۆمارکراو","أرصدة الافتتاح والإقفال المسجلة"],columns:["account_code","account_name","account_type","opening_balance","debit","credit","closing_balance"],operational:true,note:historicalLedger},
  {n:12,domain:"accounting",slug:"debit-credit-analysis",name:["Posted debit and credit analysis","شیکردنەوەی قەرزدار و قەرزدەر","تحليل المدين والدائن المرحل"],columns:accounting},
  {n:15,domain:"student_finance",slug:"recorded-tuition-cash-movements",name:["Recorded Tuition collections and returns","کۆکردنەوە و گەڕاندنەوەی تۆمارکراوی کرێی خوێندن","تحصيلات الرسوم والمرتجعات المسجلة"],columns:["dimension","currency","collected_amount","corrected_amount","net_collected"],source:["tuition.view"],operational:true,note:tuitionMovements},
  {n:20,domain:"student_finance",slug:"tuition-collections-by-faculty",name:["Tuition collections by recorded faculty","کۆکردنەوەی کرێی خوێندن بەپێی کۆلێژی تۆمارکراو","تحصيلات الرسوم حسب الكلية المسجلة"],columns:["dimension","currency","collected_amount","corrected_amount","net_collected"],source:["tuition.view"],operational:true,note:tuitionMovements},
  {n:21,domain:"student_finance",slug:"tuition-collections-by-department",name:["Tuition collections by recorded department","کۆکردنەوەی کرێی خوێندن بەپێی بەشی تۆمارکراو","تحصيلات الرسوم حسب القسم المسجل"],columns:["dimension","currency","collected_amount","corrected_amount","net_collected"],source:["tuition.view"],operational:true,note:tuitionMovements},
  {n:22,domain:"student_finance",slug:"tuition-collections-by-academic-year",name:["Tuition collections by academic year","کۆکردنەوەی کرێی خوێندن بەپێی ساڵی خوێندن","تحصيلات الرسوم حسب السنة الأكاديمية"],columns:["dimension","currency","collected_amount","corrected_amount","net_collected"],source:["tuition.view"],operational:true,note:tuitionMovements},
  {n:18,domain:"student_finance",slug:"university-grant-disbursements",name:["Recorded university grant disbursements","پارەدانی یارمەتییە تۆمارکراوەکانی زانکۆ","صرف منح الجامعة المسجل"],columns:["date","program_code","program_name","payment_reference","currency","amount"],source:["student_grants.view"],operational:true,
     note:["Original gross university-paid disbursements only. See the Grant Payment Recoveries register for recoveries. This report does not prove ledger posting.","تەنها پارەدانە سەرەتاییەکانی زانکۆ؛ گەڕاندنەوە لە تۆماری گەڕاندنەوەی پارەدا ببینە. ئەم ڕاپۆرتە پۆستکردنی ژمێریاری پشتڕاست ناکاتەوە.","المدفوعات الأصلية الإجمالية من الجامعة فقط. تُعرض المبالغ المرتجعة في سجل الاسترداد. لا يثبت التقرير الترحيل المحاسبي."]},
  {n:23,domain:"accounting",slug:"approved-other-income-mapping",name:["Other income from approved mappings","داهاتی تر بەپێی نەخشەی پەسەندکراو","الإيرادات الأخرى وفق الربط المعتمد"],columns:["account_code","account_name","debit","credit","net_movement"],operational:true,
    note:["Requires an approved other-income account mapping for the entire date range. No revenue account is included by default.","پێویستی بە نەخشەی پەسەندکراوی داهاتی تر بۆ هەموو مەوداکە هەیە.","يتطلب ربط حسابات الإيرادات الأخرى المعتمد لكامل النطاق؛ لا يُدرج أي حساب تلقائياً."]},
  {n:24,domain:"accounting",slug:"expenses-by-ledger-account",name:["Posted expenses by ledger account","خەرجیی تۆمارکراو بەپێی هەژمار","المصروفات المرحلة حسب حساب الأستاذ"],columns:accounting,
     note:["Shows ledger-account classifications, not configured expense-category totals.","پۆلی هەژمارەکانی دەفتەر پیشان دەدات، نەک کۆی جۆرەکانی خەرجی.","يعرض تصنيف حسابات الأستاذ، لا إجماليات فئات المصروفات المعتمدة."]},
  {n:25,domain:"procurement",slug:"allocated-unit-expenses",name:["Approved expenses linked to units","خەرجیی پەسەندکراوی یەکەکان","المصروفات المعتمدة المرتبطة بالوحدات"],columns:["date","reference","organization","category","currency","amount"],source:["expenses.view"],operational:true,note:expensesBooked},
  {n:26,domain:"procurement",slug:"supplier-settlements",name:["Supplier payments and returns","پارەدان و گەڕاندنەوەی دابینکەر","مدفوعات الموردين والمرتجعات"],columns:invoices,source:["expenses.view"],operational:true,note:settlementOnly},
  {n:28,domain:"procurement",slug:"purchase-order-settlements",name:["Purchase-order settlements and returns","یەکلاکردنەوە و گەڕاندنەوەی کڕین","تسويات أوامر الشراء والمرتجعات"],columns:invoices,source:["expenses.view"],operational:true,note:settlementOnly},
  {n:32,domain:"budget",slug:"approved-budget-register",name:["Approved budget allocations","دابەشکردنی بودجەی پەسەندکراو","تخصيصات الموازنة المعتمدة"],columns:budgetSnapshot,operational:true,note:budgetCurrent},
  {n:34,domain:"budget",slug:"budget-usage",name:["Budget utilization by allocation","بەکارهێنانی بودجە بەپێی دابەشکردن","استخدام الموازنة حسب التخصيص"],columns:budgetSnapshot,operational:true,note:budgetCurrent},
  {n:35,domain:"budget",slug:"available-balance-by-allocation",name:["Available budget by allocation","بودجەی بەردەست بەپێی دابەشکردن","الموازنة المتاحة حسب التخصيص"],columns:budgetSnapshot,operational:true,note:budgetCurrent},
  {n:36,domain:"budget",slug:"provisional-budget-variance",name:["Provisional planned budget variance","جیاوازیی کاتیی بودجەی پلانکراو","انحراف الموازنة المخططة المؤقت"],columns:budget,source:["accounting.view"],provisional:true},
  {n:37,domain:"budget",slug:"organizational-budget-allocations",name:["Budget allocations by unit","دابەشکردنی بودجە بەپێی یەکە","تخصيصات الموازنة حسب الوحدة"],columns:budgetSnapshot,operational:true,note:budgetCurrent},
  {n:38,domain:"payroll",slug:"settled-payroll-summary",name:["Settled payroll summary","پوختەی مووچەی یەکلاکراوە","ملخص الرواتب المسوّاة"],columns:payrollTotals,operational:true,note:settledOnly},
  {n:39,domain:"payroll",slug:"unit-salary-spending",name:["Settled salaries by unit","مووچەی یەکلاکراوە بەپێی یەکە","الرواتب المسوّاة حسب الوحدة"],columns:payrollTotals,operational:true,note:settledOnly},
  {n:40,domain:"payroll",slug:"classified-settled-benefits",name:["Classified benefits and allowances","سوود و پاداشتە پۆلێنکراوەکان","المزايا والبدلات المصنفة"],columns:["period_name","date","event","currency","component","amount"],operational:true,
    note:["Settlements and reversals classified as benefits or allowances by the applied approved policy. Unclassified amounts are excluded.","یەکلاکردنەوە و پێچەوانەکردنەوەکان کە لە سیاسەتی پەسەندکراوی جێبەجێکراودا وەک سوود یان پاداشت پۆلێن کراون.","التسويات والعكس المصنّفان كمزايا أو بدلات في السياسة المعتمدة المطبقة."]},
  {n:41,domain:"payroll",slug:"settled-payroll-deductions",name:["Settled payroll deductions","لێبڕینی مووچەی یەکلاکراوە","استقطاعات الرواتب المسوّاة"],columns:["period_name","date","event","currency","component","amount"],operational:true,note:settledOnly},
  {n:42,domain:"payroll",slug:"classified-settled-overtime",name:["Classified overtime","کاری زیادەی پۆلێنکراو","العمل الإضافي المصنف"],columns:["period_name","date","event","currency","component","amount"],operational:true,
    note:["Settlements and reversals explicitly classified as overtime by the applied approved payroll policy.","یەکلاکردنەوە و پێچەوانەکردنەوەکان کە لە سیاسەتی پەسەندکراوی مووچەدا وەک کاری زیادە دیاری کراون.","التسويات والعكس المصنّفان عملاً إضافياً في سياسة الرواتب المعتمدة المطبقة."]},
  {n:43,domain:"payroll",slug:"staff-cost-by-period",name:["Settled staff cost by period","تێچووی کارمەندان بەپێی ماوە","تكلفة الموظفين المسوّاة حسب الفترة"],columns:payrollTotals,operational:true,note:settledOnly},
  {n:44,domain:"assets",slug:"fixed-asset-register",name:["Fixed asset register","تۆماری سامانە جێگیرەکان","سجل الأصول الثابتة"],columns:[...assetFields,"status","location","acquisition_cost"],operational:true},
  {n:45,domain:"assets",slug:"recorded-asset-carrying-values",name:["Recorded asset carrying values","بەهای دفتەریی تۆمارکراوی سامان","القيم الدفترية المسجلة للأصول"],columns:[...assetFields,"acquisition_cost","accumulated_depreciation","carrying_amount"],operational:true,
     note:["Approved capitalizations and recorded depreciation as of the end date; not an independent valuation.","سەرمایەکردنی پەسەندکراو و دابەزینی تۆمارکراو تا بەرواری کۆتایی؛ نەک نرخاندنی سەربەخۆ.","رسملة معتمدة واستهلاك مسجل حتى تاريخ النهاية؛ ليست تقييماً مستقلاً."]},
  {n:46,domain:"assets",slug:"recorded-depreciation",name:["Recorded depreciation","دابەزینی تۆمارکراو","الاستهلاك المسجل"],columns:["asset_tag","asset_name","date","month","currency","amount","accumulated_depreciation"],operational:true},
  {n:47,domain:"assets",slug:"approved-acquisitions",name:["Approved asset acquisitions","بەدەستهێنانی سامانی پەسەندکراو","اقتناء الأصول المعتمد"],columns:[...assetFields,"acquisition_cost"],operational:true},
  {n:48,domain:"assets",slug:"approved-disposals",name:["Approved asset disposals","دەرکردنی سامانی پەسەندکراو","استبعادات الأصول المعتمدة"],columns:["asset_tag","asset_name","date","currency","disposal_proceeds"],operational:true},
  {n:49,domain:"assets",slug:"recorded-asset-locations",name:["Active assets by recorded location","سامانی چالاک بەپێی شوێنی تۆمارکراو","الأصول النشطة حسب الموقع المسجل"],columns:[...assetFields,"location"],operational:true},
  {n:51,domain:"audit",slug:"recorded-financial-changes",name:["Recorded financial changes and adjustments","گۆڕانکارییە داراییە تۆمارکراوەکان","التغييرات والتعديلات المالية المسجلة"],columns:audit},
  {n:55,domain:"audit",slug:"audit-trail",name:["Recorded audit trail","شوێنپێی وردبینیی تۆمارکراو","مسار التدقيق المسجل"],columns:audit},
  {n:59,domain:"accounting",slug:"revenue-expenditure-movements",name:["Revenue vs expenditure movements","جوڵەی داهات بەرامبەر خەرجی","حركة الإيرادات مقابل المصروفات"],columns:accounting},
  {n:61,domain:"accounting",slug:"monthly-movement-comparisons",name:["Monthly financial movement comparisons","بەراوردی مانگانەی جوڵەی دارایی","مقارنات الحركة المالية الشهرية"],columns:["period",...accounting]},

];

export const reportFields: Record<string, Localized> = {
 org_unit_name:["Organizational unit","یەکەی ڕێکخراوەیی","الوحدة التنظيمية"],
 date_basis:["Date basis","بنەمای بەروار","أساس التاريخ"],
 transaction_date:["Payment / return date","بەرواری پارەدان / گەڕاندنەوە","تاريخ الدفع / الإرجاع"],
 confirmation_date:["Confirmation date (UTC)","بەرواری پشتڕاستکردنەوە (UTC)","تاريخ التأكيد (UTC)"],
 journal_date:["Journal date","بەرواری تۆماری ژمێریاری","تاريخ القيد"],
 journal_currency:["Ledger currency","دراوی دەفتەر","عملة الأستاذ"],
 journal_amount:["Ledger amount","بڕی تۆماری ژمێریاری","مبلغ القيد"],
 statement_version:["Approved version","وەشانی پەسەندکراو","الإصدار المعتمد"],
 section:["Section","بەش","القسم"],statement_line:["Statement line","هێڵی ڕاپۆرت","بند القائمة"],
 unit_code:["Unit code","کۆدی یەکە","رمز الوحدة"],revenue:["Revenue","داهات","الإيرادات"],
 expense:["Expense","خەرجی","المصروفات"],net_result:["Net result","ئەنجامی پاک","صافي النتيجة"],
 records:["Items","بڕگەکان","البنود"],gross_amount:["Gross amount","بڕی گشتی","المبلغ الإجمالي"],
 indicator_code:["Indicator code","کۆدی نیشاندەر","رمز المؤشر"],indicator:["Indicator","نیشاندەر","المؤشر"],
 indicator_unit:["Unit of measure","یەکەی پێوانە","وحدة القياس"],observed:["Observed value","بەهای پێوانەکراو","القيمة المقاسة"],
 comparison:["Comparison","بەراورد","المقارنة"],threshold:["Threshold","سنوور","الحد"],
 threshold_breached:["Threshold triggered","سنوور تێپەڕیوە","تحقق شرط الحد"],
 owner_reference:["Responsible owner","بەرپرسیار","المسؤول"],response:["Response","وەڵام","الاستجابة"],

 opening_balance:["Recorded opening","سەرەتایی تۆمارکراو","الرصيد الافتتاحي المسجل"],closing_balance:["Recorded closing","کۆتایی تۆمارکراو","الرصيد الختامي المسجل"],
 dimension:["Period or classification","ماوە یان پۆلێن","الفترة أو التصنيف"],collected_amount:["Gross collected","کۆی کۆکراوە","إجمالي التحصيل"],corrected_amount:["Effective returns and reversals","گەڕاندنەوە و پێچەوانەکردنەوەی کاریگەر","المرتجعات والعكوس الفعّالة"],net_collected:["Net collections","کۆکراوەی خاوێن","صافي التحصيل"],
 program_code:["Program code","کۆدی بەرنامە","رمز البرنامج"],program_name:["Program name","ناوی بەرنامە","اسم البرنامج"],
 payment_reference:["Payment reference","ئاماژەی پارەدان","مرجع الدفع"],reference:["Reference","ئاماژە","المرجع"],
 organization:["Organizational unit","یەکەی ڕێکخراوەیی","الوحدة التنظيمية"],category:["Category","جۆر","الفئة"],currency:["Currency","دراو","العملة"],amount:["Amount","بڕ","المبلغ"],
 invoice:["Invoice","فاکتور","الفاتورة"],due_date:["Due date","بەرواری پێویست","تاريخ الاستحقاق"],invoice_amount:["Approved invoice amount","بڕی فاکتوری پەسەندکراو","مبلغ الفاتورة المعتمد"],settled_amount:["Confirmed settlement","یەکلاکردنەوەی پشتڕاستکراو","التسوية المؤكدة"],reopened_amount:["Reopened by reissues","ماوە بەهۆی دووبارە دەرکردن","معاد فتحه بإعادة الإصدار"],outstanding_amount:["Recorded outstanding","ماوەی تۆمارکراو","المستحق المسجل"],event:["Event","ڕووداو","الحدث"],allocated:["Allocated","دابەشکراو","المخصص"],reserved:["Reserved","دەستبەسەرداگیراو","المحجوز"],
 committed:["Committed","پابەندکراو","المرتبط"],spent:["Spent","خەرجکراو","المنفق"],available:["Available","بەردەست","المتاح"],closed:["Closed","داخراو","مغلق"],
 employee_count:["Employee count","ژمارەی کارمەندان","عدد الموظفين"],gross_pay:["Gross pay","مووچەی گشتی","إجمالي الأجر"],deductions:["Deductions","لێبڕینەکان","الاستقطاعات"],
 net_pay:["Net pay","مووچەی خاوێن","صافي الأجر"],employer_contributions:["Employer contributions","بەشداریی خاوەنکار","مساهمات جهة العمل"],staff_cost:["Recorded staff cost","تێچووی تۆمارکراوی کارمەندان","تكلفة الموظفين المسجلة"],
 component:["Component","پێکهاتە","المكوّن"],asset_tag:["Asset tag","کۆدی سامان","رمز الأصل"],asset_name:["Asset name","ناوی سامان","اسم الأصل"],location:["Location","شوێن","الموقع"],
 acquisition_cost:["Acquisition cost","تێچووی بەدەستهێنان","تكلفة الاقتناء"],accumulated_depreciation:["Accumulated depreciation","دابەزینی کۆکراوە","الاستهلاك المتراكم"],
 carrying_amount:["Carrying amount","بەهای دفتەری","القيمة الدفترية"],month:["Month","مانگ","الشهر"],disposal_proceeds:["Disposal proceeds","داهاتی دەرکردن","متحصلات الاستبعاد"],

 period:["Period","ماوە","الفترة"],account_code:["Account code","کۆدی هەژمار","رمز الحساب"],account_name:["Account name","ناوی هەژمار","اسم الحساب"],
 account_type:["Account type","جۆری هەژمار","نوع الحساب"],debit:["Debit","قەرزدار","مدين"],credit:["Credit","قەرزدەر","دائن"],net_movement:["Net movement","جوڵەی خاوێن","صافي الحركة"],
 date:["Date","بەروار","التاريخ"],journal_number:["Journal number","ژمارەی ڕۆژنامە","رقم القيد"],journal_description:["Journal description","وەسفی ڕۆژنامە","وصف القيد"],
 entry_date:["Entry date","بەرواری تۆمار","تاريخ القيد"],entry_number:["Entry number","ژمارەی تۆمار","رقم القيد"],description:["Description","وەسف","الوصف"],
 status:["Status","دۆخ","الحالة"],journal_status:["Journal status","دۆخی ڕۆژنامە","حالة القيد"],line_count:["Lines","هێڵەکان","السطور"],period_name:["Period name","ناوی ماوە","اسم الفترة"],
 financial_year:["Financial year","ساڵی دارایی","السنة المالية"],start_date:["Start date","بەرواری دەستپێک","تاريخ البداية"],end_date:["End date","بەرواری کۆتایی","تاريخ النهاية"],
 posted_journals:["Posted journals","ڕۆژنامە گوازراوەکان","القيود المرحلة"],pending_journals:["Pending journals","ڕۆژنامە چاوەڕوانەکان","القيود المعلقة"],
 order_date:["Order date","بەرواری فەرمان","تاريخ الأمر"],po_number:["Order number","ژمارەی فەرمان","رقم الأمر"],supplier_code:["Supplier code","کۆدی دابینکەر","رمز المورد"],
 supplier_name:["Supplier","دابینکەر","المورد"],planned_year:["Planned year","ساڵی پلان","السنة المخططة"],planned_amount:["Planned amount","بڕی پلانکراو","المبلغ المخطط"],
 posted_expense:["Posted expense","خەرجیی تۆمارکراو","المصروف المرحل"],provisional_difference:["Provisional difference","جیاوازیی کاتی","الفرق المؤقت"],
 created_at:["Recorded at","کاتی تۆمارکردن","وقت التسجيل"],module:["Module","بەش","الوحدة"],action:["Action","کردار","الإجراء"],
 table_name:["Record type","جۆری تۆمار","نوع السجل"],record_id:["Record reference","ئاماژەی تۆمار","مرجع السجل"],
};

export function mayReadRegister(report: Register, permissions: readonly string[]) {
  return ["reports.view",`reports.view_${report.domain}`,`${report.domain}.view`,...(report.source ?? [])].every(p => permissions.includes(p));
}

export function mayExportRegister(report: Register, permissions: readonly string[]) {
  return mayReadRegister(report,permissions) && permissions.includes(report.n === 13 ? "reports.export_operational" : `reports.export_${report.domain}`) && (report.n!==52 || permissions.includes("reports.export_operational")) && (report.domain!=="payroll" || permissions.includes("payroll.export"));
}

export function boundedReportDates(start: string | null, end: string | null) {
  return start && end && isIsoDate(start) && isIsoDate(end) && end >= start &&
    (Date.parse(end) - Date.parse(start)) / 86_400_000 <= 365 ? {start_date:start,end_date:end} : null;
}

export function readRegisterQuery(url: string) {
  const q = new URL(url).searchParams;
  const report = reportRegisters.find(x => String(x.n) === q.get("report"));
  const pageText=q.get("page") ?? "1";
  const format=q.get("format") ?? "view";
  if (!report || !/^[1-9]\d{0,3}$/.test(pageText) || !["view","csv","pdf","xlsx"].includes(format)) return null;
  const year=q.get("year");
  const filters=report.domain==="budget"
    ? year && /^\d{4}$/.test(year) ? {financial_year:year} : null
    : boundedReportDates(([29,45].includes(report.n)||statementUsesAsOf(report.n))?q.get("end_date"):q.get("start_date"),q.get("end_date"));
  const unit=q.get("unit"), statementVersion=q.get("statement_version"), dateBasis=q.get("date_basis");
  if(dateBasis!==null&&(!isSettlementDateReport(report.n)||!Object.hasOwn(settlementDateBases,dateBasis)))return null;
  if (statementVersion!==null&&(!isStatementNumber(report.n)||!/^[1-9][0-9]{0,8}$/.test(statementVersion)))return null;
  if (report.domain==="payroll"&&(!unit||!UUID_REGEX.test(unit))) return null;
  return filters?{report,page:Number(pageText),format,filters:{...filters,...(report.domain==="payroll"?{org_unit_id:unit!}:{}),...(statementVersion!==null?{statement_version:statementVersion}:{}),...(isSettlementDateReport(report.n)?{date_basis:dateBasis??"accounting"}:{})},language:q.get("lang") ?? "EN"}:null;
}

export const monetaryReportColumns = new Set(["journal_amount","revenue","expense","net_result","gross_amount","observed","threshold","debit","credit","net_movement","planned_amount","posted_expense","provisional_difference","opening_balance","closing_balance","amount","allocated","reserved","committed","spent","available","gross_pay","deductions","net_pay","employer_contributions","staff_cost","acquisition_cost","accumulated_depreciation","carrying_amount","disposal_proceeds","invoice_amount","settled_amount","reopened_amount","outstanding_amount","collected_amount","corrected_amount","net_collected"]);
const registerAccountTypes: Readonly<Record<string, Localized>> = {
 asset:["Asset","سامان","أصل"],
 liability:["Liability","پابەندی","التزام"],
 equity:["Equity","مافی خاوەندارێتی","حقوق الملكية"],
 revenue:["Revenue","داهات","إيراد"],
 expense:["Expense","خەرجی","مصروف"],
};
const registerStatuses: Readonly<Record<string, Localized>> = {
 not_generated:["Not generated","دروست نەکراوە","غير منشأ"],
 draft:["Draft","ڕەشنووس","مسودة"],
 submitted:["Submitted","پێشکەشکراو","مقدم"],
 posted:["Posted","گوازراوەتەوە بۆ دەفتەر","مرحل"],
 approved:["Approved","پەسەندکراو","معتمد"],
 rejected:["Rejected","ڕەتکراوەتەوە","مرفوض"],
 reversed:["Reversed","پێچەوانە کراوەتەوە","معكوس"],
 voided:["Voided","پوچەڵکراوەتەوە","مبطل"],
 cancelled:["Cancelled","هەڵوەشاوە","ملغى"],
 open:["Open","کراوە","مفتوح"],
 closed:["Closed","داخراو","مغلق"],
 locked:["Locked","قفڵکراو","مقفل"],
 active:["Active","چالاک","نشط"],
 inactive:["Inactive","ناچالاک","غير نشط"],
 received:["Received","وەرگیراوە","مستلم"],
 partially_received:["Partially received","بەشێکی وەرگیراوە","مستلم جزئياً"],
 issued:["Issued","دەرکراوە","صادر"],
 disposed:["Disposed","لە تۆمار دەرکراوە","مستبعد"],
 in_service:["In service","لە خزمەتدایە","في الخدمة"],
};
const registerEvents: Readonly<Record<string, Localized>> = {
 payroll_reversal:["Payroll reversal","پێچەوانەکردنەوەی مووچە","عكس مسير الرواتب"],
 settlement:["Settlement","یەکلاکردنەوە","تسوية"],
 confirmed_return:["Confirmed return","گەڕاندنەوەی پشتڕاستکراوە","مرتجع مؤكد"],
};
const registerDisplayValues: Readonly<Record<string, Readonly<Record<string, Localized>>>> = {
 account_type: registerAccountTypes,
 status: registerStatuses,
 journal_status: registerStatuses,
 date_basis: settlementDateBases,
 event: registerEvents,
};

export function registerCell(row:Record<string,unknown>, column:string, language:string) {
  const selected = column === "account_name" ? row[language === "KU" ? "account_name_ku" : language === "AR" ? "account_name_ar" : "account_name"] : undefined;
  const value = (typeof selected === "string" && selected.trim()) ? selected : row[column];
  if ((column==="section"||column==="threshold_breached")&&typeof value==="string"&&Object.hasOwn(statementValues,value))return tReport(statementValues[value],language);
  if(column==="closed"&&typeof value==="boolean")return tReport(registerStatuses[value?"closed":"open"],language);
  const displayValues = Object.hasOwn(registerDisplayValues,column) ? registerDisplayValues[column] : undefined;
  if ((language === "KU" || language === "AR" || column==="date_basis" || column==="event" || (column==="journal_status"&&value==="not_generated")) && displayValues && typeof value === "string" && Object.hasOwn(displayValues,value)) {
    return tReport(displayValues[value],language);
  }
  if (column==="statement_line"&&value===null)return tReport(["Total","کۆ","الإجمالي"],language);
  return typeof value === "string" || (typeof value === "number" && Number.isSafeInteger(value)) ? String(value) : "";
}

export function encodeRegisterCsv(report:Register,rows:Record<string,unknown>[],language:string,scope:Record<string,string>={}) {
  const quote=(s:string)=>'"'+s.replaceAll('"','""')+'"';
  const scopeFields = ["org_unit_name", "financial_year", "start_date", "end_date", "date_basis", "statement_version"]
    .filter(key=>Object.hasOwn(scope,key)&&typeof scope[key]==="string"&&scope[key].length>0);
  const safeText = (value:string) => /^[\u0000-\u0020]*[=+\-@]/.test(value)||/^[\t\r\n]/.test(value) ? "'"+value : value;
  // Filter and approved-version metadata is provided by the server after
  // authorization. Match the printed/workbook context; omit internal unit IDs.
  // Keep metadata even on empty reports without fabricating data rows.
  const context = scopeFields.length ? [scopeFields.map(c=>quote(tReport(reportFields[c],language))).join(","),scopeFields.map(c=>quote(safeText(registerCell({[c]:scope[c]},c,language)))).join(","),""] : [];
  const headers=report.columns.map(c=>quote(tReport(reportFields[c],language)));
  return "\uFEFF"+[...context,headers.join(","),...rows.map(row=>report.columns.map(column=>{
    const value=registerCell(row,column,language);
    const isExactAmount=monetaryReportColumns.has(column)&&/^-?\d+(\.\d+)?$/.test(value);
    // Operational text must not be executed as a spreadsheet formula on opening.
    return quote(!isExactAmount && (/^[\u0000-\u0020]*[=+\-@]/.test(value)||/^[\t\r\n]/.test(value))?"'"+value:value);
  }).join(","))].join("\r\n")+"\r\n";
}

export const reportAssurance=(report:Register,language:string)=>isStatementNumber(report.n)
 ? tReport(["Independently approved report version. Not an audited statutory filing.","وەشانی ڕاپۆرت بە سەربەخۆیی پەسەند کراوە؛ بەڵگەنامەی یاسایی پشکنراو نییە.","إصدار تقرير معتمد بمراجعة مستقلة، وليس إقراراً نظامياً مدققاً."],language)
 : tReport(["Operational register, not a certified statement.","تۆماری کارگێڕییە، نەک بڕوانامەی دارایی.","سجل تشغيلي وليس قائمة مالية معتمدة."],language);

export const privateReportHeaders={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff"};

const escapeHtml=(value:string)=>value.replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]??c));

export function printRegisterHtml(report:Register,rows:Record<string,unknown>[],filters:Record<string,string>,language:string) {
 const locale=brandCopy(language);
 const title=escapeHtml(tReport(report.name,language));
 const scope=Object.entries(filters).filter(([key])=>key!=="org_unit_id").map(([key,value])=>`<bdi>${escapeHtml(tReport(reportFields[key],language))}: ${escapeHtml(registerCell({[key]:value},key,language))}</bdi>`).join(" · ");
 return `<!doctype html><html lang="${locale.lang}" dir="${locale.dir}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
 <title>${title} · SU-IFMS</title><style>
 @page{size:A4 landscape;margin:13mm}body{font:14px Arial,sans-serif;color:#172b45;padding:20px}
 header{display:flex;flex-wrap:wrap;align-items:center;gap:12px;border-bottom:2px solid #d6b45a}
 ${PRINT_BRAND_CSS}
 table{width:100%;border-collapse:collapse}td,th{border-bottom:1px solid #d3dbe6;text-align:start;padding:6px;overflow-wrap:anywhere}
 th{background:#eef2f7}thead{display:table-header-group}tr,header{break-inside:avoid}@media print{body{padding:0}}
 </style></head><body><header>${printBrandMarks(language)}<div><strong>${escapeHtml(locale.institution)} · SU-IFMS</strong><h1>${title}</h1></div></header>
 <p>${scope}</p><p>${escapeHtml(reportAssurance(report,language))}</p>
 ${report.note?`<p>${escapeHtml(tReport(report.note,language))}</p>`:""}<table><thead><tr>${report.columns.map(c=>`<th scope="col">${escapeHtml(tReport(reportFields[c],language))}</th>`).join("")}</tr></thead>
 <tbody>${rows.map(row=>`<tr>${report.columns.map(c=>`<td><bdi>${escapeHtml(registerCell(row,c,language))}</bdi></td>`).join("")}</tr>`).join("")}</tbody></table></body></html>`;
}
