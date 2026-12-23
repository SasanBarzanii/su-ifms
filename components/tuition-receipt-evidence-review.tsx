"use client";
import { useState } from "react";
import { studentFinanceText, studentFinanceDirection } from "@/src/lib/student-finance-ui";

export type TuitionReceiptEvidence={
 receipt_id:string;
 evidence_review_required?:boolean;
 evidence_review_status?:"pending"|"approved"|"rejected"|null;
 evidence_review_id?:string|null;
 evidence_reference?:string|null;
 evidence_review_reason?:string|null;
 evidence_decision_reference?:string|null;
 evidence_review_assessment?:{candidate_net:string|null;available:string|null;issue:string|null}|null;
 can_request_evidence_review?:boolean;
 can_decide_evidence_review?:boolean;
};

export default function TuitionReceiptEvidenceReview({receipt,language,busy,onAction}:{
 receipt:TuitionReceiptEvidence;language:string;busy:boolean;onAction:(body:Record<string,unknown>)=>Promise<string>;
}){
 const [reference,setReference]=useState(""),[reason,setReason]=useState(""),[decisionReference,setDecisionReference]=useState("");
 const tr=(v:readonly [string,string,string])=>studentFinanceText(v,language);
 const status=receipt.evidence_review_status;
 if(!receipt.evidence_review_required&&!status)return null;
 const text=receipt.evidence_review_required
  ?tr(["Unresolved historical receipt evidence. It cannot be recognized as received until independent review on or after the stated payment date.","بەڵگەی پسووڵەی مێژوویی یەکلا نەکراوەتەوە. تا پێداچوونەوەی سەربەخۆ لە بەرواری پارەدانی دیاریکراو یان دوای ئەوە، وەک پارەی وەرگیراو دانپێدانانرێت.","مستند إيصال تاريخي غير محسوم. لا يُعترف به كدفعة مستلمة قبل تحقق مستقل في تاريخ الدفع المحدد أو بعده."])
  :tr(["Legacy receipt evidence was independently verified; the original record is preserved.","بەڵگەی پسووڵەی پێشوو بە سەربەخۆیی پشتڕاست کرایەوە؛ تۆماری سەرەتایی پارێزرا.","تم التحقق من مستند الإيصال التاريخي بصورة مستقلة؛ والسجل الأصلي محفوظ."]);
 const statusLabel=status==="pending"?tr(["Evidence review pending","پێداچوونەوەی بەڵگە چاوەڕوانە","التحقق من المستند قيد النظر"]):status==="approved"?tr(["Evidence verified","بەڵگە پشتڕاست کرایەوە","تم التحقق من المستند"]):status==="rejected"?tr(["Evidence review rejected","پێداچوونەوەی بەڵگە ڕەتکرایەوە","رُفض التحقق من المستند"]):tr(["Evidence not yet verified","بەڵگە هێشتا پشتڕاست نەکراوەتەوە","لم يتم التحقق من المستند بعد"]);
 const evidenceLabel=tr(["Payment evidence reference","ئاماژەی بەڵگەی پارەدان","مرجع مستند الدفع"]);
 const reasonLabel=tr(["Review reason","هۆکاری پێداچوونەوە","سبب التحقق"]);
 const balance=receipt.evidence_review_assessment;
 const issueLabels:Record<string,readonly [string,string,string]>={
  future_payment_date:["Payment date has not arrived.","بەرواری پارەدان هێشتا نەهاتووە.","لم يحل تاريخ الدفع بعد."],
  unresolved_installment:["The linked installment requires reconciliation.","قسطە بەستراوەکە پێویستی بە یەکخستنەوە هەیە.","القسط المرتبط يحتاج إلى تسوية."],
  correction_anomaly:["Prior correction evidence is inconsistent or not yet effective.","بەڵگەی ڕاستکردنەوەی پێشوو ناکۆکە یان هێشتا جێبەجێ نەکراوە.","أدلة التصحيح السابقة غير متسقة أو غير نافذة بعد."],
  overpayment:["Recognition would exceed the current outstanding amount. Reconcile the account first.","دانپێدانان لە باڵانسی ماوەی ئێستا زیاتر دەبێت. پێشتر هەژمارەکە یەک بخەرەوە.","سيؤدي الاعتراف إلى تجاوز الرصيد المستحق الحالي. سوِّ الحساب أولاً."],
 };
 const decisionLabel=tr(["Decision evidence reference","ئاماژەی بەڵگەی بڕیار","مرجع مستند القرار"]);
 async function request(e:React.FormEvent){e.preventDefault();const result=await onAction({action:"request_receipt_evidence_review",payment_id:receipt.receipt_id,evidence_reference:reference.trim(),reason:reason.trim()});if(result){setReference("");setReason("");}}
 async function decide(decision:"approved"|"rejected"){if(!receipt.evidence_review_id||!decisionReference.trim())return;const result=await onAction({action:"decide_receipt_evidence_review",id:receipt.evidence_review_id,decision,decision_reference:decisionReference.trim()});if(result)setDecisionReference("");}
 return <div dir={studentFinanceDirection(language)} className={"mt-2 rounded-lg border p-3 text-xs "+(receipt.evidence_review_required?"border-amber-300 bg-amber-50 text-amber-900":"border-emerald-200 bg-emerald-50 text-emerald-900")}>
  <p className="font-semibold">{statusLabel}</p><p className="mt-1">{text}</p>
  {receipt.evidence_reference&&<p className="break-words">{evidenceLabel}: <bdi>{receipt.evidence_reference}</bdi></p>}
  {receipt.evidence_review_reason&&<p className="break-words">{reasonLabel}: <bdi>{receipt.evidence_review_reason}</bdi></p>}
  {balance&&<div className="mt-2 space-y-1">
   <p>{tr(["Net amount if verified","بڕی پاک ئەگەر پشتڕاست بکرێتەوە","صافي المبلغ إذا تم التحقق"])}: <bdi>{balance.candidate_net??"—"}</bdi> · {tr(["Current outstanding","باڵانسی ماوەی ئێستا","الرصيد المستحق الحالي"])}: <bdi>{balance.available??"—"}</bdi></p>
   {balance.issue&&<p role="status" className="font-semibold text-rose-800">{tr(issueLabels[balance.issue]??["Review the financial evidence before approval.","پێش پەسەندکردن بەڵگە داراییەکان بپشکنە.","راجع الأدلة المالية قبل الاعتماد."])}</p>}
  </div>}
  {receipt.evidence_decision_reference&&<p className="break-words">{decisionLabel}: <bdi>{receipt.evidence_decision_reference}</bdi></p>}
  {receipt.can_request_evidence_review&&<form className="mt-3 grid gap-2" onSubmit={request}>
   <label>{evidenceLabel}<input required maxLength={1024} className="mt-1 w-full rounded border bg-white p-2" value={reference} onChange={e=>setReference(e.target.value)}/></label>
   <label>{reasonLabel}<textarea required minLength={5} maxLength={1000} className="mt-1 w-full rounded border bg-white p-2" value={reason} onChange={e=>setReason(e.target.value)}/></label>
   <button disabled={busy||!reference.trim()||reason.trim().length<5} className="w-fit rounded bg-[#10294b] px-3 py-2 font-semibold text-white disabled:opacity-50">{tr(["Request independent verification","داوای پشتڕاستکردنەوەی سەربەخۆ","طلب تحقق مستقل"])}</button>
  </form>}
  {receipt.can_decide_evidence_review&&<div className="mt-3 grid gap-2">
   <label>{decisionLabel}<input required maxLength={1024} className="mt-1 w-full rounded border bg-white p-2" value={decisionReference} onChange={e=>setDecisionReference(e.target.value)}/></label>
   <div className="flex flex-wrap gap-2"><button type="button" disabled={busy||!decisionReference.trim()||Boolean(balance?.issue)} onClick={()=>void decide("approved")} className="rounded bg-emerald-700 px-3 py-2 font-semibold text-white disabled:opacity-50">{tr(["Approve evidence","پەسەندکردنی بەڵگە","اعتماد المستند"])}</button><button type="button" disabled={busy||!decisionReference.trim()} onClick={()=>void decide("rejected")} className="rounded bg-rose-700 px-3 py-2 font-semibold text-white disabled:opacity-50">{tr(["Reject evidence","ڕەتکردنەوەی بەڵگە","رفض المستند"])}</button></div>
  </div>}
 </div>;
}
