"use client";
import {currentRegisterSnapshot} from "@/src/lib/workforce-register-freshness";

import { useEffect, useMemo, useState, type FormEvent } from "react";

type Payment = { id: string; payment_reference: string; currency: string; amount: string };
type Recovery = {
 id: string; status: "requested" | "approved" | "rejected" | "confirmed"; payment_reference: string;
 mode: "cash_recovery"|"record_void"; request_reference: string; decision_reference: string | null; recovery_reference: string | null;
 amount: string; currency: string; payer_type: string; funding_responsibility: "university_funds"|"third_party_funds"|null; recovered_on: string | null; reason: string;
 journal_id: string | null; journal_status: string | null;
};
type Action = "request" | "approve" | "reject" | "confirm" | "journal";
type Props = {allowRecordVoid?: boolean;language: string; payments: Payment[]; access: Partial<Record<Action, boolean>>};
const copy = {
 EN: {
  title: "Grant payment recoveries", description: "Record an independently approved return of funds against the original payment. This does not restore grant entitlement.",
  empty: "No recoveries recorded.", payment: "Original payment", amount: "Recovery amount", reason: "Reason",
  reference: "Supporting evidence reference", date: "Recovery date or journal date", submit: "Save", cancel: "Cancel",
  request: "Request recovery", approve: "Approve", reject: "Reject", confirm: "Confirm funds returned",
  journal: "Generate journal draft", requested: "Awaiting approval", approved: "Approved", rejected: "Rejected",
  confirmed: "Recovery confirmed", previous: "Previous", next: "Next", postingRequired: "Accounting draft pending",
  draft: "Draft journal", submitted: "Submitted journal", posted: "Posted journal",
  mode: "Correction type", cash: "Funds returned", recordVoid: "Correct a third-party record (no cash)", confirmVoid: "Confirm record correction", voidConfirmed: "Record correction confirmed",
  paymentEvidenceReviewRequired: "Independently verify the historical original payment evidence before recording a cash recovery.",
  fundingUnresolved: "The original payment has no approved funding responsibility. Review its historical evidence before requesting a correction.",
  voidNotAuthorized: "Record-only corrections require an approved policy and a third-party-funded payment.",
  issue: "Could not save the recovery. Check the permitted amount, supporting evidence, actor independence and accounting dates.",
 },
 KU: {
  title: "گەڕاندنەوەی پارەی بەخشین", description: "گەڕاندنەوەی پارە بە پەسەندی سەربەخۆ لەسەر پارەدانی سەرەتایی تۆمار بکە. ئەمە مافی بەخشین ناگەڕێنێتەوە.",
  empty: "هیچ گەڕاندنەوەیەک تۆمار نەکراوە.", payment: "پارەدانی سەرەتایی", amount: "بڕی گەڕاندنەوە", reason: "هۆکار",
  reference: "ژمارەی بەڵگەی پشتگیری", date: "بەرواری گەڕاندنەوە یان تۆماری ژمێریاری", submit: "پاشەکەوتکردن", cancel: "هەڵوەشاندنەوە",
  request: "داوای گەڕاندنەوە", approve: "پەسەندکردن", reject: "ڕەتکردنەوە", confirm: "پشتڕاستکردنەوەی وەرگرتنەوەی پارە",
  journal: "دروستکردنی ڕەشنووسی تۆمار", requested: "چاوەڕوانی پەسەندکردن", approved: "پەسەندکراو", rejected: "ڕەتکراوە",
  confirmed: "گەڕاندنەوە پشتڕاست کرایەوە", previous: "پێشوو", next: "دواتر", postingRequired: "چاوەڕوانی ڕەشنووسی ژمێریاری",
  draft: "ڕەشنووسی تۆمار", submitted: "تۆماری نێردراو", posted: "تۆماری پۆستکراو",
  mode: "جۆری ڕاستکردنەوە", cash: "گەڕاندنەوەی پارە", recordVoid: "ڕاستکردنەوەی تۆماری دەرەکی (بێ پارە)", confirmVoid: "پشتڕاستکردنەوەی تۆمار", voidConfirmed: "ڕاستکردنەوەی تۆمار پشتڕاست کرایەوە",
  paymentEvidenceReviewRequired: "پێش تۆمارکردنی گەڕاندنەوەی پارە بەڵگەی پارەدانی سەرەتایی بە سەربەخۆیی پشتڕاست بکەوە.",
  fundingUnresolved: "بەرپرسیارێتی دارایی پارەدانی سەرەتایی پەسەند نەکراوە. بەڵگەی پێشوو بپشکنە.",
  voidNotAuthorized: "ڕاستکردنەوەی تۆمار پێویستی بە سیاسەتی پەسەندکراو و پارەدانی دەرەکی هەیە.",
  issue: "نەتوانرا گەڕاندنەوەکە پاشەکەوت بکرێت. بڕ، بەڵگە، سەربەخۆیی بڕیاردەران و بەروارەکان بپشکنە.",
 },
 AR: {
  title: "استرداد مدفوعات المنح", description: "سجّل استرداد الأموال بموافقة مستقلة وربطه بالدفعة الأصلية. لا يعيد ذلك استحقاق المنحة.",
  empty: "لم تُسجّل عمليات استرداد.", payment: "الدفعة الأصلية", amount: "المبلغ المسترد", reason: "السبب",
  reference: "مرجع المستند الداعم", date: "تاريخ الاسترداد أو القيد", submit: "حفظ", cancel: "إلغاء",
  request: "طلب استرداد", approve: "موافقة", reject: "رفض", confirm: "تأكيد استلام الأموال المرتجعة",
  journal: "إنشاء مسودة قيد", requested: "بانتظار الموافقة", approved: "معتمد", rejected: "مرفوض",
  confirmed: "استرداد مؤكد", previous: "السابق", next: "التالي", postingRequired: "مسودة القيد معلّقة",
  draft: "مسودة قيد", submitted: "قيد مقدّم", posted: "قيد مرحّل",
  mode: "نوع التصحيح", cash: "أموال مرتجعة", recordVoid: "تصحيح سجل جهة خارجية (دون نقد)", confirmVoid: "تأكيد تصحيح السجل", voidConfirmed: "تم تأكيد تصحيح السجل",
  paymentEvidenceReviewRequired: "تحقق بصورة مستقلة من دليل الدفعة الأصلية التاريخية قبل تسجيل استرداد نقدي.",
  fundingUnresolved: "لا توجد مسؤولية تمويل معتمدة للدفعة الأصلية. راجع أدلتها التاريخية قبل طلب التصحيح.",
  voidNotAuthorized: "يتطلب تصحيح السجل فقط سياسة معتمدة ودفعة ممولة من جهة خارجية.",
  issue: "تعذر حفظ الاسترداد. تحقّق من المبلغ والأدلة واستقلالية المراجعة والتواريخ المحاسبية.",
 },
};
const field = "mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm";
const button = "rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";
const blank = { id: "", amount: "", reason: "", reference: "", date: "", mode: "cash_recovery" };

export default function StudentGrantRecoveriesPanel({language,payments,access,allowRecordVoid}:Props) {
 const t = copy[language as keyof typeof copy] ?? copy.EN;
 const [loaded,setLoaded] = useState<{context:object;records:Recovery[];more:boolean}>();
 const [failed,setFailed]=useState<object>();
 const [page,setPage] = useState(0),[version,refresh]=useState(0);
 const [action,setAction] = useState<Action|null>(null),[values,setValues] = useState(blank);
 const [busy,setBusy] = useState(false),[error,setError] = useState("");
 const context=useMemo(()=>({page,version}),[page,version]);
 const current=currentRegisterSnapshot(loaded,context,snapshot=>snapshot.context,failed);
 const {records=[],more=false}=current??{};
 useEffect(()=>{
  const ctrl=new AbortController();
  async function load(){
   try {
    const response=await fetch("/api/student-grants/recoveries?page="+context.page,{cache:"no-store",signal:ctrl.signal});
    if(!response.ok)throw new Error();
    const body=await response.json();
    if(!ctrl.signal.aborted)setLoaded({context,records:body.records??[],more:body.more===true});
   }catch{if(!ctrl.signal.aborted){setFailed(context);setError("issue");}}
  }
  void load();return()=>ctrl.abort();
 },[context]);
 const actionReady=!!current&&!!action&&(action==="request"?payments.some(payment=>payment.id===values.id):records.some(record=>record.id===values.id));
 function start(type: Action,id="") {
  setError("");setAction(type);setValues({...blank,id});
 }
 async function save(event: FormEvent) {
  event.preventDefault();if(busy||!actionReady)return;setBusy(true);setError("");
  try {
   const response=await fetch("/api/student-grants/recoveries",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action,...values})});
   if (!response.ok) {
    const detail=await response.json();
    throw new Error(detail.error==="funding_unresolved"?"fundingUnresolved":detail.error==="void_not_authorized"?"voidNotAuthorized":detail.error==="payment_evidence_review_required"?"paymentEvidenceReviewRequired":"issue");
   }
   setAction(null); refresh(value=>value+1);
  } catch (e) {setError(e instanceof Error && (e.message==="fundingUnresolved"||e.message==="voidNotAuthorized"||e.message==="paymentEvidenceReviewRequired")?e.message:"issue");} finally {setBusy(false);}
 }
 return <section className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
  <h4 className="font-bold text-[#10294b]">{t.title}</h4>
  <p className="text-sm text-slate-600">{t.description}</p>
  {error&&<p role="alert" className="text-sm text-red-700">{error==="fundingUnresolved"?t.fundingUnresolved:error==="voidNotAuthorized"?t.voidNotAuthorized:error==="paymentEvidenceReviewRequired"?t.paymentEvidenceReviewRequired:t.issue}</p>}
  {access.request&&<button type="button" className={button} disabled={busy||!current||payments.length===0} onClick={()=>start("request")}>{t.request}</button>}
  {action&&<form className="grid gap-3 rounded-lg border bg-slate-50 p-3 sm:grid-cols-2" onSubmit={save}>
   <strong className="sm:col-span-2">{t[action]}</strong>
   {action==="request"&&<>
    {allowRecordVoid&&<label className="text-sm">{t.mode}<select className={field} value={values.mode} onChange={e=>setValues({...values,mode:e.target.value})}>
     <option value="cash_recovery">{t.cash}</option><option value="record_void">{t.recordVoid}</option>
    </select></label>}
    <label className="text-sm">{t.payment}<select className={field} required value={values.id} onChange={e=>setValues({...values,id:e.target.value})}><option value="">—</option>
    {payments.map(p=><option key={p.id} value={p.id}>{p.payment_reference} · {p.amount} {p.currency}</option>)}
    </select></label>
    <label className="text-sm">{t.amount}<input className={field} required inputMode="decimal" value={values.amount} onChange={e=>setValues({...values,amount:e.target.value})}/></label>
    <label className="text-sm">{t.reason}<input className={field} required maxLength={1000} value={values.reason} onChange={e=>setValues({...values,reason:e.target.value})}/></label>
   </>}
   {action!=="journal"&&<label className="text-sm">{t.reference}<input className={field} required maxLength={120} value={values.reference} onChange={e=>setValues({...values,reference:e.target.value})}/></label>}
   {(action==="journal"||action==="confirm")&&<label className="text-sm">{t.date}<input className={field} required type="date" value={values.date} onChange={e=>setValues({...values,date:e.target.value})}/></label>}
   <div className="flex flex-wrap gap-2 sm:col-span-2">
    <button className={button} disabled={busy||!actionReady}>{t.submit}</button>
    <button className={button} type="button" disabled={busy} onClick={()=>setAction(null)}>{t.cancel}</button>
   </div>
  </form>}
  {failed===context&&<button type="button" disabled={busy} className={button} onClick={()=>{setError("");refresh(value=>value+1);}}>{language==="KU"?"هەوڵدانەوە":language==="AR"?"إعادة المحاولة":"Retry"}</button>}
  {!!current&&!records.length&&<p className="text-sm text-slate-500">{t.empty}</p>}
  {records.map(r=><article key={r.id} className="space-y-2 border-t pt-3">
    <div className="flex flex-wrap justify-between gap-2 text-sm">
     <strong>{r.payment_reference} · <bdi>{r.amount} {r.currency}</bdi></strong><span>{r.mode==="record_void"&&r.status==="confirmed"?t.voidConfirmed:t[r.status]}</span>
    </div>
    <p className="break-words text-sm text-slate-600">{r.reason}</p>
    <p className="break-words text-sm text-slate-600">{[r.request_reference,r.decision_reference,r.recovery_reference,r.recovered_on].filter(Boolean).join(" · ")}</p>
    {r.status==="confirmed"&&r.funding_responsibility==="university_funds"&&(r.journal_id?<a className="underline text-sm" href={"/journal-entries/"+r.journal_id}>
     {r.journal_status==="posted"?t.posted:r.journal_status==="submitted"?t.submitted:t.draft}
    </a>:<p className="text-sm text-amber-700">{t.postingRequired}</p>)}
    <div className="flex flex-wrap gap-2">
     {r.status==="requested"&&access.approve&&<button type="button" className={button} disabled={busy} onClick={()=>start("approve",r.id)}>{t.approve}</button>}
     {r.status==="requested"&&access.reject&&<button type="button" className={button} disabled={busy} onClick={()=>start("reject",r.id)}>{t.reject}</button>}
     {r.status==="approved"&&access.confirm&&<button type="button" className={button} disabled={busy} onClick={()=>start("confirm",r.id)}>{r.mode==="record_void"?t.confirmVoid:t.confirm}</button>}
     {r.status==="confirmed"&&r.funding_responsibility==="university_funds"&&!r.journal_id&&access.journal&&<button type="button" className={button} disabled={busy} onClick={()=>start("journal",r.id)}>{t.journal}</button>}
    </div>
  </article>)}
  {(page>0||more)&&<div className="flex gap-2">
   <button type="button" className={button} disabled={busy||page===0} onClick={()=>{setAction(null);setError("");setPage(page-1);refresh(value=>value+1);}}>{t.previous}</button>
   <button type="button" className={button} disabled={busy||!more} onClick={()=>{setAction(null);setError("");setPage(page+1);refresh(value=>value+1);}}>{t.next}</button>
  </div>}
 </section>;
}
