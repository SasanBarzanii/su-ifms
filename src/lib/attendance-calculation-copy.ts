type Language = "EN" | "KU" | "AR";
const reasons = {
  review_required: ["Attendance calculation requires review.", "هەژمارکردنی ئامادەبوون پێویستی بە پێداچوونەوە هەیە.", "يتطلب احتساب الحضور المراجعة."],
  mode_not_configured: ["No approved operating mode is configured for this employee and date.", "بۆ ئەم کارمەندە لەم بەروارەدا شێوازی کارکردنی پەسەندکراو ڕێکنەخراوە.", "لم يُضبط نمط تشغيل معتمد لهذا الموظف في هذا التاريخ."],
  mode_mismatch: ["Calculation source does not match the approved employee operating mode.", "سەرچاوەی هەژمارکردن لەگەڵ شێوازی کارکردنی پەسەندکراوی کارمەند ناگونجێت.", "لا يتطابق مصدر الاحتساب مع نمط التشغيل المعتمد للموظف."],
  employee_not_employed: ["Employee is not employed on the requested date.", "کارمەند لە بەروارە داواکراوەکەدا لەسەر کار نییە.", "الموظف ليس على رأس العمل في التاريخ المطلوب."],
  schedule_not_assigned: ["No approved effective schedule assignment resolves for this employee and date.", "هیچ خشتەیەکی کاری پەسەندکراو و کاریگەر بۆ ئەم کارمەندە لەم بەروارەدا نییە.", "لا يوجد جدول عمل معتمد وسارٍ لهذا الموظف في هذا التاريخ."],
  ambiguous_schedule: ["More than one approved schedule assignment matches at the same precedence.", "زیاتر لە یەک خشتەی کاری پەسەندکراو بە هەمان پلەی پێشینەیی دەگونجێت.", "ينطبق أكثر من جدول عمل معتمد بالأولوية نفسها."],
  schedule_no_longer_approved: ["The resolved work schedule is no longer approved.", "خشتەی کاری دیاریکراو ئێستا پەسەندکراو نییە.", "لم يعد جدول العمل المحدد معتمدًا."],
  ambiguous_mode: ["More than one approved operating mode matches at the same precedence.", "زیاتر لە یەک شێوازی کارکردنی پەسەندکراو بە هەمان پلەی پێشینەیی دەگونجێت.", "ينطبق أكثر من نمط تشغيل معتمد بالأولوية نفسها."],
  rules_not_configured: ["No approved Attendance calculation rules cover this date.", "هیچ یاسایەکی پەسەندکراوی هەژمارکردنی ئامادەبوون ئەم بەروارە ناگرێتەوە.", "لا تغطي أي قاعدة معتمدة لاحتساب الحضور هذا التاريخ."],
  holiday_calendar_conflict: ["More than one approved holiday calendar applies to this employee and date.", "لەو بەروارەدا زیاتر لە یەک ساڵنامەی پشوو بۆ ئەم کارمەندە کار دەکات.", "ينطبق أكثر من تقويم عطلات معتمد على هذا الموظف في هذا التاريخ."],
  holiday_exemption_unconfigured: ["Holiday exemption behavior is not configured.", "شێوازی لێخۆشبوون بەهۆی پشوو ڕێکنەخراوە.", "لم تُضبط آلية إعفاء العطلات."],
  holiday_exempt: ["An approved assigned holiday calendar entry covers this date.", "ئەم بەروارە لە ساڵنامەی پشووی پەسەندکراودا تۆمار کراوە.", "هذا التاريخ مدرج في تقويم العطلات المعتمد والمخصص."],
  leave_overlap: ["Multiple approved leave requests overlap this attendance date.", "چەند داواکارییەکی پەسەندکراوی مۆڵەت لەم بەروارەدا لە یەک دەدەن.", "تتداخل عدة طلبات إجازة معتمدة في تاريخ الحضور هذا."],
  leave_mapping_missing: ["Approved leave exists, but its full-day attendance exemption mapping is not configured.", "مۆڵەتی پەسەندکراو هەیە بەڵام شێوازی لێخۆشبوونی ئامادەبوونی تەواوی ڕۆژەکە ڕێکنەخراوە.", "توجد إجازة معتمدة لكن لم تُضبط آلية ربطها بإعفاء الحضور ليوم كامل."],
  full_day_leave: ["An approved full-day leave request matches the configured leave measurement.", "مۆڵەتی پەسەندکراوی تەواوی ڕۆژەکە لەگەڵ پێوەری ڕێکخراوی مۆڵەت دەگونجێت.", "يتطابق طلب إجازة اليوم الكامل المعتمد مع مقياس الإجازة المضبوط."],
  partial_leave: ["Approved leave does not match the configured full-day measurement exactly.", "مۆڵەتی پەسەندکراو بە تەواوی لەگەڵ پێوەری مۆڵەتی ڕۆژێکی تەواو ناگونجێت.", "لا تتطابق الإجازة المعتمدة تمامًا مع المقياس المضبوط ليوم كامل."],
  invalid_manual_sessions: ["One or more manual sessions are malformed or lack explicit timezone offsets.", "یەک یان چەند تۆمارێکی دەستی نادروستن یان جیاوازی کاتی ناوچەیان دیاری نەکراوە.", "جلسة يدوية واحدة أو أكثر غير صالحة أو ينقصها فرق التوقيت المحدد."],
  biometric_events_required: ["Select approved biometric event references before calculation.", "پێش هەژمارکردن ڕووداوە بایۆمەترییە پەسەندکراوەکان هەڵبژێرە.", "اختر الأحداث البيومترية المعتمدة قبل الاحتساب."],
  biometric_event_conflict: ["Biometric event references are incomplete, unapproved, duplicated or ambiguous.", "ڕووداوە بایۆمەترییەکان ناتەواون، پەسەند نەکراون، دووبارەن یان ناڕوونن.", "الأحداث البيومترية غير مكتملة أو غير معتمدة أو مكررة أو ملتبسة."],
  biometric_pair_missing: ["Biometric events do not form complete ordered entry and exit pairs.", "ڕووداوە بایۆمەترییەکان جووتی تەواو و ڕیزکراوی هاتن و دەرچوون پێک ناهێنن.", "لا تكوّن الأحداث البيومترية أزواج دخول وخروج كاملة ومرتبة."],
  non_working_day: ["The approved employee schedule defines no shifts for this date; absence is not applicable.", "لە خشتەی کاری پەسەندکراودا بۆ ئەم بەروارە ژێمی کار نییە؛ غیاب هەژمار ناکرێت.", "لا توجد مناوبات في الجدول المعتمد لهذا التاريخ؛ لا يُحتسب الغياب."],
  events_on_non_workday: ["Attendance events exist on a day with no scheduled shifts.", "ڕووداوی ئامادەبوون لە ڕۆژێک هەیە کە ژێمی کاری بۆ دانەنراوە.", "توجد أحداث حضور في يوم ليس فيه أي مناوبة مجدولة."],
  no_events_incomplete: ["No attendance events are present and evidence completeness has not been confirmed.", "هیچ ڕووداوێکی ئامادەبوون نییە و تەواوی بەڵگەکان پشتڕاست نەکراوەتەوە.", "لا توجد أحداث حضور ولم يُؤكد اكتمال الأدلة."],
  full_day_rule_unconfigured: ["Full-day absence conditions are not configured.", "مەرجەکانی غیابی ڕۆژێکی تەواو ڕێکنەخراون.", "لم تُضبط شروط الغياب ليوم كامل."],
  full_day_absence: ["No valid sessions were recorded after evidence completeness was confirmed.", "دوای پشتڕاستکردنەوەی تەواوی بەڵگەکان، هیچ تۆمارێکی دروستی ئامادەبوون نەدۆزرایەوە.", "لم تُسجل جلسات حضور صالحة بعد تأكيد اكتمال الأدلة."],
  unmatched_incomplete: ["Some expected shifts have no matching attendance session and evidence is incomplete.", "هەندێک ژێمی کار تۆماری ئامادەبوونی هاوتایان نییە و بەڵگەکان ناتەواون.", "لا توجد جلسة حضور مطابقة لبعض المناوبات المتوقعة، والأدلة غير مكتملة."],
  partial_rule_unconfigured: ["Partial-session absence conditions are not configured.", "مەرجەکانی غیابی بەشێک لە ژێمی کار ڕێکنەخراون.", "لم تُضبط شروط الغياب الجزئي."],
  partial_absence: ["One or more required shifts have no complete session after evidence completeness was confirmed.", "دوای پشتڕاستکردنەوەی تەواوی بەڵگەکان، یەک یان چەند ژێمێکی کار تۆماری تەواوی ئامادەبوونیان نییە.", "تفتقر مناوبة مطلوبة واحدة أو أكثر إلى جلسة مكتملة بعد تأكيد اكتمال الأدلة."],
  session_count_mismatch: ["The number of attendance sessions does not match the approved schedule shifts.", "ژمارەی تۆمارەکانی ئامادەبوون لەگەڵ ژمارەی ژێمەکانی خشتەی پەسەندکراو ناگونجێت.", "لا يطابق عدد جلسات الحضور عدد المناوبات في الجدول المعتمد."],
  timing_rule_unconfigured: ["Lateness and early-departure activation must be explicitly configured.", "چالاککردنی یاساکانی دواکەوتن و دەرچوونی پێشوەخت دەبێت بە ڕوونی ڕێک بخەیت.", "يجب ضبط تفعيل احتساب التأخر والمغادرة المبكرة صراحةً."],
  late_settings_incomplete: ["Enabled lateness rules require a grace period and complete rounding settings.", "یاساکانی دواکەوتن پێویستیان بە ماوەی لێبوردن و ڕێکخستنی تەواوی گردکردنەوە هەیە.", "تتطلب قواعد التأخر المفعّلة فترة سماح وإعدادات تقريب مكتملة."],
  early_settings_incomplete: ["Enabled early-departure rules require a threshold and complete rounding settings.", "یاساکانی دەرچوونی پێشوەخت پێویستیان بە ئاستێکی دیاریکراو و ڕێکخستنی تەواوی گردکردنەوە هەیە.", "تتطلب قواعد المغادرة المبكرة المفعّلة حدًا محددًا وإعدادات تقريب مكتملة."],
  session_time_order: ["A session end must be after its start.", "کاتی کۆتایی تۆماری ئامادەبوون دەبێت دوای کاتی دەستپێک بێت.", "يجب أن تكون نهاية الجلسة بعد بدايتها."],
  session_outside_shift: ["An attendance session does not overlap its resolved scheduled shift.", "تۆمارێکی ئامادەبوون هیچ کاتێکی هاوبەشی لەگەڵ ژێمی کاری دیاریکراو نییە.", "لا تتداخل جلسة حضور مع مناوبتها المجدولة."],
  schedule_comparison: ["Attendance sessions were compared with the approved effective schedule and calculation policy.", "تۆمارەکانی ئامادەبوون بە خشتەی کاریگەر و سیاسەتی هەژمارکردنی پەسەندکراو بەراورد کران.", "قورنت جلسات الحضور بالجدول الساري وسياسة الاحتساب المعتمدة."],
  missing_punch_unclassified: ["Biometric punches are incomplete; the approved policy leaves this day unclassified.", "تۆمارە بایۆمەترییەکان ناتەواون؛ بەپێی سیاسەتی پەسەندکراو، ئەم ڕۆژە پۆلێن ناکرێت.", "البصمات غير مكتملة؛ تترك السياسة المعتمدة هذا اليوم دون تصنيف."],
  missing_punch_policy_required: ["No approved action is configured for incomplete biometric punches.", "هیچ ڕێکارێکی پەسەندکراو بۆ تۆماری بایۆمەتری ناتەواو ڕێکنەخراوە.", "لا يوجد إجراء معتمد للبصمات غير المكتملة."],
  corrected_biometric_evidence: ["Approved corrected register evidence requires review before biometric financial processing.", "بەڵگەی پەسەندکراوی ڕاستکردنەوەی تۆمار پێویستی بە پێداچوونەوە هەیە پێش هەژمارکردنی دارایی بە شێوازی بایۆمەتری.", "تتطلب أدلة تصحيح السجل المعتمدة مراجعة قبل المعالجة المالية البيومترية."],
} as const;
type Code = keyof typeof reasons;
const historicalReasons = new Map<string,Code>([
  ...Object.entries(reasons).map(([code, values]) => [values[0], code as Code] as const),
  ["The approved employee schedule defines no shifts for this weekday.", "non_working_day"],
  ["Operating mode is not configured.", "mode_not_configured"],
  ["Schedule assignment is ambiguous.", "ambiguous_schedule"],
]);

export function attendanceCalculationReason(language: Language, code: unknown, rawReason: string | null) {
  if (!rawReason && !code) return "—";
  const key = typeof code === "string" && Object.hasOwn(reasons, code)
    ? code as Code : historicalReasons.get(rawReason ?? "") ?? "review_required";
  if (language === "EN" && key === "review_required" && rawReason) return rawReason;
  return reasons[key][language === "KU" ? 1 : language === "AR" ? 2 : 0];
}
