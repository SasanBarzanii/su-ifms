import { studentFinanceText, studentFinanceWorkflowLabel } from "@/src/lib/student-finance-ui";

export const tuitionReportNames=[
 ["15","Monthly tuition assessed","رسوم دراسية مستحقة شهرياً","ڕێژەی کرێی دیاریکراوی مانگانە"],
 ["16","Annual tuition assessed","الرسوم الدراسية السنوية المستحقة","ڕێژەی کرێی دیاریکراوی ساڵانە"],
 ["17","Monthly tuition collections","التحصيلات الشهرية للرسوم","کۆکردنەوەی کرێی مانگانە"],
 ["18","Annual tuition collections","التحصيلات السنوية للرسوم","کۆکردنەوەی کرێی ساڵانە"],
 ["19","Monthly outstanding balances","الأرصدة المستحقة شهرياً","باڵانسی ماوەی مانگانە"],
 ["20","Annual outstanding balances","الأرصدة المستحقة سنوياً","باڵانسی ماوەی ساڵانە"],
 ["21","Discounts and waivers","الخصومات والإعفاءات","داشکاندن و بەخشینەکان"],
 ["22","Tuition increases","زيادات الرسوم الدراسية","زیادکردنی کرێی خوێندن"],
 ["23","Payment receipt register","سجل إيصالات الدفع","تۆماری پسووڵەی پارەدان"]
] as const;
export const tuitionReportLabels=(language:string)=>language==="KU"?{title:"ڕاپۆرتەکانی کرێی خوێندن",description:"ڕاپۆرتی مانگانە و ساڵانەی کرێی دیاریکراو، کۆکردنەوەی پارە، باڵانسی ماوە، داشکاندن، زیادکردن و تۆماری قست.",permission:"پێویستە مافی بینینی ڕاپۆرتی کرێی خوێندنت هەبێت.",report:"ڕاپۆرت",year:"ساڵی خوێندن",from:"لە بەرواری",to:"تا بەرواری",generate:"دروستکردنی ڕاپۆرت",generating:"ڕاپۆرت دروست دەکرێت…",assessed:"کرێی دیاریکراو",collected:"پارەی کۆکراوە",outstanding:"باڵانسی ماوە",period:"ماوە",studentNumber:"ژمارەی خوێندکار",student:"خوێندکار",department:"بەش",mode:"جۆری خوێندن",installment:"قسط",amount:"بڕ",paid:"دراو",currency:"دراو",due:"بەرواری داواکراو",rows:"داتاکان",receiptNumber:"ژمارەی پسووڵە",currencies:"جیاوازی دراوەکان پارێزراوە."}:language==="AR"?{title:"تقارير الرسوم الدراسية",description:"تقارير شهرية وسنوية للرسوم المستحقة والتحصيلات والأرصدة والخصومات والزيادات وسجل الأقساط.",permission:"يلزم توفر صلاحية عرض تقارير الرسوم الدراسية.",report:"التقرير",year:"السنة الدراسية",from:"من تاريخ",to:"إلى تاريخ",generate:"إنشاء التقرير",generating:"جارٍ إنشاء التقرير…",assessed:"الرسوم المستحقة",collected:"المبالغ المحصلة",outstanding:"الرصيد المتبقي",period:"الفترة",studentNumber:"رقم الطالب",student:"الطالب",department:"القسم",mode:"نوع الدراسة",installment:"القسط",amount:"المبلغ",paid:"المدفوع",currency:"العملة",due:"تاريخ الاستحقاق",rows:"سجلات",receiptNumber:"رقم الإيصال",currencies:"تُعرض العملات كلٌّ على حدة."}:{title:"Tuition Reports",description:"Monthly and annual tuition assessments, collections, outstanding balances, discounts, increases and installment register.",permission:"Tuition report permissions are required.",report:"Report",year:"Academic year",from:"From",to:"To",generate:"Generate report",generating:"Generating…",assessed:"Assessed",collected:"Collected",outstanding:"Outstanding",period:"Period",studentNumber:"Student number",student:"Student",department:"Department",mode:"Study mode",installment:"Installment",amount:"Amount",paid:"Paid",currency:"Currency",due:"Due date",rows:"rows",receiptNumber:"Receipt number",currencies:"Currencies are reported separately."};

export const tuitionReportColumns=[
 ["period","period"],["studentNumber","student_number"],["student","full_name"],["department","department_name"],
 ["mode","study_mode"],["installment","label"],["receiptNumber","receipt_number"],["amount","installment_amount"],
 ["currency","currency"],["paid","paid_amount"],["outstanding","outstanding_amount"],["due","due_date"]
] as const;

export function tuitionReportTerm(value:unknown,language:string){
 if(typeof value!=="string")return "—";
 const terms:Record<string,[string,string,string]>={
  tuition_receipt:["Receipt","پسووڵە","إيصال"],
  tuition_refund:["Refund","گەڕاندنەوەی پارە","استرداد"],
  tuition_reversal:["Reversal","پێچەوانەکردنەوە","عكس"],
  future_dated:["Future-dated: review","بەرواری داهاتوو: پێداچوونەوە","تاريخ مستقبلي: يلزم المراجعة"],
  valid:["Valid","دروست","ساري"],
  voided:["Voided","هەڵوەشێنراوە","ملغى"],
  reversed:["Reversed","پێچەوانەکراوە","معكوس"],
  refunded:["Refunded","گەڕێنراوەتەوە","مسترد"],
  partially_refunded:["Partially refunded","بەشێکی گەڕێنراوەتەوە","مسترد جزئياً"],
  refund_pending_settlement:["Refund awaiting settlement","گەڕاندنەوە چاوەڕێی یەکلاکردنەوەیە","استرداد بانتظار التسوية"],
  reversal_pending_settlement:["Reversal awaiting settlement","پێچەوانەکردنەوە چاوەڕێی یەکلاکردنەوەیە","عكس بانتظار التسوية"],
  partially_refunded_pending_settlement:["Partially refunded; further refund awaiting settlement","بەشێکی گەڕێنراوەتەوە؛ گەڕاندنەوەی زیاتر چاوەڕێی یەکلاکردنەوەیە","مسترد جزئياً؛ استرداد إضافي بانتظار التسوية"],
 };
 return terms[value]?studentFinanceText(terms[value],language):studentFinanceWorkflowLabel(value,language);
}


export function tuitionReportScope(report:number,language:string){
 if(report===19||report===20)return studentFinanceText(
  ["Balances are current and grouped by installment due date.","باڵانسەکان ئێستایین و بە پێی بەرواری قسطەکان گرووپ کراون.","الأرصدة حالية وتُجمّع حسب تاريخ استحقاق الأقساط."],language);
 if(report===17||report===18)return studentFinanceText(
  ["Collections include effective refunds and reversals on their accounting event dates.","کۆکراوەکان گەڕاندنەوە و پێچەوانەکردنەوە جێبەجێکراوەکان بە پێی بەرواری تۆماری ژمێریاری دەگرنەوە.","تشمل التحصيلات المبالغ المستردة والعمليات المعكوسة في تواريخ أحداثها المحاسبية."],language);
 if(report===23)return studentFinanceText(
  ["Receipts are grouped by original payment date. Net amounts reflect effective corrections. Unverified future-dated evidence remains visible but is excluded from financial totals.","پسووڵەکان بە پێی بەرواری پارەدانی سەرەتایی گرووپ کراون. بڕی پاک ڕاستکردنەوە جێبەجێکراوەکان دەگرێتەوە. بەڵگەی بەرواری داهاتووی پشتڕاستنەکراوە دیارە، بەڵام لە کۆی دارایی ناژمێردرێت.","تُجمّع الإيصالات حسب تاريخ الدفع الأصلي، وتعكس المبالغ الصافية التصحيحات النافذة. تظهر المستندات المستقبلية غير المتحقق منها، لكنها تُستبعد من الإجماليات المالية."],language);
 return "";
}
