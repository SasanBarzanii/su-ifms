import { opsText } from "./operations-copy";

type Language = "EN" | "KU" | "AR";
type Translation = readonly [string, string, string];

const copy = {
  load: ["Unable to load leave balances. Try again or contact your administrator.", "بارکردنی باڵانسەکانی مۆڵەت سەرکەوتوو نەبوو. دووبارە هەوڵ بدە یان پەیوەندی بە بەڕێوەبەرەوە بکە.", "تعذر تحميل أرصدة الإجازات. أعد المحاولة أو اتصل بالمسؤول."],
  action: ["Unable to complete the leave balance operation. Check the approved rule and entered details, or contact your administrator.", "ئەنجامدانی کرداری باڵانسی مۆڵەت سەرکەوتوو نەبوو. یاسای پەسەندکراو و وردەکارییە تۆمارکراوەکان بپشکنە یان پەیوەندی بە بەڕێوەبەرەوە بکە.", "تعذر إكمال عملية رصيد الإجازات. تحقق من القاعدة المعتمدة والبيانات المدخلة أو اتصل بالمسؤول."],
  auth: ["Your session has expired. Sign in again.", "دانیشتنەکەت بەسەرچووە. دووبارە بچۆ ژوورەوە.", "انتهت جلستك. سجّل الدخول مرة أخرى."],
  invalid: ["Check the required leave details and dates.", "وردەکاری و بەروارە پێویستەکانی مۆڵەت بپشکنە.", "تحقق من تفاصيل الإجازة والتواريخ المطلوبة."],
  duplicate: ["This batch or decision already exists or cannot be posted. Refresh the register before continuing.", "ئەم کۆمەڵە یان بڕیارە پێشتر هەیە یان ناتوانرێت تۆمار بکرێت. پێش بەردەوامبوون تۆمارەکە نوێ بکەرەوە.", "هذه الدفعة أو القرار موجود بالفعل أو لا يمكن ترحيله. حدّث السجل قبل المتابعة."],
  independent: ["The creator cannot approve their own adjustment or batch.", "دروستکەر ناتوانێت گۆڕانکاری یان کۆمەڵەی خۆی پەسەند بکات.", "لا يمكن للمنشئ اعتماد تعديله أو دفعته بنفسه."],
  policy: ["An approved entitlement rule must explicitly allow the requested operation, leave type, unit and date.", "یاسای مافی پەسەندکراو دەبێت بە ڕوونی ڕێگە بە کردار، جۆری مۆڵەت، یەکە و بەرواری داواکراو بدات.", "يجب أن تسمح قاعدة الاستحقاق المعتمدة صراحة بالعملية ونوع الإجازة والوحدة والتاريخ المطلوبين."],
  changed: ["The leave balance changed since batch creation. Reject the outdated batch and create a fresh batch before approval.", "باڵانسی مۆڵەت لە دوای دروستکردنی کۆمەڵەکە گۆڕاوە. کۆمەڵە کۆنەکە ڕەت بکەرەوە و پێش پەسەندکردن کۆمەڵەیەکی نوێ دروست بکە.", "تغير رصيد الإجازة منذ إنشاء الدفعة. ارفض الدفعة القديمة وأنشئ دفعة جديدة قبل الاعتماد."],
} as const satisfies Record<string, Translation>;

const loadMessages = ["Unable to load leave balances.", "Unable to retrieve leave balances.", "Unable to retrieve employees.", "Invalid HR history filters."];
const invalidMessages = ["Invalid request body.", "Enter valid adjustment details.", "Enter a valid adjustment decision.", "Enter a valid leave type, unit and expiry date.", "Enter a valid leave type, unit and period.", "Enter a valid leave type, unit and accrual period.", "Enter a valid carry-forward decision.", "Enter a valid accrual decision.", "Enter a valid expiry decision."];
const independentMessages = ["The adjustment creator cannot approve their own adjustment.", "The batch creator cannot approve their own carry-forward batch.", "The batch creator cannot approve their own accrual batch.", "The batch creator cannot approve their own expiry batch."];
const duplicateMessages = ["This adjustment has already been decided or cannot be posted.", "An accrual batch already exists for this policy and period.", "This carry-forward batch has already been decided.", "This accrual batch has already been decided.", "This expiry batch has already been decided.", "A pending or approved carry-forward batch already exists for this leave period.", "Another carry-forward batch has already been approved for this period."];
const policyMessages = ["Permission or approved entitlement policy requirements were not met.", "Adjustment must match an approved rule that explicitly permits manual adjustments.", "One approved HR policy version must cover the entire carry-forward period.", "Leave type and unit must be configured for this period."];
const changedMessages = ["An employee leave balance changed after batch creation. Reject this batch and create a fresh batch before approval."];

/** Translate known workflow messages and fail closed for unexpected text. */
export function hrLeaveBalanceError(language: Language, message: string, operation: "load" | "action"): string {
  if (message.startsWith("You do not have permission") || message.startsWith("You are not authorized")) {
    return opsText(language, "You do not have permission to perform this operation.");
  }
  const key = message === "Authentication required." ? "auth"
    : independentMessages.includes(message) ? "independent"
    : duplicateMessages.includes(message) ? "duplicate"
    : changedMessages.includes(message) ? "changed"
    : policyMessages.includes(message) ? "policy"
    : invalidMessages.includes(message) ? "invalid"
    : loadMessages.includes(message) ? "load"
    : operation;
  return copy[key][language === "KU" ? 1 : language === "AR" ? 2 : 0];
}
