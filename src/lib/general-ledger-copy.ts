import type { LedgerAccount, GeneralLedgerAccount, LedgerDateRange } from "@/src/lib/general-ledger";

import { workspaceDate } from "@/src/lib/workspace-format";
export { workspaceDate as ledgerDate, workspaceCount as ledgerCount } from "@/src/lib/workspace-format";

export const ledgerCopy = {
  startDate: ["Start date", "بەرواری دەستپێک", "تاريخ البداية"],
  endDate: ["End date", "بەرواری کۆتایی", "تاريخ النهاية"],
  applyDates: ["Apply dates", "جێبەجێکردنی بەروارەکان", "تطبيق التواريخ"],
  clearDates: ["Clear dates", "پاککردنەوەی بەروارەکان", "مسح التواريخ"],
  showingRange: ["Showing posted activity from {start} through {end}", "جوڵەی تۆمارکراو لە {start} تا {end} پیشان دەدرێت", "عرض الحركة المرحّلة من {start} إلى {end}"],
  showingFrom: ["Showing posted activity from {start} onward", "جوڵەی تۆمارکراو لە {start} بەدواوە پیشان دەدرێت", "عرض الحركة المرحّلة ابتداءً من {start}"],
  showingTo: ["Showing posted activity through {end}", "جوڵەی تۆمارکراو تا {end} پیشان دەدرێت", "عرض الحركة المرحّلة حتى {end}"],
  showingAll: ["Showing posted activity for all dates", "جوڵەی تۆمارکراو بۆ هەموو بەروارەکان پیشان دەدرێت", "عرض الحركة المرحّلة لجميع التواريخ"],
  loadingLedger: ["Loading posted ledger activity…", "جوڵەی تۆمارکراوی دەفتەری گشتی بار دەکرێت…", "جارٍ تحميل حركة دفتر الأستاذ المرحّلة…"],
  loadLedgerFailed: ["Unable to load the General Ledger", "بارکردنی دەفتەری گشتی سەرکەوتوو نەبوو", "تعذّر تحميل دفتر الأستاذ العام"],
  loadActivityFailed: ["Unable to load account activity.", "بارکردنی جوڵەی هەژمار سەرکەوتوو نەبوو.", "تعذّر تحميل حركة الحساب."],
  forbidden: ["You do not have permission to view the General Ledger.", "مۆڵەتی بینینی دەفتەری گشتیت نییە.", "ليست لديك صلاحية عرض دفتر الأستاذ العام."],
  invalidStart: ["Enter a valid start date.", "بەرواری دەستپێکی دروست بنووسە.", "أدخل تاريخ بداية صالحاً."],
  invalidEnd: ["Enter a valid end date.", "بەرواری کۆتایی دروست بنووسە.", "أدخل تاريخ نهاية صالحاً."],
  invalidOrder: ["Start date must be on or before end date.", "بەرواری دەستپێک دەبێت لە بەرواری کۆتایی پێشتر یان هەمان بەروار بێت.", "يجب أن يكون تاريخ البداية في تاريخ النهاية أو قبله."],
  invalidRange: ["Enter a valid date range.", "مەودایەکی دروستی بەروار بنووسە.", "أدخل نطاق تواريخ صالحاً."],
  invalidAccount: ["Select a valid ledger account.", "هەژمارێکی دروستی دەفتەری گشتی هەڵبژێرە.", "اختر حساباً صالحاً من دفتر الأستاذ."],
  invalidPagination: ["The requested activity page is unavailable.", "پەڕەی داواکراوی جوڵە بەردەست نییە.", "صفحة الحركة المطلوبة غير متاحة."],
  retry: ["Try again", "دووبارە هەوڵ بدەوە", "حاول مجدداً"],
  noActivityInRange: ["No posted activity in the selected date range", "لە مەودای بەرواری هەڵبژێردراودا جوڵەی تۆمارکراو نییە", "لا توجد حركة مرحّلة في نطاق التواريخ المحدد"],
  noActivity: ["No posted ledger activity", "لە دەفتەری گشتیدا جوڵەی تۆمارکراو نییە", "لا توجد حركة مرحّلة في دفتر الأستاذ"],
  noLinesInRange: ["No posted journal lines match the selected date range. Draft, submitted, and reversed journals remain excluded.", "هیچ هێڵێکی تۆمارکراوی ڕۆژنامە لە مەودای بەرواری هەڵبژێردراودا نییە. ڕۆژنامەکانی ڕەشنووس، پێشکەشکراو و پێچەوانەکراوە لە ئەنجامەکاندا نیین.", "لا توجد بنود قيود مرحّلة تطابق نطاق التواريخ المحدد. تُستبعد القيود المسودّة والمقدّمة والمعكوسة."],
  noLines: ["No posted journal lines are available. Draft, submitted, and reversed journals are excluded.", "هیچ هێڵێکی تۆمارکراوی ڕۆژنامە بەردەست نییە. ڕۆژنامەکانی ڕەشنووس، پێشکەشکراو و پێچەوانەکراوە لە ئەنجامەکاندا نیین.", "لا توجد بنود قيود مرحّلة متاحة. تُستبعد القيود المسودّة والمقدّمة والمعكوسة."],
  noOpeningInRange: ["No opening balance is inferred for the selected date range.", "بۆ مەودای بەرواری هەڵبژێردراو باڵانسی سەرەتایی خەمڵێنراو نییە.", "لا يُستنتج رصيد افتتاحي لنطاق التواريخ المحدد."],
  noOpening: ["Opening balances are unavailable; no historical balance is inferred.", "باڵانسە سەرەتاییەکان بەردەست نین؛ هیچ باڵانسێکی مێژوویی پێشبینی ناکرێت.", "الأرصدة الافتتاحية غير متاحة؛ لا يُستنتج أي رصيد تاريخي."],
  openingExplanation: ["Opening balance unavailable: this view shows posted activity only and does not infer a historical balance.", "باڵانسی سەرەتایی بەردەست نییە: ئەم بەشە تەنها جوڵەی تۆمارکراو پیشان دەدات و باڵانسی مێژوویی ناخەمڵێنێت.", "الرصيد الافتتاحي غير متاح: يعرض هذا القسم الحركة المرحّلة فقط، ولا يستنتج رصيداً تاريخياً."],
  balanceScope: ["These totals are recorded posted movements, not verified opening or closing balances. Financial Reports → Recorded opening and closing balances shows movement derived from recorded journals only. An approved external opening snapshot can be configured for the Balance Sheet in Financial report setup; it does not create a ledger posting.", "ئەم کۆیانە جوڵەی تۆمارکراون، نەک باڵانسی سەرەتا یان کۆتاییی پشتڕاستکراو. ڕاپۆرتە داراییەکان ← باڵانسی سەرەتایی و کۆتایی تۆمارکراو تەنها جوڵەی ڕۆژنامە تۆمارکراوەکان پیشان دەدات. تۆماری سەرەتایی دەرەکی پەسەندکراو دەتوانرێت بۆ ترازنامە لە ڕێکخستنی ڕاپۆرتە داراییەکان دابنرێت؛ تۆمارێکی دەفتەر دروست ناکات.", "هذه الإجماليات حركات مرحّلة مسجلة وليست أرصدة افتتاحية أو ختامية متحققاً منها. تعرض التقارير المالية ← أرصدة الافتتاح والإقفال المسجلة الحركة المستمدة من القيود المسجلة فقط. يمكن إعداد لقطة افتتاحية خارجية معتمدة لقائمة المركز المالي في إعداد التقارير المالية؛ ولا تُنشئ قيداً في الأستاذ."],
  filteredTotals: ["Posted totals for selected dates", "کۆی تۆمارکراو بۆ بەروارە هەڵبژێردراوەکان", "إجماليات الترحيل للتواريخ المحددة"],
  overallTotals: ["Overall posted totals", "کۆی گشتیی تۆمارکراو", "الإجماليات العامة للترحيل"],
  debitCreditTotals: ["Posted debit / credit totals:", "کۆی قەرزدار / قەرزدەری تۆمارکراو:", "الإجمالي المرحّل للمدين / الدائن:"],
  debits: ["Posted debits", "بڕی قەرزداری تۆمارکراو", "المبالغ المدينة المرحّلة"],
  credits: ["Posted credits", "بڕی قەرزدەری تۆمارکراو", "المبالغ الدائنة المرحّلة"],
  balanced: ["Posted debit and credit totals agree.", "کۆی قەرزدار و قەرزدەری تۆمارکراو یەکسانە.", "إجمالي المدين المرحّل مساوٍ لإجمالي الدائن المرحّل."],
  unbalanced: ["Posted debit and credit totals do not agree.", "کۆی قەرزدار و قەرزدەری تۆمارکراو یەکسان نییە.", "إجمالي المدين المرحّل لا يساوي إجمالي الدائن المرحّل."],
  balancedRange: ["For the selected dates, posted debit and credit totals agree.", "لە بەروارە هەڵبژێردراوەکاندا کۆی قەرزدار و قەرزدەری تۆمارکراو یەکسانە.", "إجماليا المدين والدائن المرحّلان متساويان للتواريخ المحددة."],
  unbalancedRange: ["For the selected dates, posted debit and credit totals do not agree.", "لە بەروارە هەڵبژێردراوەکاندا کۆی قەرزدار و قەرزدەری تۆمارکراو یەکسان نییە.", "إجماليا المدين والدائن المرحّلان غير متساويين للتواريخ المحددة."],
  account: ["Account", "هەژمار", "الحساب"],
  activity: ["Account activity", "جوڵەی هەژمار", "حركة الحساب"],
  loadingActivity: ["Loading account activity…", "جوڵەی هەژمار بار دەکرێت…", "جارٍ تحميل حركة الحساب…"],
  noAccountActivity: ["No posted activity for this account.", "بۆ ئەم هەژمارە جوڵەی تۆمارکراو نییە.", "لا توجد حركة مرحّلة لهذا الحساب."],
  accountType: ["Account type", "جۆری هەژمار", "نوع الحساب"],
  normal: ["Normal balance", "باڵانسی ئاسایی", "طبيعة الرصيد"],
  unknown: ["Not specified", "دیاری نەکراوە", "غير محدد"],
  asset: ["Asset", "سامان", "أصل"],
  liability: ["Liability", "پابەندی", "التزام"],
  equity: ["Equity", "مافی خاوەندارێتی", "حقوق الملكية"],
  revenue: ["Revenue", "داهات", "إيراد"],
  expense: ["Expense", "خەرجی", "مصروف"],
  parent: ["Parent account:", "هەژماری سەرەکی:", "الحساب الأب:"],
  parentUnavailable: ["Parent account details unavailable.", "وردەکارییەکانی هەژماری سەرەکی بەردەست نین.", "بيانات الحساب الأب غير متاحة."],
  topLevel: ["Top-level account.", "هەژماری ئاستی سەرەوە.", "حساب من المستوى الأعلى."],
  refreshing: ["Refreshing…", "نوێ دەکرێتەوە…", "جارٍ التحديث…"],
  refresh: ["Refresh", "نوێکردنەوە", "تحديث"],
  date: ["Date", "بەروار", "التاريخ"],
  journal: ["Journal", "ڕۆژنامە", "قيد اليومية"],
  journalDesc: ["Journal description / reference", "وەسفی ڕۆژنامە / ژمارەی بەڵگە", "وصف القيد / المرجع"],
  lineDesc: ["Line description", "وەسفی هێڵ", "وصف البند"],
  debit: ["Debit", "قەرزدار", "مدين"],
  credit: ["Credit", "قەرزدەر", "دائن"],
  paging: ["Activity page {page}; up to {limit} posted lines per page.", "پەڕەی {page}ی جوڵە؛ هەر پەڕەیەک تا {limit} هێڵی تۆمارکراوی تێدایە.", "صفحة الحركة {page}؛ تعرض كل صفحة حتى {limit} بنداً مرحّلاً."],
  previous: ["Previous", "پێشوو", "السابق"],
  next: ["Next", "دواتر", "التالي"],
} as const;

export type LedgerText = keyof typeof ledgerCopy;
export type LedgerError = "loadLedgerFailed" | "loadActivityFailed" | "forbidden" | "invalidStart" | "invalidEnd" | "invalidOrder" | "invalidRange" | "invalidAccount" | "invalidPagination";

export function ledgerText(key: LedgerText, language: string, values: Record<string, string> = {}) {
  const template = ledgerCopy[key][language === "KU" ? 1 : language === "AR" ? 2 : 0];
  return template.replaceAll(/\{(\w+)\}/g, (match, slot: string) => values[slot] ?? match);
}

export function ledgerRangeLabel(range: LedgerDateRange, language: string) {
  const start = range.startDate ? workspaceDate(range.startDate, language) : "";
  const end = range.endDate ? workspaceDate(range.endDate, language) : "";
  return ledgerText(start ? end ? "showingRange" : "showingFrom" : end ? "showingTo" : "showingAll", language, { start, end });
}

export function ledgerAccountName(account: Pick<LedgerAccount, "account_name" | "account_name_ku" | "account_name_ar">, language: string) {
  const localized = language === "KU" ? account.account_name_ku : language === "AR" ? account.account_name_ar : null;
  return localized?.trim() || account.account_name;
}

export function ledgerParentLabel(account: Pick<GeneralLedgerAccount, "parent_id" | "parent_account">, language: string) {
  const parent = account.parent_account;
  if (parent) return `${ledgerText("parent", language)} ${parent.account_code} · ${ledgerAccountName(parent, language)}`;
  return ledgerText(account.parent_id ? "parentUnavailable" : "topLevel", language);
}

const ledgerErrorCodes = {
  ledger_forbidden: "forbidden",
  ledger_invalid_start: "invalidStart",
  ledger_invalid_end: "invalidEnd",
  ledger_invalid_order: "invalidOrder",
  ledger_invalid_range: "invalidRange",
  ledger_invalid_account: "invalidAccount",
  ledger_invalid_pagination: "invalidPagination",
} as const satisfies Record<string, LedgerError>;

export function ledgerErrorKey(code: unknown, status: number, fallback: LedgerError): LedgerError {
  if (typeof code === "string" && Object.hasOwn(ledgerErrorCodes, code)) return ledgerErrorCodes[code as keyof typeof ledgerErrorCodes];
  if (status === 401 || status === 403) return "forbidden";
  return fallback;
}
