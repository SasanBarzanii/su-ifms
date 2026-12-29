"use client";
import { currentRegisterSnapshot } from "@/src/lib/workforce-register-freshness";
import { localCalendarDate, utcCalendarDate } from "@/src/lib/calendar-date";

import {grantPaymentPayload} from "@/src/lib/student-grant-payment";
import { createDatedOptionRequests } from "@/src/lib/dated-option-requests";
import StudentRegisterPager from "@/components/student-register-pager";
import StudentGrantRecoveriesPanel from "@/components/student-grant-recoveries-panel";
import { useCallback, useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import { studentFinanceDirection, studentFinanceError, studentFinanceName, studentFinanceText, studentFinanceWorkflowLabel } from "@/src/lib/student-finance-ui";

type Program = {
 id:string; program_code:string; name:string; name_ku:string|null; name_ar:string|null;
 grant_type:string; funding_source:string; funding_organization:string; administration_mode:string;
 academic_year:string|null; payment_frequency:string; default_amount:string|null; currency:string;
 effective_from:string; effective_to:string|null; source_reference:string; status:string;
};
type Student = {id:string;student_number:string;full_name:string;full_name_ku:string|null;full_name_ar:string|null;student_enrollments:{id:string;academic_year:string;is_current:boolean;faculty_name:string;department_name:string}[]};
type Award = {
 id:string;program_id:string;student_id:string;award_amount:string;currency:string;start_date:string;end_date:string|null;
 eligibility_category:string|null;eligibility_reference:string;approval_reference:string;status:string;decision_reference:string|null;
 student_grant_programs:{name:string;name_ku:string|null;name_ar:string|null;program_code:string;administration_mode:string;funding_source:string;payment_frequency:string}|null;
 students:{student_number:string;full_name:string;full_name_ku:string|null;full_name_ar:string|null}|null;
};
type Disbursement = {id:string;award_id:string;period_start:string|null;period_end:string|null;amount:string;currency:string;payment_date:string;payer_type:string;payment_reference:string;source_reference:string;recorded_before_payment_date?:boolean;evidence_reviewed_at?:string|null;evidence_review_reference?:string|null};
type PolicyOption = {value:string;label_en?:string;label_ku?:string;label_ar?:string;requires_period?:boolean;funding_responsibility?:"university_funds"|"third_party_funds";entitlement_periods?:{start_date:string;end_date:string}[]};
type PolicyOptions = {allow_third_party_record_void?:boolean;grant_types?:PolicyOption[];funding_sources?:PolicyOption[];administration_modes?:PolicyOption[];payment_frequencies?:PolicyOption[];currencies?:PolicyOption[];payer_types?:PolicyOption[];payment_channels?:PolicyOption[];payer_compatibility?:Record<string,string[]>};
type Props = {language:string;canView:boolean;canManagePrograms:boolean;canAward:boolean;canRecordDisbursements:boolean;canApproveAwards?:boolean;canApprovePaymentEvidence?:boolean;canRequestRecovery?:boolean;canApproveRecovery?:boolean;canConfirmRecovery?:boolean;canJournalRecovery?:boolean};
type Register="program"|"award"|"payment";
type DatedOptions={date:string;options:PolicyOptions;ready:boolean;pending?:boolean};
const emptyDatedOptions:DatedOptions={date:"",options:{},ready:false};
type RegisterState=Record<Register,{page:number;query:string}>;
const initialRegisters: RegisterState={program:{page:1,query:""},award:{page:1,query:""},payment:{page:1,query:""}};
const intakeCopy={
 EN:{submit:"Submit award for review",external:"External approval reference",pending:"Awaiting independent review",rejected:"Rejected",review:"Review award",approve:"Approve",reject:"Reject",evidence:"Decision evidence reference",status:"Award status",all:"All statuses",search:"Search",studentSearch:"Search student name or number",programmeSearch:"Programme code, name or funder",awardSearch:"Approval or eligibility reference",paymentSearch:"Payment or evidence reference",decisionDenied:"A separate authorized reviewer must decide this award.",decisionBlocked:"The award could not be decided. Verify its current status, evidence and approved policy.",overlap:"This submission conflicts with an existing award or evidence reference for the same student and programme. Review that award first.",legacy:"Overlapping older awards require review before another payment.",funding:"Configure and approve a funding responsibility for this payer in Institutional Configuration.",recoveryHint:"To recover an older payment, search for it or navigate to its page, then select it in Grant payment recoveries."},
 KU:{submit:"ناردنی بەخشین بۆ پێداچوونەوە",external:"ژمارەی پەسەندکردنی دەرەکی",pending:"چاوەڕوانی پێداچوونەوەی سەربەخۆ",rejected:"ڕەتکراوە",review:"پێداچوونەوە بە بەخشین",approve:"پەسەندکردن",reject:"ڕەتکردنەوە",evidence:"ژمارەی بەڵگەی بڕیار",status:"دۆخی بەخشین",all:"هەموو دۆخەکان",search:"گەڕان",studentSearch:"گەڕان بە ناو یان ژمارەی خوێندکار",programmeSearch:"کۆد، ناو یان دابینکەری بەرنامە",awardSearch:"ژمارەی پەسەندکردن یان شایستەیی",paymentSearch:"ژمارەی پارەدان یان بەڵگە",decisionDenied:"پێداچوونەوە دەبێت لەلایەن کەسێکی دیکەی ڕێگەپێدراو بکرێت.",decisionBlocked:"بڕیار تۆمار نەکرا. دۆخ، بەڵگە و سیاسەتی پەسەندکراو بپشکنە.",overlap:"ئەم داواکارییە لەگەڵ بەخشین یان بەڵگەیەکی پێشوو بۆ هەمان خوێندکار و بەرنامە ناکۆکە. سەرەتا ئەو بەخشینە بپشکنە.",legacy:"پێش پارەدانێکی تر بەخشینە تێکەڵبووە کۆنەکان بپشکنە.",funding:"لە ڕێکخستنی دامەزراوەیی بەرپرسیارێتی دابینکردنی پارە بۆ ئەم پارەدەرە پەسەند بکە.",recoveryHint:"بۆ گەڕاندنەوەی پارەدانی کۆن، بیگەڕێ یان بچۆ لاپەڕەکەی و لە بەشی گەڕاندنەوە هەڵیبژێرە."},
 AR:{submit:"إرسال المنحة للمراجعة",external:"مرجع الموافقة الخارجية",pending:"بانتظار مراجعة مستقلة",rejected:"مرفوضة",review:"مراجعة المنحة",approve:"اعتماد",reject:"رفض",evidence:"مرجع دليل القرار",status:"حالة المنحة",all:"جميع الحالات",search:"بحث",studentSearch:"البحث باسم الطالب أو رقمه",programmeSearch:"رمز البرنامج أو اسمه أو مموله",awardSearch:"مرجع الموافقة أو الأهلية",paymentSearch:"مرجع الدفعة أو الدليل",decisionDenied:"يجب أن يتخذ القرار مراجع آخر مخوّل.",decisionBlocked:"تعذر اتخاذ القرار. راجع الحالة والدليل والسياسة المعتمدة.",overlap:"يتعارض الطلب مع منحة أو مرجع موجود للطالب والبرنامج نفسيهما. راجع المنحة الموجودة أولاً.",legacy:"تجب مراجعة المنح السابقة المتداخلة قبل تسجيل دفعة أخرى.",funding:"اعتمد مسؤولية التمويل لهذه الجهة الدافعة في الإعدادات المؤسسية.",recoveryHint:"لاسترداد دفعة قديمة، ابحث عنها أو انتقل إلى صفحتها ثم اخترها في سجل الاسترداد."},
} as const;
const paymentEvidenceCopy={
 EN:{future:"Actual payment evidence cannot use a future date (UTC).",held:"Historical evidence recorded before the payment date needs independent review before accounting or further payments for this award.",conflict:"This payment reference is already used for different evidence on this award. Review the existing record before retrying.",retry:"Another payment is being processed. Retry the same evidence and reference; an exact retry will not create another payment.",review:"Review payment evidence",verify:"Confirm actual payment evidence",verified:"Historical evidence verified",reference:"Independent verification reference",forbidden:"A separate authorized reviewer must verify this payment evidence.",unavailable:"This evidence cannot be verified yet or has already been reviewed. Check the recorded date and original evidence.",cancel:"Cancel"},
 KU:{future:"بەڵگەی پارەدانی ڕاستەقینە نابێت بەرواری داهاتوو بەکاربهێنێت (UTC).",held:"بەڵگەی پێشوو کە پێش بەرواری پارەدان تۆمارکراوە، پێویستی بە پێداچوونەوەی سەربەخۆ هەیە پێش ژمێریاری یان پارەدانی تر بۆ ئەم بەخشینە.",conflict:"ئەم ژمارەی پارەدانە بۆ بەڵگەیەکی جیاواز بەکار هاتووە. سەرەتا تۆمارەکە بپشکنە.",retry:"پارەدانێکی تر جێبەجێ دەکرێت. بە هەمان بەڵگە و ژمارە دووبارە هەوڵ بدە؛ پارەدان دووبارە تۆمار ناکرێت.",review:"پێداچوونەوە بە بەڵگەی پارەدان",verify:"پشتڕاستکردنەوەی بەڵگەی پارەدانی ڕاستەقینە",verified:"بەڵگەی پێشوو پشتڕاست کرایەوە",reference:"ژمارەی بەڵگەی پشتڕاستکردنەوەی سەربەخۆ",forbidden:"پێویستە کەسێکی دیکەی ڕێگەپێدراو بەڵگەکە پشتڕاست بکاتەوە.",unavailable:"ئێستا ناتوانرێت بەڵگەکە پشتڕاست بکرێتەوە یان پێشتر پێداچوونەوەی بۆ کراوە. بەروار و بەڵگە بپشکنە.",cancel:"هەڵوەشاندنەوە"},
 AR:{future:"لا يجوز أن يحمل دليل الدفع الفعلي تاريخاً مستقبلياً (UTC).",held:"دليل تاريخي سُجّل قبل تاريخ الدفع، ويلزم التحقق المستقل منه قبل المحاسبة أو دفع مبالغ أخرى لهذه المنحة.",conflict:"مرجع الدفع مستخدم بالفعل لدليل مختلف في هذه المنحة. راجع السجل الأصلي قبل إعادة المحاولة.",retry:"هناك دفعة أخرى قيد المعالجة. أعد المحاولة بنفس الدليل والمرجع؛ لن تُسجّل دفعة مكررة.",review:"مراجعة دليل الدفع",verify:"تأكيد دليل الدفع الفعلي",verified:"تم التحقق من الدليل التاريخي",reference:"مرجع التحقق المستقل",forbidden:"يجب أن يتحقق مراجع آخر مخوّل من دليل هذه الدفعة.",unavailable:"لا يمكن التحقق من هذا الدليل بعد أو سبق التحقق منه. راجع التاريخ المسجل والدليل الأصلي.",cancel:"إلغاء"},
} as const;
const today=utcCalendarDate;
const copy={
 EN:{title:"Student Grants & Financial Assistance",subtitle:"Manage approved public grants, university-administered assistance and recorded payment evidence. Programme rules and amounts must be supported by an official reference.",programs:"Grant programmes",awards:"Student awards",payments:"Payment records",newProgram:"Create programme",code:"Programme code",name:"Programme name",nameKu:"Kurdish programme name",nameAr:"Arabic programme name",type:"Assistance type",funding:"Funding source",funder:"Funding organisation",mode:"Who administers payment?",year:"Academic year (optional)",frequency:"Payment frequency",defaultAmount:"Default amount per payment period (one-time programmes: total amount, optional)",currency:"Currency",from:"Effective from",to:"Effective to",source:"Official policy / source reference",create:"Create programme",activate:"Activate",close:"Close programme",award:"Record approved award",student:"Student",enrollment:"Academic-year enrollment",program:"Programme",amount:"Award amount per payment period (one-time programmes: total amount)",start:"Award start date",end:"Award end date",eligibilityCategory:"Eligibility category / tier (optional)",eligibility:"Eligibility record reference",approval:"Approval reference",recordAward:"Record award",recordPayment:"Record payment evidence",payer:"Who paid?",channel:"Payment channel",paymentDate:"Payment date",periodStart:"Covered period from",periodEnd:"Covered period to",period:"Covered period",paymentRef:"Payment reference",evidence:"Payment evidence reference",savePayment:"Record payment",loading:"Loading grants register…",emptyPrograms:"No programmes recorded.",emptyAwards:"No student awards recorded.",emptyPayments:"No payment records recorded.",noStudents:"No active students available. Create student records first.",noPermission:"You do not have permission to view this module.",success:"Record saved successfully.",error:"Unable to complete the request.",all:"All records",governmentMonthly:"Government monthly grant",dormitory:"Dormitory support",emergency:"Emergency assistance",external:"External scholarship",other:"Other assistance",krg:"Kurdistan Regional Government",federal:"Federal Government of Iraq",university:"University funds",externalSource:"External funder",universityAdmin:"University-administered",funderDirect:"Paid directly by funder",recordOnly:"Record only",monthly:"Monthly",term:"Per term",once:"One-time",custom:"Custom",pending:"Draft",active:"Active",closed:"Closed",approved:"Approved",suspended:"Suspended",completed:"Completed",cancelled:"Cancelled",government:"Government",payerExternal:"External organisation",studentReported:"Student-reported confirmation",cash:"Cash",bank:"Bank transfer",pos:"POS",otherChannel:"Other",policyRequired:"Some Student Grants policy settings are not configured for this effective date. An authorized administrator can establish the required options and payer rules in Settings & Users → Institutional Configuration. Actions that depend on missing settings remain unavailable.",chooseOption:"Select an option",noAuto:"No payments are initiated and no accounting journals are posted. Programme options, currencies, payment frequencies and payer rules are established in Institutional Configuration."},
 KU:{title:"بەخشین و پشتگیری دارایی خوێندکاران",subtitle:"بەڕێوەبردنی بەخشینی حکومیی پەسەندکراو، یارمەتیی زانکۆ و بەڵگەی تۆمارکراوی پارەدان. یاسا و بڕی بەرنامەکان دەبێت پشت بە سەرچاوەی فەرمی ببەستن.",programs:"بەرنامەکانی بەخشین",awards:"بەخشینی خوێندکاران",payments:"تۆمارەکانی پارەدان",newProgram:"دروستکردنی بەرنامە",code:"کۆدی بەرنامە",name:"ناوی بەرنامە",nameKu:"ناوی کوردی بەرنامە",nameAr:"ناوی عەرەبی بەرنامە",type:"جۆری یارمەتی",funding:"سەرچاوەی دارایی",funder:"دامەزراوەی دابینکەر",mode:"کێ پارەکە بەڕێوە دەبات؟",year:"ساڵی خوێندن (ئارەزوومەندانە)",frequency:"دووبارەبوونەوەی پارەدان",defaultAmount:"بڕی بنەڕەتی بۆ هەر ماوەی پارەدان (بەرنامەی یەکجارە: کۆی گشتی، ئارەزوومەندانە)",currency:"دراو",from:"کاریگەرە لە",to:"کاریگەرە تا",source:"سەرچاوە یان ژمارەی ڕێنمایی فەرمی",create:"دروستکردنی بەرنامە",activate:"چالاککردن",close:"داخستنی بەرنامە",award:"تۆمارکردنی بەخشینی پەسەندکراو",student:"خوێندکار",enrollment:"تۆمارکردنی ساڵی خوێندن",program:"بەرنامە",amount:"بڕی بەخشین بۆ هەر ماوەی پارەدان (بەرنامەی یەکجارە: کۆی گشتی)",start:"بەرواری دەستپێک",end:"بەرواری کۆتایی",eligibilityCategory:"پۆل یان ئاستی شایستەیی (ئارەزوومەندانە)",eligibility:"ژمارەی بەڵگەی شایستەیی",approval:"ژمارەی پەسەندکردن",recordAward:"تۆمارکردنی بەخشین",recordPayment:"تۆمارکردنی بەڵگەی پارەدان",payer:"کێ پارەی داوە؟",channel:"ڕێگای پارەدان",paymentDate:"بەرواری پارەدان",periodStart:"دەستپێکی ماوە",periodEnd:"کۆتایی ماوە",period:"ماوەی پارەدان",paymentRef:"ژمارەی پارەدان",evidence:"سەرچاوەی بەڵگەی پارەدان",savePayment:"تۆمارکردنی پارەدان",loading:"تۆماری بەخشین بار دەکرێت…",emptyPrograms:"هیچ بەرنامەیەک تۆمار نەکراوە.",emptyAwards:"هیچ بەخشینێکی خوێندکار تۆمار نەکراوە.",emptyPayments:"هیچ پارەدانێک تۆمار نەکراوە.",noStudents:"هیچ خوێندکارێکی چالاک بەردەست نییە. سەرەتا خوێندکار تۆمار بکە.",noPermission:"مافی بینینی ئەم بەشەت نییە.",success:"تۆمارەکە بە سەرکەوتوویی پاشەکەوت کرا.",error:"نەتوانرا داواکارییەکە تەواو بکرێت.",all:"هەموو تۆمارەکان",governmentMonthly:"بەخشینی مانگانەی حکومی",dormitory:"پشتگیری بەشی ناوخۆ",emergency:"یارمەتیی فریاکەوتن",external:"بورسی دەرەکی",other:"یارمەتیی تر",krg:"حکومەتی هەرێمی کوردستان",federal:"حکومەتی فیدراڵی عێراق",university:"بودجەی زانکۆ",externalSource:"دابینکەری دەرەکی",universityAdmin:"لە لایەن زانکۆوە بەڕێوە دەبرێت",funderDirect:"ڕاستەوخۆ لەلایەن دابینکەرەوە دەدرێت",recordOnly:"تەنها تۆمارکردن",monthly:"مانگانە",term:"هەر وەرزێک",once:"یەکجار",custom:"تایبەت",pending:"ڕەشنووس",active:"چالاک",closed:"داخراو",approved:"پەسەندکراو",suspended:"ڕاگیراو",completed:"تەواوبوو",cancelled:"هەڵوەشێنراوەتەوە",government:"حکومەت",payerExternal:"دامەزراوەی دەرەکی",studentReported:"پشتڕاستکردنەوەی خوێندکار",cash:"نەختینە",bank:"گواستنەوەی بانکی",pos:"POS",otherChannel:"تر",policyRequired:"هەندێک ڕێکخستنی سیاسەتی بەخشین بۆ ئەم بەرواری کاریگەرییە دیاری نەکراوە. بەڕێوەبەرێکی ڕێگەپێدراو دەتوانێت هەڵبژاردە و یاساکانی پێویست لە ڕێکخستنی دامەزراوەیی دیاری بکات. ئەو کردارەی پێویستی بە ڕێکخستنی نەبوو هەیە بەردەست نابێت.",chooseOption:"هەڵبژاردەیەک دیاری بکە",noAuto:"ئەم تۆمارانە پارەدان جێبەجێ ناکەن و تۆماری ژمێریاری دروست ناکەن. هەڵبژاردەکانی بەرنامە، دراو، ماوەی پارەدان و یاساکانی پارەدەر لە ڕێکخستنی دامەزراوەیی دیاری دەکرێن."},
 AR:{title:"المنح والمساعدات المالية للطلبة",subtitle:"إدارة المنح الحكومية المعتمدة والمساعدات الجامعية وأدلة الدفع المسجلة. يجب أن تستند قواعد البرامج ومبالغها إلى مرجع رسمي.",programs:"برامج المنح",awards:"منح الطلبة",payments:"سجلات الدفع",newProgram:"إنشاء برنامج",code:"رمز البرنامج",name:"اسم البرنامج",nameKu:"اسم البرنامج بالكردية",nameAr:"اسم البرنامج بالعربية",type:"نوع المساعدة",funding:"مصدر التمويل",funder:"الجهة الممولة",mode:"من يدير الدفع؟",year:"السنة الدراسية (اختياري)",frequency:"دورية الدفع",defaultAmount:"المبلغ الافتراضي لكل فترة دفع (للبرامج لمرة واحدة: المبلغ الإجمالي، اختياري)",currency:"العملة",from:"ساري من",to:"ساري حتى",source:"مرجع السياسة أو المصدر الرسمي",create:"إنشاء البرنامج",activate:"تفعيل",close:"إغلاق البرنامج",award:"تسجيل منحة معتمدة",student:"الطالب",enrollment:"التسجيل للسنة الدراسية",program:"البرنامج",amount:"قيمة المنحة لكل فترة دفع (للبرامج لمرة واحدة: المبلغ الإجمالي)",start:"تاريخ بدء المنحة",end:"تاريخ انتهاء المنحة",eligibilityCategory:"فئة أو مستوى الأهلية (اختياري)",eligibility:"مرجع إثبات الأهلية",approval:"مرجع الموافقة",recordAward:"تسجيل المنحة",recordPayment:"تسجيل دليل الدفع",payer:"الجهة التي دفعت",channel:"قناة الدفع",paymentDate:"تاريخ الدفع",periodStart:"بداية الفترة",periodEnd:"نهاية الفترة",period:"فترة الدفع",paymentRef:"مرجع الدفع",evidence:"مرجع دليل الدفع",savePayment:"تسجيل الدفع",loading:"جارٍ تحميل سجل المنح…",emptyPrograms:"لا توجد برامج مسجلة.",emptyAwards:"لا توجد منح طلابية مسجلة.",emptyPayments:"لا توجد سجلات دفع.",noStudents:"لا يوجد طلبة نشطون. سجّل الطلبة أولاً.",noPermission:"ليس لديك إذن لعرض هذه الوحدة.",success:"تم حفظ السجل بنجاح.",error:"تعذر إكمال الطلب.",all:"جميع السجلات",governmentMonthly:"منحة حكومية شهرية",dormitory:"دعم السكن الداخلي",emergency:"مساعدة طارئة",external:"منحة خارجية",other:"مساعدة أخرى",krg:"حكومة إقليم كردستان",federal:"الحكومة الاتحادية العراقية",university:"تمويل الجامعة",externalSource:"جهة مانحة خارجية",universityAdmin:"تديرها الجامعة",funderDirect:"يدفعها الممول مباشرة",recordOnly:"للتسجيل فقط",monthly:"شهري",term:"لكل فصل",once:"مرة واحدة",custom:"مخصص",pending:"مسودة",active:"نشط",closed:"مغلق",approved:"معتمد",suspended:"معلق",completed:"مكتمل",cancelled:"ملغى",government:"حكومي",payerExternal:"جهة خارجية",studentReported:"تأكيد مقدم من الطالب",cash:"نقداً",bank:"تحويل مصرفي",pos:"نقاط البيع",otherChannel:"أخرى",policyRequired:"بعض إعدادات سياسات المنح غير محددة لهذا التاريخ الفعّال. يمكن لمسؤول مخول إعداد الخيارات وقواعد الجهات الدافعة المطلوبة من الإعدادات المؤسسية. تبقى العمليات التي تعتمد على إعدادات غير موجودة غير متاحة.",chooseOption:"اختر خياراً",noAuto:"هذه السجلات لا تنفذ المدفوعات ولا تنشئ قيوداً محاسبية. يتم تحديد خيارات البرامج والعملات ودوريات الدفع وقواعد الجهات الدافعة في الإعدادات المؤسسية."}
};
export default function StudentGrantsPanel(p:Props){
 const t=copy[p.language as keyof typeof copy]??copy.EN;
 const review=intakeCopy[p.language as keyof typeof intakeCopy]??intakeCopy.EN;
 const paymentEvidence=paymentEvidenceCopy[p.language as keyof typeof paymentEvidenceCopy]??paymentEvidenceCopy.EN;
 const errorByCode=useCallback((e:unknown)=>{
  const code=e instanceof Error?e.message:"";
  const messages:Record<string,string>={
   GRANT_AWARD_REFERENCE_CONFLICT:review.overlap,GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW:review.legacy,
   GRANT_PAYER_FUNDING_REQUIRED:review.funding,GRANT_AWARD_DECISION_FORBIDDEN:review.decisionDenied,
   GRANT_AWARD_DECISION_UNAVAILABLE:review.decisionBlocked,GRANT_AWARD_DECISION_INVALID:review.decisionBlocked,
   GRANT_PAYMENT_FUTURE_DATE:paymentEvidence.future, GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED:paymentEvidence.held,
   GRANT_PAYMENT_REFERENCE_CONFLICT:paymentEvidence.conflict, GRANT_PAYMENT_RETRY:paymentEvidence.retry,
   GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN:paymentEvidence.forbidden,
   GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE:paymentEvidence.unavailable,
   GRANT_PAYMENT_EVIDENCE_REVIEW_INVALID:paymentEvidence.unavailable,
  };
  return messages[code]??studentFinanceError(e,p.language,t.error);
 },[p.language,t.error,review,paymentEvidence]);
 const dir=studentFinanceDirection(p.language);
 const noEnrollmentLink=studentFinanceText(["No linked enrollment","هیچ ناونوسینێک بەستراو نییە","لا يوجد تسجيل مرتبط"],p.language);
 const [refreshVersion,refresh]=useState(0),[studentRevision,refreshStudents]=useState(0);
 const [loaded,setLoaded]=useState<{context:object;programs:Program[];awards:Award[];payments:Disbursement[];counts:Record<Register,number>;policyOptions:PolicyOptions;failed?:boolean}>();
 const [loadedStudents,setLoadedStudents]=useState<{context:object;students:Student[];count:number}>();
 const [programPolicy,setProgramPolicy]=useState<DatedOptions>(emptyDatedOptions),[awardPolicy,setAwardPolicy]=useState<DatedOptions>(emptyDatedOptions),[paymentPolicy,setPaymentPolicy]=useState<DatedOptions>(emptyDatedOptions);
 const policyRequests=useRef(createDatedOptionRequests<Register>());
 const [registers,setRegisters]=useState<RegisterState>(initialRegisters);

 const [searchInput,setSearchInput]=useState<Record<Register,string>>({program:"",award:"",payment:""});
 const [awardStatus,setAwardStatus]=useState("");
 const [decision,setDecision]=useState<{id:string;evidence:string}|null>(null);
 const [evidenceReview,setEvidenceReview]=useState<{id:string;evidence:string}|null>(null);
 const [studentQuery,setStudentQuery]=useState(""),[studentTerm,setStudentTerm]=useState("");
 const [studentPage,setStudentPage]=useState(1);
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [showProgram,setShowProgram]=useState(false),[showAward,setShowAward]=useState(false),[paymentAward,setPaymentAward]=useState("");
 const [programForm,setProgramForm]=useState({program_code:"",name:"",name_ku:"",name_ar:"",grant_type:"",funding_source:"",funding_organization:"",administration_mode:"",academic_year:"",payment_frequency:"",default_amount:"",currency:"",effective_from:localCalendarDate(),effective_to:"",source_reference:""});
 const [awardForm,setAwardForm]=useState({program_id:"",student_id:"",enrollment_id:"",award_amount:"",currency:"",start_date:localCalendarDate(),end_date:"",eligibility_category:"",eligibility_reference:"",approval_reference:""});
 const [paymentForm,setPaymentForm]=useState({period_start:"",period_end:"",amount:"",currency:"",payment_date:today(),payer_type:"",payment_channel:"",payment_reference:"",source_reference:""});
 const context=useMemo(()=>({registers,awardStatus,refreshVersion,language:p.language,canView:p.canView}),[registers,awardStatus,refreshVersion,p.language,p.canView]);
 const studentContext=useMemo(()=>({studentTerm,studentPage,studentRevision,showAward,language:p.language,canAward:p.canAward}),[studentTerm,studentPage,studentRevision,showAward,p.language,p.canAward]);
 const current=currentRegisterSnapshot(loaded,context,snapshot=>snapshot.context);
 const registerReady=!!current&&!current.failed;
 const {programs=[],awards=[],payments=[],counts={program:0,award:0,payment:0},policyOptions:registerPolicyOptions={}}=current??{};
 const studentData=currentRegisterSnapshot(loadedStudents,studentContext,snapshot=>snapshot.context);
 const students=studentData?.students??[],studentCount=studentData?.count??0;
 const loading=!current;
 useEffect(()=>{
  if(!p.canView)return;
  const ctrl=new AbortController();
  async function load(){
   try{
    const query=new URLSearchParams();
    for(const key of ["program","award","payment"] as const){query.set(key+"Page",String(context.registers[key].page));query.set(key+"Q",context.registers[key].query);}
    if(context.awardStatus)query.set("awardStatus",context.awardStatus);
    const r=await fetch("/api/student-grants?"+query,{cache:"no-store",signal:ctrl.signal}),d=await r.json();
    if(!r.ok)throw new Error(d.error||t.error);
    if(ctrl.signal.aborted)return;
    setLoaded({context,programs:d.programs??[],awards:d.awards??[],payments:d.disbursements??[],counts:d.counts??{program:0,award:0,payment:0},policyOptions:d.policyOptions??{}});
   }catch(e){if(!ctrl.signal.aborted){setLoaded({context,programs:[],awards:[],payments:[],counts:{program:0,award:0,payment:0},policyOptions:{},failed:true});setError(errorByCode(e));}}
  }
  void load();return()=>ctrl.abort();
 },[context,p.canView,errorByCode,t.error]);
 useEffect(()=>{
  if(!p.canAward||!showAward)return;
  const ctrl=new AbortController();
  async function loadStudents(){
   try{
    const sr=await fetch("/api/student-finance/students?"+new URLSearchParams({q:studentContext.studentTerm,page:String(studentContext.studentPage)}),{cache:"no-store",signal:ctrl.signal});
    const sd=await sr.json();if(!sr.ok)throw new Error(sd.error||t.error);if(ctrl.signal.aborted)return;
    setLoadedStudents({context:studentContext,students:sd.students??[],count:sd.count??0});
   }catch(e){if(!ctrl.signal.aborted){setLoadedStudents({context:studentContext,students:[],count:0});setError(errorByCode(e));}}
  }
  void loadStudents();return ()=>ctrl.abort();
 },[errorByCode,p.canAward,showAward,studentContext,t.error]);
 async function loadPolicyOptionsForDate(policyDate:string,target:Register):Promise<boolean>{
  const isCurrent=policyRequests.current.begin(target);
  const setPolicy=target==="program"?setProgramPolicy:target==="award"?setAwardPolicy:setPaymentPolicy;
  // Invalidate immediately, including for an empty date; old options must never be selectable.
  setPolicy({date:policyDate,options:{},ready:false,pending:!!policyDate});
  if(!policyDate)return false;
  try{
   const r=await fetch("/api/student-grants/policy-options?date="+encodeURIComponent(policyDate),{cache:"no-store"}),d=await r.json();
   if(!isCurrent())return false;
   if(!r.ok)throw new Error(d.error||t.error);
   setPolicy({date:policyDate,options:d.policyOptions??{},ready:true});return true;
  }catch(e){if(isCurrent()){setPolicy({date:policyDate,options:{},ready:false});setError(studentFinanceError(e,p.language,t.error));}return false;}
 }
 function openPayment(a:Award){
  if(paymentAward===a.id){setPaymentAward("");return;}
  setPaymentForm({...paymentForm,currency:a.currency,amount:"",payer_type:"",payment_channel:"",period_start:"",period_end:"",payment_reference:"",source_reference:""});
  setPaymentAward(a.id);
  void loadPolicyOptionsForDate(paymentForm.payment_date,"payment");
 }
 async function send(url:string,method:string,body:unknown){
  if(busy||!registerReady)return;
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch(url,{method,headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),d=await r.json();if(!r.ok)throw new Error(d.error||t.error);setNotice(t.success);setShowProgram(false);setShowAward(false);setPaymentAward("");setDecision(null);setEvidenceReview(null);refresh(version=>version+1);}
  catch(e){setError(errorByCode(e));}finally{setBusy(false);}
 }
 function createProgram(e:FormEvent){e.preventDefault();if(busy||!programFormPolicyReady)return;void send("/api/student-grants","POST",{...programForm,default_amount:programForm.default_amount||null,academic_year:programForm.academic_year||null,effective_to:programForm.effective_to||null});}
 function createAward(e:FormEvent){e.preventDefault();if(busy||!registerReady||!studentData||!students.some(x=>x.id===awardForm.student_id)||!awardPolicyReady||!programs.some(x=>x.id===awardForm.program_id&&x.status==="active"))return;void send("/api/student-grants/awards","POST",{...awardForm,award_amount:awardForm.award_amount,end_date:awardForm.end_date||null});}
 function recordPayment(e:FormEvent){e.preventDefault();if(busy||!paymentFormPolicyReady||!paymentAward||paymentForm.payment_date>today())return;void send("/api/student-grants/disbursements","POST",grantPaymentPayload(paymentAward,paymentForm));}
 function confirmPaymentEvidence(e:FormEvent){e.preventDefault();if(evidenceReview?.evidence.trim())void send("/api/student-grants/disbursements/"+evidenceReview.id+"/evidence-review","PATCH",{evidence:evidenceReview.evidence});}
 function decide(status:"approved"|"rejected"){
  if(decision?.evidence.trim())void send("/api/student-grants/awards/"+decision.id,"PATCH",{decision:status,evidence:decision.evidence});
 }
 function moveRegister(key:Register,page:number){if(busy)return;setError("");setPaymentAward("");setDecision(null);setEvidenceReview(null);setRegisters(current=>({...current,[key]:{...current[key],page}}));}
 function filterRegister(key:Register){if(busy)return;setError("");setPaymentAward("");setDecision(null);setEvidenceReview(null);setRegisters(current=>({...current,[key]:{query:searchInput[key],page:1}}));}
 const registerSearch=(key:Register,label:string)=><form role="search" className="flex flex-wrap gap-2 border-b p-3" onSubmit={event=>{event.preventDefault();filterRegister(key);}}>
  <input type="search" aria-label={label} placeholder={label} className="min-w-[13rem] flex-1 rounded border px-2 py-1 text-sm" value={searchInput[key]} onChange={event=>setSearchInput({...searchInput,[key]:event.target.value})}/>
  {key==="award"&&<select aria-label={review.status} className="rounded border px-2 py-1 text-sm" value={awardStatus} onChange={event=>{setAwardStatus(event.target.value);moveRegister("award",1);}}>
   <option value="">{review.all}</option><option value="pending">{review.pending}</option><option value="approved">{t.approved}</option><option value="rejected">{review.rejected}</option>
  </select>}
  <button className="rounded border px-3 py-1 text-sm" type="submit">{review.search}</button>
 </form>;
 const pager=(key:Register)=><StudentRegisterPager page={registers[key].page} count={counts[key]} language={p.language} onPage={page=>moveRegister(key,page)} busy={busy||loading}/>;
 // Date/source identity is checked at render and submission independently of request order.
 const programPolicyOptions=programPolicy.ready&&programPolicy.date===programForm.effective_from?programPolicy.options:{};
 const awardPolicyOptions=awardPolicy.ready&&awardPolicy.date===awardForm.start_date?awardPolicy.options:{};
 const paymentPolicyOptions=paymentPolicy.ready&&paymentPolicy.date===paymentForm.payment_date?paymentPolicy.options:{};
 const optionList=(key:Exclude<keyof PolicyOptions,"allow_third_party_record_void">,target:"program"|"award"|"payment"="program"):[string,string][]=>{const source=target==="program"?programPolicyOptions:target==="award"?awardPolicyOptions:paymentPolicyOptions;return ((source[key] as PolicyOption[]|undefined)??[]).map(option=>[option.value,(p.language==="KU"?option.label_ku:p.language==="AR"?option.label_ar:option.label_en)||option.value]);};
 const policyDisplay=(key:Exclude<keyof PolicyOptions,"allow_third_party_record_void">,value:string)=>{
  // Policy-supplied labels take precedence; historical or custom codes remain intact.
  const options=((registerPolicyOptions[key] as PolicyOption[]|undefined)??[]).map(option=>[option.value,(p.language==="KU"?option.label_ku:p.language==="AR"?option.label_ar:option.label_en)||option.value]);
  return options.find(([code,label])=>code===value&&label!==code)?.[1]??value;
 };
 const programPolicyReady=["grant_types","funding_sources","administration_modes","payment_frequencies","currencies"].every(key=>(programPolicyOptions[key as keyof PolicyOptions] as PolicyOption[]|undefined)?.length)&&!!programPolicyOptions.payment_frequencies?.every(x=>typeof x.requires_period==="boolean");
 const programFormPolicyReady=programPolicyReady&&optionList("grant_types").some(([v])=>v===programForm.grant_type)&&optionList("funding_sources").some(([v])=>v===programForm.funding_source)&&optionList("administration_modes").some(([v])=>v===programForm.administration_mode)&&optionList("payment_frequencies").some(([v])=>v===programForm.payment_frequency)&&optionList("currencies").some(([v])=>v===programForm.currency);
 const awardPolicyReady=!!awardForm.program_id&&!!awardPolicyOptions.currencies?.some(x=>x.value===awardForm.currency);
 const paymentPolicyReady=!!paymentPolicyOptions.currencies?.length&&!!paymentPolicyOptions.payer_types?.some(x=>x.funding_responsibility==="university_funds"||x.funding_responsibility==="third_party_funds")&&!!paymentPolicyOptions.payment_channels?.length&&!!paymentPolicyOptions.payer_compatibility&&Object.keys(paymentPolicyOptions.payer_compatibility).length>0;
 const selectedPaymentAward=awards.find(x=>x.id===paymentAward);
 const selectedFrequency=paymentPolicyOptions.payment_frequencies?.find(x=>x.value===selectedPaymentAward?.student_grant_programs?.payment_frequency);
 const paymentNeedsPeriod=selectedFrequency?.requires_period===true;
 const approvedPeriods=(Array.isArray(selectedFrequency?.entitlement_periods)?selectedFrequency.entitlement_periods:[])
   .filter(x=>x && typeof x.start_date==="string" && typeof x.end_date==="string" && selectedPaymentAward && x.start_date>=selectedPaymentAward.start_date && x.end_date<=paymentForm.payment_date && (!selectedPaymentAward.end_date || x.end_date<=selectedPaymentAward.end_date))
   .map((x):[string,string]=>[x.start_date+"|"+x.end_date,x.start_date+" – "+x.end_date]);
 const allowedPayersForSelectedAward=selectedPaymentAward?.student_grant_programs
  ? paymentPolicyOptions.payer_compatibility?.[(selectedPaymentAward.student_grant_programs.administration_mode+"|"+selectedPaymentAward.student_grant_programs.funding_source)]??[]
  : [];
 const configuredPayers=optionList("payer_types","payment").filter(([value])=>allowedPayersForSelectedAward.includes(value)&&paymentPolicyOptions.payer_types?.some(x=>x.value===value&&(x.funding_responsibility==="university_funds"||x.funding_responsibility==="third_party_funds")));
 const paymentFormPolicyReady=paymentPolicyReady&&!!paymentAward&&!!paymentForm.payment_date&&paymentForm.payment_date<=today()&&!!paymentPolicyOptions.currencies?.some(x=>x.value===paymentForm.currency)&&configuredPayers.some(([value])=>value===paymentForm.payer_type)&&!!paymentPolicyOptions.payment_channels?.some(x=>x.value===paymentForm.payment_channel)&&typeof selectedFrequency?.requires_period==="boolean"&&(!paymentNeedsPeriod||approvedPeriods.some(([value])=>value===paymentForm.period_start+"|"+paymentForm.period_end));
 const field=(label:string,value:string,onChange:(v:string)=>void,type="text",required=true,max?:string)=><label className="block text-xs font-medium text-slate-600">{label}<input required={required} type={type} max={max} step={type==="number"?"0.01":undefined} value={value} onChange={e=>onChange(e.target.value)} className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900"/></label>;
 const select=(label:string,value:string,onChange:(v:string)=>void,options:[string,string][],required=true) => <label className="block text-xs font-medium text-slate-600">{label}<select required={required} value={value} onChange={e=>onChange(e.target.value)} className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900">{required&&<option value="">{options.length?t.chooseOption:t.policyRequired}</option>}{options.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>;
 if(!p.canView)return <div dir={dir} className="rounded-xl border border-amber-200 bg-amber-50 p-5 text-sm text-amber-900">{t.noPermission}</div>;
 if(loading&&!loaded)return <div dir={dir} className="rounded-xl border border-slate-200 bg-white p-8 text-center text-sm text-slate-500">{t.loading}</div>;
 return <div dir={dir} className="space-y-5">
  <div className="rounded-xl border border-slate-200 bg-white p-5"><h3 className="font-bold text-[#10294b]">{t.title}</h3><p className="mt-2 text-sm text-slate-500">{t.subtitle}</p><p className="mt-3 rounded-lg bg-amber-50 p-3 text-xs text-amber-900">{t.noAuto}</p></div>
  {error&&<div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</div>}
  {loading&&<p role="status">{t.loading}</p>}
  {current?.failed&&<button type="button" onClick={()=>{setError("");refresh(version=>version+1);}}>{studentFinanceText(["Retry register","هەوڵدانەوە بۆ تۆمار","إعادة محاولة تحميل السجل"],p.language)}</button>}
  {notice&&<div role="status" className="rounded-lg border border-green-200 bg-green-50 p-3 text-sm text-green-800">{notice}</div>}
  {((showProgram&&programPolicy.pending)||(showAward&&awardPolicy.pending)||(paymentAward&&paymentPolicy.pending))&&<p role="status">{t.loading}</p>}
  {((showProgram&&programPolicy.ready&&!programPolicyReady)||(showAward&&awardForm.program_id&&awardPolicy.ready&&!awardPolicyReady)||(paymentAward&&paymentPolicy.ready&&!paymentPolicyReady))&&<div role="status" className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-900">{t.policyRequired}</div>}
  <div className="grid gap-3 sm:grid-cols-3">
   {[[t.programs,counts.program],[t.awards,counts.award],[t.payments,counts.payment]].map(([label,value])=><div key={String(label)} className="rounded-xl border border-slate-200 bg-white p-4"><p className="text-xs text-slate-500">{label}</p><p className="mt-2 text-2xl font-bold text-[#10294b]">{registerReady?value:"—"}</p></div>)}
  </div>
  <section className="rounded-xl border border-slate-200 bg-white">
   <div className="flex flex-wrap items-center justify-between gap-3 border-b p-4"><h4 className="font-bold text-[#10294b]">{t.programs}</h4>{p.canManagePrograms&&<button onClick={()=>{if(!showProgram)void loadPolicyOptionsForDate(programForm.effective_from,"program");setShowProgram(!showProgram);}} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white">{t.newProgram}</button>}</div>
   {registerSearch("program",review.programmeSearch)}
   {showProgram&&<form onSubmit={createProgram} className="grid gap-3 border-b bg-slate-50 p-4 sm:grid-cols-2 lg:grid-cols-3">
    {field(t.code,programForm.program_code,v=>setProgramForm({...programForm,program_code:v}))}
    {field(t.name,programForm.name,v=>setProgramForm({...programForm,name:v}))}
    {field(t.nameKu,programForm.name_ku,v=>setProgramForm({...programForm,name_ku:v}),"text",false)}
    {field(t.nameAr,programForm.name_ar,v=>setProgramForm({...programForm,name_ar:v}),"text",false)}
    {select(t.type,programForm.grant_type,v=>setProgramForm({...programForm,grant_type:v}),optionList("grant_types"))}
    {select(t.funding,programForm.funding_source,v=>setProgramForm({...programForm,funding_source:v}),optionList("funding_sources"))}
    {field(t.funder,programForm.funding_organization,v=>setProgramForm({...programForm,funding_organization:v}))}
    {select(t.mode,programForm.administration_mode,v=>setProgramForm({...programForm,administration_mode:v}),optionList("administration_modes"))}
    {field(t.year,programForm.academic_year,v=>setProgramForm({...programForm,academic_year:v}),"text",false)}
    {select(t.frequency,programForm.payment_frequency,v=>setProgramForm({...programForm,payment_frequency:v}),optionList("payment_frequencies"))}
    {field(t.defaultAmount,programForm.default_amount,v=>setProgramForm({...programForm,default_amount:v}),"number",false)}
    {select(t.currency,programForm.currency,v=>setProgramForm({...programForm,currency:v}),optionList("currencies"))}
    {field(t.from,programForm.effective_from,v=>{setProgramForm({...programForm,effective_from:v,grant_type:"",funding_source:"",administration_mode:"",payment_frequency:"",currency:""});void loadPolicyOptionsForDate(v,"program");},"date")}
    {field(t.to,programForm.effective_to,v=>setProgramForm({...programForm,effective_to:v}),"date",false)}
    <div className="sm:col-span-2 lg:col-span-3">{field(t.source,programForm.source_reference,v=>setProgramForm({...programForm,source_reference:v}))}</div>
    <div className="sm:col-span-2 lg:col-span-3"><button disabled={busy||!registerReady||!programFormPolicyReady} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.create}</button></div>
   </form>}
   {!registerReady?null:programs.length===0?<p className="p-5 text-sm text-slate-500">{t.emptyPrograms}</p>:<div className="divide-y">{programs.map(x=><div key={x.id} className="flex flex-wrap items-center justify-between gap-3 p-4"><div><p className="font-semibold text-[#10294b]">{studentFinanceName(x.name,x.name_ku,x.name_ar,p.language)} <span className="text-xs text-slate-400">({x.program_code})</span></p><p className="mt-1 text-xs text-slate-500">{x.funding_organization} · {policyDisplay("funding_sources",x.funding_source)} · {policyDisplay("payment_frequencies",x.payment_frequency)} · {x.default_amount??"—"} {x.currency}</p><p className="mt-1 text-xs text-slate-500">{x.source_reference}</p></div><div className="flex items-center gap-2"><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{studentFinanceWorkflowLabel(x.status,p.language)}</span>{p.canManagePrograms&&x.status!=="closed"&&<button disabled={busy} onClick={()=>void send("/api/student-grants/programs/"+x.id,"PATCH",{status:x.status==="draft"?"active":"closed"})} className="rounded-lg border px-3 py-1.5 text-xs">{x.status==="draft"?t.activate:t.close}</button>}</div></div>)}</div>}
   {pager("program")}
  </section>
  <section className="rounded-xl border border-slate-200 bg-white">
   <div className="flex flex-wrap items-center justify-between gap-3 border-b p-4"><h4 className="font-bold text-[#10294b]">{t.awards}</h4>{p.canAward&&<button onClick={()=>{if(!showAward&&awardForm.program_id)void loadPolicyOptionsForDate(awardForm.start_date,"award");setShowAward(!showAward);}} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{review.submit}</button>}</div>
   {registerSearch("award",review.awardSearch)}
   {showAward&&<div className="border-b p-3">
    <form role="search" className="flex gap-2" onSubmit={event=>{event.preventDefault();setError("");refreshStudents(version=>version+1);setStudentTerm(studentQuery);setStudentPage(1);setAwardForm({...awardForm,student_id:"",enrollment_id:""});}}>
     <input aria-label={review.studentSearch} placeholder={review.studentSearch} type="search" className="flex-1 self-start rounded border px-2 py-1 text-sm" value={studentQuery} onChange={event=>setStudentQuery(event.target.value)}/>
     <button className="rounded border px-3 py-1 text-sm">{review.search}</button>
    </form>
    <StudentRegisterPager page={studentPage} count={studentCount} language={p.language} onPage={page=>{setError("");refreshStudents(version=>version+1);setStudentPage(page);setAwardForm({...awardForm,student_id:"",enrollment_id:""});}} busy={busy}/>
   </div>}
   {showAward&&<form onSubmit={createAward} className="grid gap-3 border-b bg-slate-50 p-4 sm:grid-cols-2 lg:grid-cols-3">
    {select(t.program,awardForm.program_id,v=>{const x=programs.find(a=>a.id===v);const student=students.find(a=>a.id===awardForm.student_id);const match=student?.student_enrollments.find(e=>x?.academic_year?e.academic_year===x.academic_year:e.is_current);setAwardForm({...awardForm,program_id:v,currency:x?.currency??"",start_date:x?.effective_from??today(),end_date:x?.effective_to??"",enrollment_id:match?.id??""});void loadPolicyOptionsForDate(x?.effective_from??today(),"award");},programs.filter(x=>x.status==="active").map(x=>[x.id,studentFinanceName(x.name,x.name_ku,x.name_ar,p.language)] as [string,string]))}
    {select(t.student,awardForm.student_id,v=>{const student=students.find(x=>x.id===v);const program=programs.find(x=>x.id===awardForm.program_id);const match=student?.student_enrollments.find(e=>program?.academic_year?e.academic_year===program.academic_year:e.is_current);setAwardForm({...awardForm,student_id:v,enrollment_id:match?.id??""});},students.map(x=>[x.id,x.student_number+" — "+studentFinanceName(x.full_name,x.full_name_ku,x.full_name_ar,p.language)] as [string,string]))}
    {field(t.amount,awardForm.award_amount,v=>setAwardForm({...awardForm,award_amount:v}),"number")}
    {select(t.enrollment,awardForm.enrollment_id,v=>setAwardForm({...awardForm,enrollment_id:v}),[["",noEnrollmentLink],...(students.find(x=>x.id===awardForm.student_id)?.student_enrollments??[]).filter(e=>!programs.find(x=>x.id===awardForm.program_id)?.academic_year||e.academic_year===programs.find(x=>x.id===awardForm.program_id)?.academic_year).map(e=>[e.id,e.academic_year+" · "+e.faculty_name+" · "+e.department_name] as [string,string])],Boolean(programs.find(x=>x.id===awardForm.program_id)?.academic_year))}
    <p className="self-center text-sm text-slate-600">{t.currency}: <strong>{awardForm.currency||"—"}</strong></p>
    {field(t.start,awardForm.start_date,v=>{setAwardForm({...awardForm,start_date:v});void loadPolicyOptionsForDate(v,"award");},"date")}
    {field(t.end,awardForm.end_date,v=>setAwardForm({...awardForm,end_date:v}),"date",false)}
    {field(t.eligibilityCategory,awardForm.eligibility_category,v=>setAwardForm({...awardForm,eligibility_category:v}),"text",false)}
    {field(t.eligibility,awardForm.eligibility_reference,v=>setAwardForm({...awardForm,eligibility_reference:v}))}
    {field(review.external,awardForm.approval_reference,v=>setAwardForm({...awardForm,approval_reference:v}))}
    <div className="sm:col-span-2 lg:col-span-3 flex flex-wrap gap-2"><button disabled={busy||!registerReady||!studentData||!students.some(x=>x.id===awardForm.student_id)||!awardPolicyReady||!programs.some(x=>x.id===awardForm.program_id&&x.status==="active")||!!programs.find(x=>x.id===awardForm.program_id)?.academic_year&&!awardForm.enrollment_id} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{review.submit}</button>{students.length===0&&<p className="text-xs text-amber-700">{t.noStudents}</p>}</div>
   </form>}
   {!registerReady?null:awards.length===0?<p className="p-5 text-sm text-slate-500">{t.emptyAwards}</p>:<div className="overflow-x-auto"><table className="w-full min-w-[700px] text-sm"><thead className="bg-slate-50 text-xs text-slate-500"><tr><th className="p-3 text-start">{t.student}</th><th className="p-3 text-start">{t.program}</th><th className="p-3 text-end">{t.amount}</th><th className="p-3 text-start">{t.start}</th><th className="p-3 text-start">{t.eligibilityCategory}</th><th className="p-3 text-start">{review.external}</th><th className="p-3 text-start">{review.status}</th><th className="p-3 text-start">{t.recordPayment}</th></tr></thead><tbody className="divide-y">{awards.map(a=><tr key={a.id}><td className="p-3">{(p.language==="KU"?a.students?.full_name_ku:p.language==="AR"?a.students?.full_name_ar:a.students?.full_name)||a.students?.full_name||a.student_id}<p className="text-xs text-slate-400">{a.students?.student_number}</p></td><td className="p-3">{(p.language==="KU"?a.student_grant_programs?.name_ku:p.language==="AR"?a.student_grant_programs?.name_ar:a.student_grant_programs?.name)||a.student_grant_programs?.name||"—"}</td><td className="p-3 text-end tabular-nums"><bdi>{a.award_amount} {a.currency}</bdi></td><td className="p-3">{a.start_date} – {a.end_date??"—"}</td><td className="p-3">{a.eligibility_category??"—"}</td><td className="p-3">{a.approval_reference}</td><td className="p-3">{a.status==="pending"?review.pending:a.status==="rejected"?review.rejected:studentFinanceWorkflowLabel(a.status,p.language)}{a.decision_reference&&<p className="text-xs break-words">{a.decision_reference}</p>}</td><td className="p-3">{p.canApproveAwards&&a.status==="pending"&&<button type="button" disabled={busy} onClick={()=>setDecision({id:a.id,evidence:""})} className="rounded border px-2 py-1 text-xs">{review.review}</button>}{p.canRecordDisbursements&&a.status==="approved"&&<button disabled={busy} onClick={()=>openPayment(a)} className="rounded border px-2 py-1 text-xs disabled:opacity-50">{t.recordPayment}</button>}</td></tr>)}</tbody></table></div>}
   {pager("award")}
   {decision&&<form onSubmit={event=>{event.preventDefault();decide("approved");}} className="flex flex-wrap items-end gap-2 border-t bg-slate-50 p-4">
    {field(review.evidence,decision.evidence,value=>setDecision({...decision,evidence:value}))}
    <button disabled={busy||!decision.evidence.trim()} type="submit" className="rounded border px-2 py-2 text-sm">{review.approve}</button>
    <button disabled={busy||!decision.evidence.trim()} type="button" onClick={()=>decide("rejected")} className="rounded border px-2 py-2 text-sm">{review.reject}</button>
   </form>}
   {paymentAward&&<form onSubmit={recordPayment} className="grid gap-3 border-t bg-slate-50 p-4 sm:grid-cols-2 lg:grid-cols-3">
    {field(t.amount,paymentForm.amount,v=>setPaymentForm({...paymentForm,amount:v}),"number")}
    <p className="self-center text-sm text-slate-600">{t.currency}: <strong>{paymentForm.currency||"—"}</strong></p>
    <p className="text-xs text-slate-600 sm:col-span-2 lg:col-span-3">{p.language==="KU"?"ڕێکەوتی بنەڕەتی و سنووری پارەدانی ڕاستەقینە بە کاتی UTC ـە؛ پێش تۆمارکردن بەڵگەی پارەدان بپشکنە.":p.language==="AR"?"يستند التاريخ الافتراضي وحدّ الدفع الفعلي إلى UTC؛ تحقّق من مستند الدفع قبل التسجيل.":"The default and actual-payment date limit use UTC. Verify the payment evidence before recording."}</p>
    {field(t.paymentDate,paymentForm.payment_date,v=>{setPaymentForm({...paymentForm,payment_date:v,period_start:"",period_end:"",payer_type:"",payment_channel:""});void loadPolicyOptionsForDate(v,"payment");},"date",true,today())}
    {paymentNeedsPeriod&&select(t.period,paymentForm.period_start?paymentForm.period_start+"|"+paymentForm.period_end:"",v=>{const [period_start="",period_end=""]=v.split("|");setPaymentForm({...paymentForm,period_start,period_end});},approvedPeriods)}
    {select(t.payer,paymentForm.payer_type,v=>setPaymentForm({...paymentForm,payer_type:v}),configuredPayers)}
    {select(t.channel,paymentForm.payment_channel,v=>setPaymentForm({...paymentForm,payment_channel:v}),optionList("payment_channels","payment"))}
    {field(t.paymentRef,paymentForm.payment_reference,v=>setPaymentForm({...paymentForm,payment_reference:v}))}
    {field(t.evidence,paymentForm.source_reference,v=>setPaymentForm({...paymentForm,source_reference:v}))}
    <div className="sm:col-span-2 lg:col-span-3"><button disabled={busy||!paymentFormPolicyReady} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.savePayment}</button></div>
   </form>}
  </section>
  <section className="rounded-xl border border-slate-200 bg-white"><h4 className="border-b p-4 font-bold text-[#10294b]">{t.payments}</h4>{registerSearch("payment",review.paymentSearch)}{!registerReady?null:payments.length===0?<p className="p-5 text-sm text-slate-500">{t.emptyPayments}</p>:<div className="overflow-x-auto"><table className="w-full min-w-[650px] text-sm"><thead className="bg-slate-50 text-xs text-slate-500"><tr><th className="p-3 text-start">{t.paymentDate}</th><th className="p-3 text-start">{t.paymentRef}</th><th className="p-3 text-start">{t.period}</th><th className="p-3 text-end">{t.amount}</th><th className="p-3 text-start">{t.payer}</th><th className="p-3 text-start">{t.evidence}</th></tr></thead><tbody className="divide-y">{payments.map(x=><tr key={x.id}><td className="p-3">{x.payment_date}</td><td className="p-3">{x.payment_reference}</td><td className="p-3">{x.period_start?x.period_start+" – "+x.period_end:"—"}</td><td className="p-3 text-end tabular-nums"><bdi>{x.amount} {x.currency}</bdi></td><td className="p-3">{policyDisplay("payer_types",x.payer_type)}</td><td className="p-3">{x.source_reference}{x.recorded_before_payment_date&&<div className={x.evidence_reviewed_at?"mt-1 text-xs text-green-700":"mt-1 text-xs text-amber-800"}>{x.evidence_reviewed_at?<>{paymentEvidence.verified}<div>{x.evidence_review_reference}</div></>:<>{paymentEvidence.held}{p.canApprovePaymentEvidence&&x.payment_date<=today()&&<button disabled={busy} onClick={()=>setEvidenceReview({id:x.id,evidence:""})} className="mt-1 block rounded border px-2 py-1">{paymentEvidence.review}</button>}</>}</div>}</td></tr>)}</tbody></table></div>}{pager("payment")}
  {evidenceReview&&<form onSubmit={confirmPaymentEvidence} className="flex flex-wrap items-end gap-2 border-t bg-slate-50 p-4">
   {field(paymentEvidence.reference,evidenceReview.evidence,value=>setEvidenceReview({...evidenceReview,evidence:value}))}
   <button disabled={busy||!evidenceReview.evidence.trim()} className="rounded border px-2 py-2 text-sm">{paymentEvidence.verify}</button>
   <button type="button" onClick={()=>setEvidenceReview(null)} className="rounded border px-2 py-2 text-sm">{paymentEvidence.cancel}</button>
  </form>}</section>
  <p className="text-sm text-slate-600">{review.recoveryHint}</p>
  <StudentGrantRecoveriesPanel allowRecordVoid={registerPolicyOptions.allow_third_party_record_void===true} language={p.language} payments={payments} access={{request:p.canRequestRecovery,approve:p.canApproveRecovery,reject:p.canApproveRecovery,confirm:p.canConfirmRecovery,journal:p.canJournalRecovery}} />
 </div>;
}
