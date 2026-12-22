
const labels = {
 EN: {
  title: "Purchase order, receipt and invoice matching", open: "Open invoice matching", close: "Close invoice matching",
  loading: "Loading…", refresh: "Refresh", lead: "Match each supplier invoice line to an accepted receipt line. Repeat the supplier line number to split it across receipts. Enter gross amounts including charges.",
  gross: "Required invoice gross", supplierLine: "Supplier invoice line", receipt: "Accepted receipt line", quantity: "Billed quantity",
  grossAmount: "Billed gross amount", unbilled: "Unbilled", add: "Add allocation", remove: "Remove allocation", save: "Save invoice matching",
  difference: "Absolute variance", expected: "Expected gross", policy: "Policy version", reference: "Authorization reference",
  reason: "Reason for the variance", authorize: "Authorize variance", approved: "Recorded variance authorization", noReceipts: "No eligible receipts are recorded for this purchase order.",
  legacy: "This invoice predates line matching. Reject and resubmit it with matched lines if it is still submitted; approved invoices are preserved.",
  saved: "Matching saved. Submit the invoice for reconciliation.", recorded: "Variance authorization recorded. The invoice still requires expense approval.",
 },
 KU: {
  title: "هاوتاکردنی فەرمانی کڕین، وەرگرتن و پسوولە", open: "کردنەوەی هاوتاکردنی پسوولە", close: "داخستنی هاوتاکردنی پسوولە",
  loading: "بارکردن…", refresh: "نوێکردنەوە", lead: "هەر هێڵێکی پسوولەی دابینکەر بە هێڵێکی وەرگیراو ببەستەوە. بۆ دابەشکردن بەسەر چەند وەرگرتنێکدا ژمارەی هەمان هێڵ دووبارە بکەرەوە. بڕی گشتی لەگەڵ تێچووەکان بنووسە.",
  gross: "بڕی گشتیی پێویستی پسوولە", supplierLine: "هێڵی پسوولەی دابینکەر", receipt: "هێڵی وەرگرتنی پەسەندکراو", quantity: "بڕی ناو پسوولە",
  grossAmount: "بڕی گشتیی ناو پسوولە", unbilled: "هێشتا پسوولە نەکراوە", add: "زیادکردنی دابەشکردن", remove: "لابردنی دابەشکردن", save: "پاشەکەوتکردنی هاوتاکردن",
  difference: "جیاوازیی ڕەها", expected: "بڕی گشتیی چاوەڕوانکراو", policy: "وەشانی سیاسەت", reference: "بەڵگەی مۆڵەت",
  reason: "هۆکاری جیاوازی", authorize: "ڕێگەدان بە جیاوازی", approved: "مۆڵەتی جیاوازی تۆمار کرا", noReceipts: "هیچ وەرگرتنێکی گونجاو بۆ ئەم فەرمانی کڕینە تۆمار نەکراوە.",
  legacy: "ئەم پسوولەیە پێش هاوتاکردنی هێڵییە. ئەگەر هێشتا پێشکەشکراوە، ڕەتی بکەرەوە و بە هێڵە هاوتاکراوەکان دووبارە پێشکەشی بکە؛ پسوولە پەسەندکراوەکان دەپارێزرێن.",
  saved: "هاوتاکردن پاشەکەوت کرا. پسوولەکە بۆ یەکخستنەوە پێشکەش بکە.", recorded: "مۆڵەتی جیاوازی تۆمار کرا. پسوولەکە هێشتا پێویستی بە پەسەندکردنی خەرجی هەیە.",
 },
 AR: {
  title: "مطابقة أمر الشراء والاستلام والفاتورة", open: "فتح مطابقة الفاتورة", close: "إغلاق مطابقة الفاتورة",
  loading: "جارٍ التحميل…", refresh: "تحديث", lead: "اربط كل بند من فاتورة المورد ببند استلام معتمد. كرر رقم بند الفاتورة لتوزيعه على عدة استلامات. أدخل القيم الإجمالية شاملة الرسوم.",
  gross: "إجمالي الفاتورة المطلوب", supplierLine: "بند فاتورة المورد", receipt: "بند الاستلام المعتمد", quantity: "الكمية المفوترة",
  grossAmount: "الإجمالي المفوتر", unbilled: "غير مفوتر", add: "إضافة توزيع", remove: "إزالة التوزيع", save: "حفظ مطابقة الفاتورة",
  difference: "الفرق المطلق", expected: "الإجمالي المتوقع", policy: "نسخة السياسة", reference: "مرجع التفويض",
  reason: "سبب الفرق", authorize: "التفويض بالفرق", approved: "تفويض الفرق المسجّل", noReceipts: "لم تُسجّل عمليات استلام مؤهلة لهذا الأمر.",
  legacy: "تسبق هذه الفاتورة المطابقة على مستوى البنود. إذا كانت قيد المراجعة فارفضها وأعد تقديمها بعد مطابقة البنود. لا تُغيّر الفواتير المعتمدة.",
  saved: "حُفظت المطابقة. قدّم الفاتورة للمطابقة النهائية.", recorded: "سُجّل تفويض الفرق. لا تزال الفاتورة بحاجة إلى اعتماد المصروف.",
 },
} as const;

const errors = {
 EN: {
  expense_invoice_forbidden: "You do not have permission to open or change this matching record.",
  expense_invoice_missing: "This supplier invoice is not linked to a purchase order.",
  expense_invoice_invalid: "Check the invoice references, quantities and gross amounts.",
  expense_invoice_policy_required: "An approved invoice matching policy for this invoice date and currency is required.",
  expense_invoice_lines_required: "Save the matching supplier invoice and receipt lines before submitting or approving the expense.",
  expense_invoice_legacy_reconciliation: "This order has an older approved invoice with no line allocations. Reconcile it before approving more invoices.",
  expense_invoice_receipt_quantity: "A line exceeds the unbilled receipt quantity or is not an eligible receipt for this purchase order.",
  expense_invoice_received_value: "The billed amount exceeds the total accepted value of a purchase order line.",
  expense_invoice_variance_limit: "The invoice exceeds an approved variance tolerance. Correct the invoice and its lines.",
  expense_invoice_total_mismatch: "Billed line amounts must add up to the gross expense including applicable charges.",
  expense_invoice_variance_review_required: "The price variance requires independent authorization. If the values have changed, reject and resubmit for review.",
  expense_invoice_variance_not_required: "No variance authorization is needed for these lines.",
  expense_invoice_variance_evidence: "Provide an authorization reference, a reason and any evidence required by policy.",
  expense_invoice_independent: "A user who did not create or submit this invoice must authorize the variance.",
  expense_invoice_variance_already_recorded: "A variance authorization is already recorded for this submission.",
  expense_invoice_duplicate: "Another submitted or approved invoice uses this supplier invoice number.",
  expense_invoice_duplicate_allocation: "A supplier invoice line cannot be allocated twice to the same receipt line.",
  expense_invoice_supplier_line_conflict: "Each supplier invoice line must refer to a single purchase order line. Split it across receipts only for that same order line.",
  expense_invoice_failure: "Invoice matching could not be completed.",
 },
 KU: {
  expense_invoice_forbidden: "مۆڵەتی کردنەوە یان گۆڕینی ئەم تۆمارەی هاوتاکردنت نییە.",
  expense_invoice_missing: "ئەم پسوولەی دابینکەر بە فەرمانی کڕین نەبەستراوەتەوە.",
  expense_invoice_invalid: "بەڵگە، بڕ و کۆی بڕی پسوولە بپشکنە.",
  expense_invoice_policy_required: "سیاسەتی پەسەندکراوی هاوتاکردن بۆ بەروار و دراوی پسوولە پێویستە.",
  expense_invoice_lines_required: "پێش پێشکەشکردن یان پەسەندکردنی خەرجی، هێڵە هاوتاکراوەکانی پسوولە و وەرگرتن پاشەکەوت بکە.",
  expense_invoice_legacy_reconciliation: "ئەم فەرمانە پسوولەیەکی کۆنی پەسەندکراوی بێ هێڵی دابەشکراوی هەیە. پێش پەسەندکردنی پسوولەی نوێ، ئەوە ڕێک بخە.",
  expense_invoice_receipt_quantity: "هێڵێک لە بڕی وەرگیراوی هێشتا پسوولەنەکراو زیاترە یان بۆ ئەم فەرمانە گونجاو نییە.",
  expense_invoice_received_value: "بڕی پسوولە لە کۆی بەهای وەرگیراوی هێڵێکی فەرمانی کڕین زیاترە.",
  expense_invoice_variance_limit: "جیاوازیی پسوولە لە سنووری پەسەندکراو زیاترە. پسوولە و هێڵەکانی ڕاست بکەرەوە.",
  expense_invoice_total_mismatch: "کۆی بڕی هێڵەکان دەبێت یەکسان بێت بە بڕی گشتیی خەرجی لەگەڵ تێچووەکان.",
  expense_invoice_variance_review_required: "جیاوازیی نرخ پێویستی بە مۆڵەتی سەربەخۆ هەیە. ئەگەر بڕەکان گۆڕاون، ڕەتی بکەرەوە و دووبارە بۆ پێداچوونەوە پێشکەشی بکە.",
  expense_invoice_variance_not_required: "ئەم هێڵانە پێویستیان بە مۆڵەتی جیاوازی نییە.",
  expense_invoice_variance_evidence: "بەڵگەی مۆڵەت، هۆکار و ئەو بەڵگانەی سیاسەت داوایان دەکات بنووسە.",
  expense_invoice_independent: "بەکارهێنەرێک کە پسوولەکەی دروست یان پێشکەش نەکردووە دەبێت ڕێگە بە جیاوازی بدات.",
  expense_invoice_variance_already_recorded: "مۆڵەتی جیاوازی بۆ ئەم پێشکەشکردنە پێشتر تۆمار کراوە.",
  expense_invoice_duplicate: "پسوولەیەکی تری پێشکەشکراو یان پەسەندکراو ئەم ژمارەیەی دابینکەر بەکاردێنێت.",
  expense_invoice_duplicate_allocation: "ناکرێت هەمان هێڵی پسوولە دوو جار بە هەمان هێڵی وەرگرتن ببەسترێت.",
  expense_invoice_supplier_line_conflict: "هەر هێڵێکی پسوولەی دابینکەر دەبێت تەنها بە یەک هێڵی فەرمانی کڕین ببەسترێتەوە. دابەشی بکە بەسەر وەرگرتنەکانی هەمان هێڵدا.",
  expense_invoice_failure: "هاوتاکردنی پسوولە تەواو نەبوو.",
 },
 AR: {
  expense_invoice_forbidden: "ليست لديك صلاحية لفتح سجل المطابقة هذا أو تغييره.",
  expense_invoice_missing: "فاتورة المورد هذه غير مرتبطة بأمر شراء.",
  expense_invoice_invalid: "تحقق من مراجع الفاتورة والكميات والقيم الإجمالية.",
  expense_invoice_policy_required: "تلزم سياسة مطابقة معتمدة لتاريخ الفاتورة وعملتها.",
  expense_invoice_lines_required: "احفظ بنود الفاتورة والاستلام المطابقة قبل تقديم المصروف أو اعتماده.",
  expense_invoice_legacy_reconciliation: "لهذا الأمر فاتورة قديمة معتمدة غير موزعة على البنود. سوّها قبل اعتماد فواتير جديدة.",
  expense_invoice_receipt_quantity: "الكمية تتجاوز المقبول غير المفوتر، أو أن الاستلام ليس مؤهلاً لهذا الأمر.",
  expense_invoice_received_value: "يتجاوز المبلغ المفوتر القيمة الإجمالية المقبولة لبند أمر الشراء.",
  expense_invoice_variance_limit: "تتجاوز الفاتورة حد الفرق المعتمد. صحح الفاتورة وبنودها.",
  expense_invoice_total_mismatch: "يجب أن يساوي مجموع البنود إجمالي المصروف شاملاً الرسوم المطبقة.",
  expense_invoice_variance_review_required: "يتطلب فرق السعر تفويضاً مستقلاً. إذا تغيرت القيم، ارفض الفاتورة وأعد تقديمها للمراجعة.",
  expense_invoice_variance_not_required: "لا يلزم تفويض فرق لهذه البنود.",
  expense_invoice_variance_evidence: "قدّم مرجع التفويض والسبب وأي دليل تشترطه السياسة.",
  expense_invoice_independent: "يجب أن يفوّض الفرق مستخدم لم ينشئ الفاتورة ولم يقدّمها.",
  expense_invoice_variance_already_recorded: "سُجّل تفويض فرق بالفعل لهذا التقديم.",
  expense_invoice_duplicate: "توجد فاتورة أخرى مقدّمة أو معتمدة برقم فاتورة المورد نفسه.",
  expense_invoice_duplicate_allocation: "لا يمكن توزيع بند الفاتورة مرتين على بند الاستلام نفسه.",
  expense_invoice_supplier_line_conflict: "يجب أن يشير كل بند في فاتورة المورد إلى بند واحد فقط في أمر الشراء. وزّعه على استلامات البند نفسه فقط.",
  expense_invoice_failure: "تعذر إتمام مطابقة الفاتورة.",
 },
} as const;

function languageKey(language: string | undefined) {
 return language === "KU" || language === "AR" ? language : "EN";
}
export function invoiceMatchError(code: string, language: string | undefined) {
 const locale = errors[languageKey(language)];
 return locale[code as keyof typeof locale];
}
export function invoiceMatchLabels(language: string | undefined) {
 return labels[languageKey(language)];
}
