import { accountingText } from "./accounting-ui-language";
import { accountingUiCopy } from "@/src/lib/accounting-ui-copy";

const additionalCopy: Record<string, readonly [string, string]> = {
  "You do not have permission to view planned budget records.": ["مۆڵەتی بینینی تۆمارە پلاندانراوەکانی بودجەت نییە.", "ليست لديك صلاحية عرض سجلات الموازنة المخططة."],
  "You do not have permission to create budget allocations.": ["مۆڵەتی دروستکردنی تەرخانکراوەکانی بودجەت نییە.", "ليست لديك صلاحية إنشاء مخصصات الموازنة."],
  "You do not have permission to edit budget allocations.": ["مۆڵەتی دەستکاریکردنی تەرخانکراوەکانی بودجەت نییە.", "ليست لديك صلاحية تعديل مخصصات الموازنة."],
  "A valid financial year is required.": ["ساڵێکی دارایی دروست پێویستە.", "يلزم تحديد سنة مالية صحيحة."],
  "A valid account filter is required.": ["پاڵاوتنێکی دروستی هەژمار پێویستە.", "يلزم إدخال مرشح حساب صالح."],
  "Enter a valid financial year, eligible account, and amount with up to two decimal places.": ["ساڵی دارایی دروست، هەژماری شیاو و بڕێک بە زۆرترین دوو خانەی دەیی بنووسە.", "أدخل سنة مالية صحيحة وحساباً مؤهلاً ومبلغاً بمنزلتين عشريتين على الأكثر."],
  "An allocation already exists for this account and financial year. Edit the existing allocation instead.": ["تەرخانکراوێک بۆ ئەم هەژمار و ساڵە داراییە هەیە. تەرخانکراوەکە دەستکاری بکە.", "يوجد مخصص لهذا الحساب والسنة المالية بالفعل. عدّل المخصص الحالي بدلاً من ذلك."],
  "The selected account is not eligible for a budget allocation.": ["هەژمارە هەڵبژێردراوەکە بۆ تەرخانکردنی بودجە شیاو نییە.", "الحساب المحدد غير مؤهل لمخصص الموازنة."],
  "Enter a valid allocation and amount with up to two decimal places.": ["تەرخانکراوێکی دروست و بڕێک بە زۆرترین دوو خانەی دەیی بنووسە.", "أدخل مخصصاً صالحاً ومبلغاً بمنزلتين عشريتين على الأكثر."],
  "The allocation was not found or is not accessible.": ["تەرخانکراوەکە نەدۆزرایەوە یان دەستڕاگەیشتن پێی نییە.", "لم يتم العثور على المخصص أو لا يمكن الوصول إليه."],
  "Unable to confirm allocation update. Refresh the register before trying again.": ["نەتوانرا نوێکردنەوەی تەرخانکراو پشتڕاست بکرێتەوە. پێش هەوڵدانەوە تۆمارەکە نوێ بکەوە.", "تعذّر تأكيد تحديث المخصص. حدّث السجل قبل إعادة المحاولة."],
  "Unable to confirm allocation creation. Refresh the register before trying again.": ["نەتوانرا دروستکردنی تەرخانکراو پشتڕاست بکرێتەوە. پێش هەوڵدانەوە تۆمارەکە نوێ بکەوە.", "تعذّر تأكيد إنشاء المخصص. حدّث السجل قبل إعادة المحاولة."],
};

/** Map known API validation messages to the selected language; do not display transport/server exception text. */
export function budgetErrorMessage(value: unknown, fallback: string) {
  return typeof value === "string" && (Object.hasOwn(additionalCopy, value) || Object.hasOwn(accountingUiCopy, value)) ? value : fallback;
}

export function budgetRegisterText(message: string, language: "EN" | "KU" | "AR") {
  if (language === "EN") return message;
  return additionalCopy[message]?.[language === "KU" ? 0 : 1] ?? accountingText(message, language);
}

export function budgetAmountInputLabel(account: string, language: "EN" | "KU" | "AR") {
  return language === "KU" ? `بڕی پلاندانراو بۆ ${account}` : language === "AR" ? `المبلغ المخطط للحساب ${account}` : `Planned amount for ${account}`;
}
