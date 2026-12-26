type Translation = readonly [english: string, sorani: string, arabic: string];

export function studentFinanceText(copy: Translation, language: string): string {
  return copy[language === "KU" ? 1 : language === "AR" ? 2 : 0];
}

export function studentFinanceLocale(language: string): string {
  return language === "KU" ? "ckb" : language === "AR" ? "ar" : "en";
}

export function studentFinanceDirection(language: string): "ltr" | "rtl" {
  return language === "KU" || language === "AR" ? "rtl" : "ltr";
}

const workflowLabels: Readonly<Record<string, Translation>> = {
  "Bachelor's":["Bachelor's","بەکالۆریۆس","بكالوريوس"],
  "Master's":["Master's","ماستەر","ماجستير"],
  PhD:["PhD","دکتۆرا","دكتوراه"],
  "Higher Diploma":["Higher Diploma","دیپلۆمی باڵا","دبلوم عالٍ"],
  morning:["Morning","بەیانی","صباحي"],
  parallel:["Parallel","هاوتەریب","موازٍ"],
  evening:["Evening","ئێواران","مسائي"],
  cash:["Cash","نەختینە","نقداً"],
  bank_transfer:["Bank transfer","گواستنەوەی بانکی","تحويل مصرفي"],
  pos:["Point of sale","خاڵی فرۆشتن","نقطة بيع"],
  posted:["Posted","گوازراوەتەوە بۆ دەفتەر","مرحل"],
  reversed:["Reversed","پێچەوانە کراوەتەوە","معكوس"],
  voided:["Voided","پوچەڵکراوەتەوە","مبطل"],
  open:["Open","کراوە","مفتوح"],
  locked:["Locked","قفڵکراو","مقفل"],
  settled:["Settled","یەکلا کراوەتەوە","مسوّى"],
  reconciled:["Reconciled","مطابەقە کراوە","تمت مطابقته"],
  received:["Received","وەرگیراوە","مستلم"],
  partially_received:["Partially received","بەشێکی وەرگیراوە","مستلم جزئياً"],
  issued:["Issued","دەرکراوە","صادر"],
  in_service:["In service","لە خزمەتدایە","في الخدمة"],
  disposed:["Disposed","لە تۆمار دەرکراوە","مستبعد"],
  draft:["Draft","ڕەشنووس","مسودة"],
  active:["Active","چالاک","نشط"],
  closed:["Closed","داخراو","مغلق"],
  pending:["Pending","چاوەڕوانی بڕیار","قيد النظر"],
  submitted:["Submitted","پێشکەشکراو","مقدم"],
  approved:["Approved","پەسەندکراو","معتمد"],
  rejected:["Rejected","ڕەتکراوەتەوە","مرفوض"],
  superseded:["Superseded","جێگۆڕکێی پێکراو","تم استبداله"],
  withdrawn:["Withdrawn","کشێنراوەتەوە","مسحوب"],
  revoked:["Revoked","پوچەڵکراوەتەوە","أُلغي اعتماده"],
  cancelled:["Cancelled","هەڵوەشاوە","ملغى"],
  completed:["Completed","تەواوکراو","مكتمل"],
  suspended:["Suspended","ڕاگیراو","معلق"],
  paid:["Paid","دراوە","مدفوع"],
  partial:["Partially paid","بەشێکی دراوە","مدفوع جزئياً"],
  unpaid:["Unpaid","نەدراوە","غير مدفوع"],
  overdue:["Overdue","دواکەوتوو","متأخر السداد"],
  waived:["Waived","لێخۆشبووە","معفى منه"],
  discount:["Discount","داشکاندن","خصم"],
  waiver:["Waiver","لێخۆشبوون لە پارەدان","إعفاء"],
  increase:["Increase","زیادکردن","زيادة"],
  fixed:["Fixed amount","بڕی جێگیر","مبلغ ثابت"],
  percentage:["Percentage","ڕێژەی سەدی","نسبة مئوية"],
  create:["Created","دروستکراوە","إنشاء"],
  update:["Updated","نوێکراوەتەوە","تحديث"],
  archive:["Archived","ئەرشیف کراوە","أرشفة"],
  STUDENT_CREATED:["Student registered","خوێندکار تۆمار کراوە","تسجيل طالب"],
  STUDENT_UPDATED:["Student details updated","زانیارییەکانی خوێندکار نوێ کرانەوە","تحديث بيانات الطالب"],
  STUDENT_ARCHIVED:["Student archived","خوێندکار ئەرشیف کراوە","أرشفة طالب"],
  ENROLLMENT_CREATED:["Enrollment added","تۆمارکردن زیاد کراوە","إضافة تسجيل"],
  ENROLLMENT_UPDATED:["Enrollment updated","تۆمارکردن نوێ کراوەتەوە","تحديث التسجيل"],
};

export function studentFinanceWorkflowLabel(value: string, language: string): string {
  if (language !== "KU" && language !== "AR") return value;
  return Object.hasOwn(workflowLabels, value) ? studentFinanceText(workflowLabels[value], language) : value;
}

const automaticAuditDescriptions: Readonly<Record<string, string>> = {
  STUDENT_CREATED: "Student record created",
  STUDENT_UPDATED: "Student record updated",
  STUDENT_ARCHIVED: "Student record archived",
  ENROLLMENT_CREATED: "Student enrollment record created",
  ENROLLMENT_UPDATED: "Student enrollment record updated",
};

export function studentFinanceAuditText(action: string, description: string, language: string): string {
  const actionLabel = studentFinanceWorkflowLabel(action, language);
  return actionLabel !== action && automaticAuditDescriptions[action] === description
    ? actionLabel
    : [actionLabel, description].filter(Boolean).join(" · ");
}

export function studentFinanceName(base: string, sorani: string | null | undefined, arabic: string | null | undefined, language: string): string {
  const candidate = language === "KU" ? sorani : language === "AR" ? arabic : null;
  return candidate?.trim() ? candidate : base;
}

const errorTranslations: Readonly<Record<string, readonly [string, string]>> = {
  "No approved Student Finance academic options apply on this date. Configure and approve them in Institutional Configuration.":["بۆ ئەم بەروارە هیچ هەڵبژاردەیەکی ئەکادیمی پەسەندکراو نییە. لە ڕێکخستنە دامەزراوەییەکان دایانبنێ و پەسەندیان بکە.","لا توجد خيارات أكاديمية معتمدة لهذا التاريخ. اضبطها واعتمدها في الإعدادات المؤسسية."],
  "Select a study level and study mode approved for the effective date.":["ئاست و شێوازی خوێندنی پەسەندکراو بۆ بەرواری جێبەجێبوون دیاری بکە.","اختر مستوى ونمط دراسة معتمدين لتاريخ السريان."],
  "That student number is already registered.":["ئەم ژمارەی خوێندکارە پێشتر تۆمار کراوە.","هذا الرقم الطلابي مسجل مسبقاً."],
  "Student not found or archived.":["تۆماری خوێندکار نەدۆزرایەوە یان ئەرشیف کراوە.","سجل الطالب غير موجود أو مؤرشف."],
  "Student not found or already archived.":["تۆماری خوێندکار نەدۆزرایەوە یان پێشتر ئەرشیف کراوە.","سجل الطالب غير موجود أو مؤرشف مسبقاً."],
  "Enrollment or active student not found.":["تۆماری ناونوسین یان خوێندکاری چالاک نەدۆزرایەوە.","لم يُعثر على التسجيل أو الطالب النشط."],
  "Enter a valid student number, name, contact details, admission date and initial enrollment.":["ژمارە و ناوی خوێندکار، زانیاریی پەیوەندی، بەرواری وەرگرتن و ناونوسینی سەرەتایی بە دروستی بنووسە.","أدخل رقماً واسم طالب وبيانات اتصال وتاريخ قبول وتسجيلاً أولياً صحيحة."],
  "Enter valid student identity and contact details.":["زانیارییەکانی ناسنامە و پەیوەندیی خوێندکار بە دروستی بنووسە.","أدخل بيانات هوية الطالب والاتصال الصحيحة."],
  "Enter a consecutive academic year, faculty, department, study level, study mode and valid dates.":["ساڵی خوێندنی بەدوای یەکدا، کۆلێژ، بەش، ئاست و جۆری خوێندن و بەرواری دروست بنووسە.","أدخل سنة أكاديمية متتالية والكلية والقسم والمرحلة ونوع الدراسة وتواريخ صحيحة."],
  "That programme code already exists.":["ئەم کۆدی بەرنامەیە پێشتر تۆمار کراوە.","رمز البرنامج مسجل مسبقاً."],
  "That payment reference is already recorded for this award.":["ئەم ئاماژەی پارەدانە پێشتر بۆ ئەم یارمەتییە تۆمار کراوە.","مرجع الدفع مسجل مسبقاً لهذه المنحة."],
  "Check the grant programme details and source reference.":["زانیارییەکانی بەرنامەی یارمەتی و ئاماژەی سەرچاوە بپشکنە.","تحقق من تفاصيل برنامج المنحة ومرجع المصدر."],
  "Check the student, programme, award amount, dates and approval references.":["خوێندکار، بەرنامە، بڕی یارمەتی، بەروارەکان و ئاماژەکانی پەسەندکردن بپشکنە.","تحقق من الطالب والبرنامج ومبلغ المنحة والتواريخ ومراجع الموافقة."],
  "Check the payment amount, dates, payer and supporting references.":["بڕی پارەدان، بەروارەکان، پارەدەر و ئاماژەکانی بەڵگە بپشکنە.","تحقق من مبلغ الدفع والتواريخ والجهة الدافعة والمراجع المؤيدة."],
  "Enter a valid policy effective date.":["بەروارێکی دروست بۆ دەستپێکی کارپێکردنی سیاسەتەکە بنووسە.","أدخل تاريخ سريان صالحاً للسياسة."],
  "Student Grants policy options are not configured for this effective date, or one of the selected options is not allowed. Configure the options in Settings & Users.":["هەڵبژاردەکانی سیاسەتی یارمەتیی خوێندکاران بۆ ئەم بەروارە ڕێک نەخراون، یان هەڵبژاردەیەک ڕێگەپێدراو نییە. لە ڕێکخستنی دامەزراوەیی بیپشکنە.","خيارات سياسة المنح غير مضبوطة لهذا التاريخ، أو أحد الخيارات المحددة غير مسموح به. راجع الإعدادات المؤسسية."],
  "Student Grants payment options or payer rules are not configured for this programme.":["هەڵبژاردەکانی پارەدان یان ڕێساکانی پارەدەر بۆ ئەم بەرنامەیە ڕێک نەخراون.","لم تُضبط خيارات الدفع أو قواعد الجهة الدافعة لهذا البرنامج."],
  "Student Grants currency options are not configured for this programme, or the selected currency is not allowed.":["دراوە ڕێگەپێدراوەکان بۆ ئەم بەرنامەیە ڕێک نەخراون، یان دراوی هەڵبژێردراو ڕێگەپێدراو نییە.","لم تُضبط خيارات العملة لهذا البرنامج، أو العملة المحددة غير مسموح بها."],
  "A valid plan effective period is required.":["ماوەیەکی دروست بۆ کارپێکردنی پلانەکە پێویستە.","يلزم نطاق سريان صالح للخطة."],
  "Installment lines required.":["لانیکەم یەک هێڵی قست پێویستە.","يلزم إدخال قسط واحد على الأقل."],
  "Select a student, fee schedule and plan.":["خوێندکار، خشتەی کرێ و پلانی قست هەڵبژێرە.","اختر طالباً وجدول رسوم وخطة أقساط."],
  "Select an installment.":["قستێک هەڵبژێرە.","اختر قسطاً."],
  "Tuition record already exists.":["ئەم تۆماری کرێی خوێندنە پێشتر هەیە.","سجل الرسوم الدراسية هذا موجود مسبقاً."],
  "Enter a positive annual fee with at most 16 integral digits and two decimal places.":["کرێیەکی ساڵانەی ئەرێنی بنووسە کە بەر لە خاڵ زۆرترین ١٦ ژمارە و دوای خاڵ زۆرترین دوو ژمارە بێت.","أدخل رسوماً سنوية موجبة بحد أقصى 16 رقماً قبل الفاصلة العشرية ومنزلتين عشريتين."],
  "Tuition action failed validation.":["زانیارییە داواکراوەکان و سیاسەتی پەسەندکراو بپشکنە.","تحقق من البيانات المطلوبة والسياسة المعتمدة."],
  "The receipt window was blocked. Allow pop-ups and try printing again.":["پەنجەرەی پسووڵە ڕاگیرا. ڕێگە بە پەنجەرەی دەرپەڕیو بدە و دووبارە هەوڵی چاپکردن بدە.","حُجبت نافذة الإيصال. اسمح بالنوافذ المنبثقة وأعد محاولة الطباعة."],
};

/** Keep direct HTTP details out of the localized UI; keep actionable known validation messages. */
export function studentFinanceError(error: unknown, language: string, fallback: string): string {
  if (!(error instanceof Error)) return fallback;
  const message = error.message;
  if (language !== "KU" && language !== "AR") return message || fallback;
  const index = language === "KU" ? 0 : 1;
  if (Object.hasOwn(errorTranslations, message)) return errorTranslations[message][index];
  if (/permissions? (?:are )?required|not authorized|do not have permission|permission denied|^not allowed/i.test(message)) {
    return studentFinanceText(["You do not have permission for this action.","مۆڵەتی ئەنجامدانی ئەم کردارەت نییە.","ليس لديك صلاحية لتنفيذ هذا الإجراء."], language);
  }
  return fallback;
}
