import { BRAND_ASSETS, brandCopy, normalizeBrandLanguage } from "@/src/lib/brand";

const esc=(v:unknown)=>String(v??"—").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]??c));

const words={
 EN:{official:"Official Tuition Payment Receipt",copy:"Historical Tuition Receipt Copy",unverified:"Unverified Tuition Receipt Evidence",number:"Receipt number",student:"Student",year:"Academic year",installment:"Installment",faculty:"Faculty / Department",date:"Recorded payment date",method:"Payment method",reference:"Payment reference",status:"Receipt status",original:"Original recorded amount",refund:"Effective refunds",reversal:"Effective reversals",net:"Current net recorded payment",unrecognized:"Not recognized — review required",recorded:"Payment recorded in the university register; bank settlement is separate.",voided:"This receipt document is void and must not be presented as a valid receipt. A document void does not itself reverse the recorded payment.",corrected:"This is a historical copy with corrections. Do not use the original amount as proof of the current net payment.",pending:"A financial correction awaits settlement; only effective corrections are included in the current net amount.",held:"The receipt was recorded before its stated payment date or its status is unresolved. It is not verified payment evidence and is excluded from recognized collections until independently verified.",verified:"Legacy payment evidence was independently verified; the original record was preserved.",cashier:"Cashier / Receiver",signature:"Authorized signature",seal:"University seal",valid:"Valid",reversed:"Reversed",refunded:"Refunded",partial:"Partially refunded",pendingRefund:"Refund awaiting settlement",partialPending:"Partially refunded; further refund awaits settlement",pendingReversal:"Reversal awaiting settlement",voidStatus:"Voided",future:"Future-dated evidence — review required",unknown:"Status unavailable — review required"},
 KU:{official:"پسووڵەی فەرمی پارەدانی کرێی خوێندن",copy:"کۆپی مێژوویی پسووڵەی کرێی خوێندن",unverified:"بەڵگەی پسووڵەی کرێی خوێندنی پشتڕاستنەکراوە",number:"ژمارەی پسووڵە",student:"خوێندکار",year:"ساڵی خوێندن",installment:"قسط",faculty:"کۆلێژ / بەش",date:"بەرواری تۆمارکراوی پارەدان",method:"شێوازی پارەدان",reference:"ئاماژەی پارەدان",status:"دۆخی پسووڵە",original:"بڕی سەرەتایی تۆمارکراو",refund:"گەڕاندنەوە جێبەجێکراوەکان",reversal:"پێچەوانەکردنەوە جێبەجێکراوەکان",net:"بڕی پاکی پارەدانی تۆمارکراوی ئێستا",unrecognized:"دانپێدانەنراوە — پێداچوونەوە پێویستە",recorded:"پارەدان لە تۆماری زانکۆ تۆمار کرا؛ گەیشتنی پارە بە بانک جیاوازە.",voided:"ئەم بەڵگەی پسووڵەیە پووچەڵکراوەتەوە و نابێت وەک پسووڵەی دروست پێشکەش بکرێت. پووچەڵکردنەوەی بەڵگە خۆی پارەدانی تۆمارکراو پێچەوانە ناکاتەوە.",corrected:"ئەمە کۆپی مێژووییە بە ڕاستکردنەوەکانەوە. بڕی سەرەتایی وەک بەڵگەی بڕی پاکی ئێستا بەکارمەهێنە.",pending:"ڕاستکردنەوەی دارایی چاوەڕێی یەکلاکردنەوەیە؛ تەنها ڕاستکردنەوە جێبەجێکراوەکان لە بڕی پاکی ئێستا هەژمار دەکرێن.",held:"پسووڵەکە پێش بەرواری پارەدانی دیاریکراو تۆمار کراوە یان دۆخەکەی یەکلا نەکراوەتەوە. بەڵگەی پارەدانی پشتڕاستکراوە نییە و تا پێداچوونەوەی سەربەخۆ لە کۆکراوە پەسەندکراوەکان ناژمێردرێت.",verified:"بەڵگەی پارەدانی پێشوو بە سەربەخۆیی پشتڕاست کرایەوە؛ تۆماری سەرەتایی پارێزرا.",cashier:"وەرگری پارە",signature:"واژووی بەرپرسیار",seal:"مۆری زانکۆ",valid:"دروست",reversed:"پێچەوانەکراوە",refunded:"گەڕێنراوەتەوە",partial:"بەشێکی گەڕێنراوەتەوە",pendingRefund:"گەڕاندنەوە چاوەڕێی یەکلاکردنەوەیە",partialPending:"بەشێکی گەڕێنراوەتەوە؛ گەڕاندنەوەی زیاتر چاوەڕێی یەکلاکردنەوەیە",pendingReversal:"پێچەوانەکردنەوە چاوەڕێی یەکلاکردنەوەیە",voidStatus:"پووچەڵکراوەتەوە",future:"بەڵگەی بەرواری داهاتوو — پێداچوونەوە پێویستە",unknown:"دۆخ بەردەست نییە — پێداچوونەوە پێویستە"},
 AR:{official:"إيصال رسمي لدفع الرسوم الدراسية",copy:"نسخة تاريخية من إيصال الرسوم الدراسية",unverified:"مستند إيصال رسوم دراسية غير متحقق منه",number:"رقم الإيصال",student:"الطالب",year:"السنة الدراسية",installment:"القسط",faculty:"الكلية / القسم",date:"تاريخ الدفع المسجل",method:"طريقة الدفع",reference:"مرجع الدفع",status:"حالة الإيصال",original:"المبلغ الأصلي المسجل",refund:"المبالغ المستردة النافذة",reversal:"المبالغ المعكوسة النافذة",net:"صافي الدفعة المسجلة حالياً",unrecognized:"غير معترف به — يلزم التحقق",recorded:"تم تسجيل الدفعة في سجل الجامعة؛ والتسوية المصرفية إجراء منفصل.",voided:"مستند الإيصال هذا مبطل ولا يجوز تقديمه كإيصال ساري. إبطال المستند لا يعكس الدفعة المسجلة بحد ذاته.",corrected:"هذه نسخة تاريخية تتضمن التصحيحات. لا تستخدم المبلغ الأصلي دليلاً على صافي الدفعة الحالية.",pending:"يوجد تصحيح مالي بانتظار التسوية؛ لا تشمل المبالغ الصافية الحالية إلا التصحيحات النافذة.",held:"سُجل الإيصال قبل تاريخ الدفع المحدد أو لم تُحسم حالته. ليس دليلاً على دفعة متحقق منها ويستبعد من التحصيلات المعترف بها حتى إجراء تحقق مستقل.",verified:"تم التحقق من دليل الدفعة التاريخية بصورة مستقلة مع الحفاظ على السجل الأصلي.",cashier:"أمين الصندوق / المستلم",signature:"توقيع المسؤول",seal:"ختم الجامعة",valid:"ساري",reversed:"معكوس",refunded:"مسترد",partial:"مسترد جزئياً",pendingRefund:"استرداد بانتظار التسوية",partialPending:"مسترد جزئياً؛ استرداد إضافي بانتظار التسوية",pendingReversal:"عكس بانتظار التسوية",voidStatus:"مبطل",future:"مستند بتاريخ مستقبلي — يلزم التحقق",unknown:"الحالة غير متاحة — يلزم التحقق"},
} as const;

const keys={
 valid:"valid",voided:"voidStatus",reversed:"reversed",refunded:"refunded",partially_refunded:"partial",
 refund_pending_settlement:"pendingRefund",partially_refunded_pending_settlement:"partialPending",
 reversal_pending_settlement:"pendingReversal",future_dated:"future",
} as const;

export function tuitionReceiptStatus(status:unknown,language:string){
 const t=words[normalizeBrandLanguage(language)];
 return typeof status==="string"&&Object.hasOwn(keys,status)?t[keys[status as keyof typeof keys]]:t.unknown;
}

/** Render the exact recorded and effective amounts, without JS financial arithmetic. */
export function renderTuitionReceipt(x:Record<string,unknown>,language:string,origin:string,methodLabel:unknown){
 const t=words[normalizeBrandLanguage(language)],brand=brandCopy(language);
 const status=typeof x.receipt_status==="string"?x.receipt_status:"",known=Object.hasOwn(keys,status);
 const hasEffectiveAmounts=typeof x.refunded_amount==="string"&&typeof x.reversed_amount==="string";
 const held=x.evidence_review_required===true||status==="future_dated"||!known||x.net_amount==null||!hasEffectiveAmounts;
 const pending=status.includes("pending_settlement"),voided=status==="voided";
 const valid=!held&&hasEffectiveAmounts&&status==="valid"&&!x.refund_pending_settlement&&!x.reversal_pending_settlement;
 const title=held?t.unverified:valid?t.official:t.copy;
 const warning=held||!hasEffectiveAmounts?t.held:voided?t.voided:pending?t.pending:valid?t.recorded:t.corrected;
 const amount=(v:unknown)=>v==null?"—":esc(v)+" "+esc(x.currency);
 const row=(label:string,value:string)=>`<div class="row"><span>${esc(label)}</span><bdi>${value}</bdi></div>`;
 const asset=(name:keyof typeof BRAND_ASSETS,alt:string)=>`<img class="${name}" src="${esc(origin+BRAND_ASSETS[name].src)}" alt="${esc(alt)}">`;
 return `<!doctype html><html lang="${brand.lang}" dir="${brand.dir}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${esc(x.receipt_number)}</title><style>
 @page{size:A4;margin:18mm}body{font-family:Arial,sans-serif;color:#10294b;margin:24px}.head{text-align:center;border-bottom:3px solid #d6b45a;padding-bottom:16px}
 .marks{display:flex;align-items:center;justify-content:center;gap:18px;margin:0 auto 10px}.marks img,.flag{display:block;max-width:100%;height:auto;object-fit:contain}.university{width:2.4cm}.saen{width:1.7cm}.flag{width:1.3cm;margin:0 auto}.motto{color:#64748b;font-size:12px}
 .receipt{padding:14px;border:1px solid #d1d5db}.row{display:flex;flex-wrap:wrap;column-gap:16px;justify-content:space-between;padding:8px;border-bottom:1px solid #e5e7eb}.row bdi{font-weight:bold;overflow-wrap:anywhere}.status{font-weight:bold;border:2px solid ${valid?"#166534":"#9f1239"};padding:12px;margin:14px 0}.amounts{border-top:2px solid #d6b45a}.sign{display:flex;justify-content:space-between;margin-top:64px}.line{border-top:1px solid #334155;width:30%;padding-top:8px;text-align:center;font-size:12px}.foot{margin-top:25px;text-align:center;color:#64748b;font-size:11px}@media print{body{margin:0}}
 </style></head><body><header class="head"><div class="marks">${asset("university",brand.universityMark)}${asset("saen",brand.saenMark)}</div>${asset("flag",brand.flag)}<h1>${esc(brand.institution)} · SU-IFMS</h1><p class="motto">${esc(brand.motto)}</p><h2>${esc(title)}</h2></header>
 <aside class="status">${esc(t.status)}: ${esc(tuitionReceiptStatus(held&&status!=="future_dated"?"unknown":status,language))}<p>${esc(warning)}</p>${x.evidence_review_status==="approved"?`<p>${esc(t.verified)}</p>`:""}</aside>
 <section class="receipt">
 ${row(t.number,esc(x.receipt_number))}
 ${row(t.student,esc(x.student_name)+" · "+esc(x.student_number))}
 ${row(t.year,esc(x.academic_year))}
 ${row(t.installment,esc(x.installment_label))}
 ${row(t.faculty,esc(x.faculty_name)+" / "+esc(x.department_name))}
 ${row(t.date,esc(x.payment_date))}
 ${row(t.method,esc(methodLabel))}
 ${row(t.reference,esc(x.reference_number))}
 <section class="amounts">${row(t.original,amount(x.amount))}${row(t.refund,held?"—":amount(x.refunded_amount))}${row(t.reversal,held?"—":amount(x.reversed_amount))}${row(t.net,held||!hasEffectiveAmounts?esc(t.unrecognized):amount(x.net_amount))}</section>
 </section>
 ${valid?`<div class="sign"><div class="line">${esc(t.cashier)}</div><div class="line">${esc(t.signature)}</div><div class="line">${esc(t.seal)}</div></div>`:""}
 <footer class="foot">${esc(brand.institution)} · ${esc(brand.motto)}</footer><script>window.onload=()=>window.print()</script></body></html>`;
}
