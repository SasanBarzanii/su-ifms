type LocaleCopy = readonly [string,string];
const verbs:Readonly<Record<string,LocaleCopy>>={
 view:["بینینی","عرض"],manage:["بەڕێوەبردنی","إدارة"],approve:["پەسەندکردنی","اعتماد"],
 request:["داواکردنی","طلب"],record:["تۆمارکردنی","تسجيل"],confirm:["پشتڕاستکردنەوەی","تأكيد"],
 export:["هەناردەکردنی","تصدير"],import:["هاوردەکردنی","استيراد"],reject:["ڕەتکردنەوەی","رفض"],
 create:["دروستکردنی","إنشاء"],update:["نوێکردنەوەی","تحديث"],delete:["سڕینەوەی","حذف"],
 review:["پێداچوونەوە بە","مراجعة"],calculate:["هەژمارکردنی","احتساب"],aggregate:["کۆکردنەوەی","تجميع"],
 acknowledge:["دانپێدانانی","الإقرار بـ"],reopen:["دووبارەکردنەوەی","إعادة فتح"],use:["بەکارهێنانی","استخدام"],
 reconcile:["هاوسەنگکردنی","مطابقة"],cancel:["هەڵوەشاندنەوەی","إلغاء"],decide:["بڕیاردان لەسەر","البت في"],
};
const subjects:Readonly<Record<string,LocaleCopy>>={
 accounting:["ژمێریاری","المحاسبة"],adjustments:["ڕێکخستنەکان","التسويات"],assignments:["سپاردنەکان","التكليفات"],
 assets:["سامانەکان","الأصول"],audit:["چاودێری","التدقيق"],awards:["یارمەتییە پەسەندکراوەکان","المنح المقررة"],
 budget:["بودجە","الموازنة"],calculations:["هەژمارەکان","الحسابات"],calendar_assignments:["سپاردنی ڕۆژژمێرەکان","تعيينات التقويمات"],
 calendars:["ڕۆژژمێرەکان","التقويمات"],correction:["ڕاستکردنەوە","التصحيح"],corrections:["ڕاستکردنەوەکان","التصحيحات"],
 device_events:["ڕووداوەکانی ئامێر","أحداث الأجهزة"],device_mappings:["بەستنەوەی ئامێرەکان","تعيينات الأجهزة"],
 devices:["ئامێرەکان","الأجهزة"],disbursements:["خەرجکردنەکان","الدفعات المصروفة"],employment:["دامەزراندن","التوظيف"],
 enrollments:["تۆمارکردنی خوێندکاران","تسجيل الطلبة"],evidence:["بەڵگەکان","الأدلة"],
 financial_classifications:["پۆلێنکردنە دارایییەکان","التصنيفات المالية"],financial_close:["داخستنی دارایی","الإقفال المالي"],
 financial_events:["ڕووداوە دارایییەکان","الأحداث المالية"],financial_handoff:["گواستنەوەی دارایی","التسليم المالي"],
 financial_impact_periods:["ماوەکانی کاریگەریی دارایی","فترات الأثر المالي"],financial_impacts:["کاریگەرییە دارایییەکان","الآثار المالية"],
 financial_policies:["سیاسەتە دارایییەکان","السياسات المالية"],high:["ئاستی باڵا","المستوى الأعلى"],
 historical_invoice:["پسووڵەی مێژوویی","الفاتورة التاريخية"],invoice_variance:["جیاوازیی پسووڵە","فرق الفاتورة"],
 leave_accruals:["کۆبوونەوەی مۆڵەت","استحقاقات الإجازات"],leave_balance_adjustments:["ڕێکخستنی باڵانسی مۆڵەت","تسويات رصيد الإجازة"],
 leave_balances:["باڵانسەکانی مۆڵەت","أرصدة الإجازات"],leave_carry_forward:["گواستنەوەی مۆڵەت","ترحيل الإجازات"],
 leave_expiry:["بەسەرچوونی مۆڵەت","انتهاء صلاحية الإجازات"],leave_requests:["داواکارییەکانی مۆڵەت","طلبات الإجازات"],
 lifecycle:["خولی ژیان","دورة الحياة"],modes:["شێوازەکانی کارپێکردن","أوضاع التشغيل"],operational:["ڕاپۆرتە کارگێڕییەکان","التقارير التشغيلية"],
 org_structure:["پێکهاتەی ڕێکخراوەیی","الهيكل التنظيمي"],own:["تۆمارەکانی خۆی","السجلات الخاصة"],
 payment_evidence:["بەڵگەی پارەدان","أدلة الدفع"],
 payment:["پارەدان","الدفع"],payment_corrections:["ڕاستکردنەوەکانی پارەدان","تصحيحات المدفوعات"],
 payment_correction_execution:["جێبەجێکردنی ڕاستکردنەوەی پارەدان","تنفيذ تصحيح الدفع"],
 payment_correction_settlement:["یەکلاکردنەوەی ڕاستکردنەوەی پارەدان","تسوية تصحيح الدفع"],
 payments:["پارەدانەکان","المدفوعات"],payroll:["مووچە","الرواتب"],payroll_base:["بنەمای مووچە","أساس الرواتب"],
 performance_reviews:["هەڵسەنگاندنەکانی کارایی","تقييمات الأداء"],period:["ماوە","الفترة"],plans:["پلانەکان","الخطط"],
 procurement:["کڕین و دابینکردن","المشتريات"],professional_records:["تۆمارە پیشەییەکان","السجلات المهنية"],
 programs:["بەرنامەکان","البرامج"],recovery:["گەڕاندنەوەی پارە","استرداد الأموال"],schedules:["خشتەکانی کات","الجداول"],
 sensitive:["زانیارییە هەستیارەکان","البيانات الحساسة"],separations:["کۆتاییهێنان بە دامەزراندن","إنهاء الخدمة"],
 student_finance:["داراییی خوێندکاران","الشؤون المالية للطلبة"],accounts:["هەژمارەکان","الحسابات"],
};
const standalone:Readonly<Record<string,LocaleCopy>>={
 adjust:["ڕێکخستن","إجراء تسوية"],archive:["ئەرشیفکردن","أرشفة"],award:["پێدانی یارمەتی","منح"],
 calculate:["هەژمارکردن","احتساب"],cancel:["هەڵوەشاندنەوە","إلغاء"],configure:["ڕێکخستن","ضبط الإعدادات"],
 correct:["ڕاستکردنەوە","تصحيح"],dispose:["لەکارخستن","استبعاد"],edit:["دەستکاریکردن","تحرير"],pay:["پارەدان","دفع"],
 prepare:["ئامادەکردن","إعداد"],receive:["وەرگرتن","استلام"],reverse:["پێچەوانەکردنەوە","عكس"],
 scope_admin:["بەڕێوەبردنی مەودای دەستگەیشتن","إدارة نطاق الوصول"],settle:["یەکلاکردنەوە","تسوية"],
 submit:["پێشکەشکردن","إرسال"],view:["بینین","عرض"],manage:["بەڕێوەبردن","إدارة"],
 approve:["پەسەندکردن","اعتماد"],record:["تۆمارکردن","تسجيل"],export:["هەناردەکردن","تصدير"],
 create:["دروستکردن","إنشاء"],delete:["سڕینەوە","حذف"],review:["پێداچوونەوە","مراجعة"],reject:["ڕەتکردنەوە","رفض"],
};
export function permissionActionLabel(action:string,language:string) {
 if(language!=="KU"&&language!=="AR")return action.replaceAll("_"," ");
 const index=language==="KU"?0:1;
 if(Object.hasOwn(standalone,action))return standalone[action][index];
 const boundary=action.indexOf("_");
 if(boundary<1)return action;
 const verb=action.slice(0,boundary),subject=action.slice(boundary+1);
 if(!Object.hasOwn(verbs,verb)||!Object.hasOwn(subjects,subject))return action;
 return `${verbs[verb][index]} ${subjects[subject][index]}`;
}
