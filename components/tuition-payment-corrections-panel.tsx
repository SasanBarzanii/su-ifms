"use client";
import {currentRegisterSnapshot} from "@/src/lib/workforce-register-freshness";
import {useEffect,useMemo,useState} from "react";
import { tuitionReceiptStatus } from "@/src/lib/tuition-receipt-print";
import { studentFinanceWorkflowLabel } from "@/src/lib/student-finance-ui";

import { correctionMessages as words } from "./tuition-payment-correction-messages";

type Receipt={receipt_id:string;receipt_number:string;amount:string;currency:string;payment_date:string;receipt_status?:string;student_number:string;full_name:string;installment_label:string};
type Options={request_types?:string[];refund_methods?:string[];refund_reasons?:string[];reversal_reasons?:string[];receipt_void_reasons?:string[];require_policy_reference?:boolean;require_supporting_document?:boolean;require_settlement_evidence?:boolean;allow_partial_refunds?:boolean;allow_multiple_refunds?:boolean;allow_refund_after_period_close?:boolean;allow_reversal_after_period_close?:boolean;allow_receipt_void_after_period_close?:boolean;refund_effective_stage?:string;reversal_effective_stage?:string};
type RequestRow={id:string;payment_id:string;request_type:string;amount:string|null;currency:string;refund_method:string|null;reason_code:string;reason_details:string;policy_reference:string|null;supporting_document_reference:string|null;settlement_evidence_reference:string|null;request_date:string;status:string;reviewed_at:string|null;approval_reference:string|null;rejection_reason:string|null;receipt_number:string;original_payment_amount:string;student_number:string;full_name:string;installment_label:string;can_cancel:boolean;can_approve:boolean;correction_event_id:string|null;execution_event_id:string|null;execution_reference:string|null;execution_at:string|null;execution_actor_id:string|null;settlement_status:string|null;can_execute:boolean;requires_settlement_evidence:boolean;can_confirm:boolean};
type Props={registerState:"loading"|"failed"|"ready";language:string;receipts:Receipt[];policySettingId?:string;policyVersion?:number;options?:Options;canRequest:boolean;canApprove:boolean;canExecute:boolean;canConfirm:boolean;onRefresh:()=>void};

export default function TuitionPaymentCorrectionsPanel({registerState,language,receipts,policySettingId,policyVersion,options,canRequest,canApprove,canExecute,canConfirm,onRefresh}:Props){
 const t=words[language as keyof typeof words]??words.EN;
 const [loaded,setLoaded]=useState<{context:object;requests:RequestRow[]}>(),[failed,setFailed]=useState<object>(),[version,refresh]=useState(0);
 const [selected,setSelected]=useState(""),[type,setType]=useState(""),[amount,setAmount]=useState(""),[method,setMethod]=useState(""),[reasonCode,setReasonCode]=useState(""),[details,setDetails]=useState(""),[policyReference,setPolicyReference]=useState(""),[documentReference,setDocumentReference]=useState(""),[decisionReference,setDecisionReference]=useState(""),[rejectionReason,setRejectionReason]=useState(""),[reviewId,setReviewId]=useState(""),[busy,setBusy]=useState(false),[error,setError]=useState(""),[message,setMessage]=useState("");
 const context=useMemo(()=>({version,language}),[version,language]);
 const current=currentRegisterSnapshot(loaded,context,snapshot=>snapshot.context,failed);
 const requests=current?.requests??[];
 useEffect(()=>{
  const controller=new AbortController();
  async function load(){
   try{
    const r=await fetch("/api/tuition",{cache:"no-store",signal:controller.signal});
    if(!r.ok){if(!controller.signal.aborted){setFailed(context);setError(r.status===403?t.denied:r.status===409?t.conflict:t.loadError);}return;}
    const d=await r.json();if(!controller.signal.aborted)setLoaded({context,requests:d.paymentCorrectionRequests??[]});
   }catch{if(!controller.signal.aborted){setFailed(context);setError(t.loadError);}}
  }
  void load();return()=>controller.abort();
 },[context,t]);
 const requestTypes=options?.request_types??[];
 const selectedReceipt=receipts.find(x=>x.receipt_id===selected);
 const availableTypes=selectedReceipt?.receipt_status==="future_dated"?requestTypes.filter(x=>x==="receipt_void"):requestTypes;
 const reasons=type==="refund"?(options?.refund_reasons??[]):type==="payment_reversal"?(options?.reversal_reasons??[]):type==="receipt_void"?(options?.receipt_void_reasons??[]):[];
 const ready=registerState==="ready"&&Boolean(policySettingId)&&typeof options?.require_policy_reference==="boolean"&&typeof options?.require_supporting_document==="boolean"&&requestTypes.length>0&&requestTypes.every(x=>["refund","payment_reversal","receipt_void"].includes(x))&&
 (!requestTypes.includes("refund")||(Boolean(options?.refund_methods?.length)&&Boolean(options?.refund_reasons?.length)&&["allow_partial_refunds","allow_multiple_refunds","require_settlement_evidence","allow_refund_after_period_close"].every(k=>typeof options?.[k as keyof Options]==="boolean")&&["approval","settlement_confirmation"].includes(options?.refund_effective_stage??"")))&&
 (!requestTypes.includes("payment_reversal")||(Boolean(options?.reversal_reasons?.length)&&typeof options?.allow_reversal_after_period_close==="boolean"&&typeof options?.require_settlement_evidence==="boolean"&&["approval","settlement_confirmation"].includes(options?.reversal_effective_stage??"")))&&
 (!requestTypes.includes("receipt_void")||(Boolean(options?.receipt_void_reasons?.length)&&typeof options?.allow_receipt_void_after_period_close==="boolean"));
 const labelType=(x:string)=>x==="refund"?t.refund:x==="payment_reversal"?t.reversal:t.void;
 const submit=async(e:React.FormEvent)=>{e.preventDefault();setError("");setMessage("");const receipt=receipts.find(x=>x.receipt_id===selected);
  if(registerState!=="ready")return;
  if(!ready){setError(t.incomplete);return;}if(!receipt){setError(t.noReceipts);return;}if(!availableTypes.includes(type)||!reasons.includes(reasonCode)){setError(t.incomplete);return;}
  if(details.trim().length<5){setError(t.reasonRequired);return;}if(options?.require_policy_reference&&!policyReference.trim()){setError(t.refRequired);return;}if(options?.require_supporting_document&&!documentReference.trim()){setError(t.docRequired);return;}

  if(type==="refund"&&(!amount||!/^\d+(\.\d{1,2})?$/.test(amount)||Number(amount)<=0||!(options?.refund_methods??[]).includes(method))){setError(t.incomplete);return;}
  setBusy(true);try{const r=await fetch("/api/tuition",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"request_payment_correction",payment_id:selected,type,amount:type==="refund"?amount:"",refund_method:type==="refund"?method:"",reason_code:reasonCode,reason_details:details,policy_reference:policyReference,supporting_document_reference:documentReference,settlement_evidence_reference:""})});if(!r.ok){setError(r.status===403?t.denied:r.status===409?t.conflict:t.submitError);return;}setMessage(t.submitted);setSelected("");setType("");setAmount("");setMethod("");setReasonCode("");setDetails("");setPolicyReference("");setDocumentReference("");refresh(value=>value+1);onRefresh();}catch{setError(t.submitError);}finally{setBusy(false);}
 };
 const decide=async(action:string,id:string)=>{if(busy||!current||!requests.some(x=>x.id===id&&x.can_approve))return;setBusy(true);setError("");try{const body=action==="approve_payment_correction"?{action,id,approval_reference:decisionReference.trim()}:{action,id,decision_reference:decisionReference.trim(),rejection_reason:rejectionReason.trim()};const r=await fetch("/api/tuition",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)});if(!r.ok){setError(r.status===403?t.denied:r.status===409?t.conflict:t.decisionError);return;}setMessage(action==="approve_payment_correction"?t.approvedMessage:t.rejectedMessage);setReviewId("");setDecisionReference("");setRejectionReason("");refresh(value=>value+1);onRefresh();}catch{setError(t.decisionError);}finally{setBusy(false);}};
 const cancel=async(id:string)=>{if(busy||!current||!requests.some(x=>x.id===id&&x.can_cancel))return;setBusy(true);setError("");try{const r=await fetch("/api/tuition",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"cancel_payment_correction",id})});if(!r.ok){setError(r.status===403?t.denied:r.status===409?t.conflict:t.cancelError);return;}setMessage(t.cancelledMessage);refresh(value=>value+1);onRefresh();}catch{setError(t.cancelError);}finally{setBusy(false);}};

 const recordExecution=async(x:RequestRow,form:FormData)=>{if(busy||!current||!requests.some(row=>row.id===x.id&&row.can_execute))return;setBusy(true);setError("");setMessage("");try{const r=await fetch("/api/tuition",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"record_payment_correction_execution",correction_event_id:x.correction_event_id,execution_reference:String(form.get("reference") ?? "").trim(),execution_evidence_reference:String(form.get("evidence") ?? "").trim(),executed_at:new Date().toISOString()})});if(!r.ok){setError(r.status===403?t.denied:r.status===409?t.conflict:t.executionError);return;}setMessage(t.executionRecorded);refresh(value=>value+1);onRefresh();}catch{setError(t.executionError);}finally{setBusy(false);}};
 const decideSettlement=async(x:RequestRow,form:FormData)=>{if(busy||!current||!requests.some(row=>row.id===x.id&&row.can_confirm))return;setBusy(true);setError("");setMessage("");try{const r=await fetch("/api/tuition",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"confirm_payment_correction_settlement",execution_event_id:x.execution_event_id,outcome:form.get("outcome"),decision_reference:String(form.get("reference") ?? "").trim(),settlement_evidence_reference:String(form.get("evidence") ?? "").trim()})});if(!r.ok){setError(r.status===403?t.denied:r.status===409?t.conflict:t.settlementError);return;}setMessage(form.get("outcome")==="confirmed"?t.settlementConfirmed:t.settlementFailed);refresh(value=>value+1);onRefresh();}catch{setError(t.settlementError);}finally{setBusy(false);}};
 const field=(label:string,value:string,onChange:(v:string)=>void,required=false)=><label className="block text-sm">{label}<input required={required} value={value} onChange={e=>onChange(e.target.value)} className="mt-1 w-full rounded-lg border p-2"/></label>;
 return <section lang={language === "KU" ? "ckb" : language === "AR" ? "ar" : "en"} dir={language === "KU" || language === "AR" ? "rtl" : "ltr"} className="space-y-4 rounded-xl border bg-white p-4">
  <header><h3 className="font-bold text-[#10294b]">{t.title}</h3><p className="mt-1 text-sm text-slate-500">{t.subtitle}</p>{policySettingId&&<p className="mt-1 text-xs text-slate-500">{t.policyVersion} {policyVersion??"—"} · {policySettingId}</p>}</header>
  {failed===context&&<button type="button" disabled={busy} onClick={()=>{setError("");refresh(value=>value+1);}} className="rounded border p-2 text-sm">{language==="KU"?"هەوڵدانەوە":language==="AR"?"إعادة المحاولة":"Retry"}</button>}
  {error&&<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{error}</p>}{message&&<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{message}</p>}
  {canRequest&&<div className="rounded-lg border p-3"><h4 className="font-semibold text-[#10294b]">{t.request}</h4>{registerState==="loading"?<p role="status" className="mt-2 text-sm text-slate-500">{t.policyLoading}</p>:registerState==="failed"?<p role="alert" className="mt-2 text-sm text-red-700">{t.policyUnavailable}</p>:!policySettingId||!options?<p className="mt-2 text-sm text-amber-800">{t.missing}</p>:!ready?<p className="mt-2 text-sm text-amber-800">{t.incomplete}</p>:receipts.length===0?<p className="mt-2 text-sm text-slate-500">{t.noReceipts}</p>:<form onSubmit={submit} className="mt-3 grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
   <label className="text-sm">{t.payment}<select required value={selected} onChange={e=>{setSelected(e.target.value);setType("");setAmount("");setMethod("");setReasonCode("");setDetails("");setPolicyReference("");setDocumentReference("");}} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.select}</option>{receipts.map(x=><option key={x.receipt_id} value={x.receipt_id}>{x.receipt_number} · {x.student_number} · {x.amount} {x.currency} · {tuitionReceiptStatus(x.receipt_status,language)}</option>)}</select></label>
   <label className="text-sm">{t.type}<select required value={type} onChange={e=>{setType(e.target.value);setReasonCode("");setAmount("");setMethod("");setDetails("");setPolicyReference("");setDocumentReference("");}} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.select}</option>{availableTypes.map(x=><option key={x} value={x}>{labelType(x)}</option>)}</select></label>
   {type==="refund"&&<label className="text-sm">{t.amount}<input required type="number" min="0.01" step="0.01" value={amount} onChange={e=>setAmount(e.target.value)} className="mt-1 w-full rounded-lg border p-2"/></label>}
   {type==="refund"&&<label className="text-sm">{t.method}<select required value={method} onChange={e=>setMethod(e.target.value)} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.select}</option>{(options?.refund_methods??[]).map(x=><option key={x} value={x}>{studentFinanceWorkflowLabel(x,language)}</option>)}</select></label>}
   <label className="text-sm">{t.reasonCode}<select required value={reasonCode} onChange={e=>setReasonCode(e.target.value)} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.select}</option>{reasons.map(x=><option key={x} value={x}>{x}</option>)}</select></label>
   <label className="text-sm sm:col-span-2">{t.details}<textarea required minLength={5} maxLength={1000} value={details} onChange={e=>setDetails(e.target.value)} className="mt-1 w-full rounded-lg border p-2" rows={2}/></label>
   {field(t.policy,policyReference,setPolicyReference,options?.require_policy_reference===true)}
   {field(t.document,documentReference,setDocumentReference,options?.require_supporting_document===true)}

   <button disabled={busy||!selected||!type||!reasonCode||details.trim().length<5} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50 sm:col-span-2 xl:col-span-3">{t.submit}</button>
  </form>}</div>}
  <div className="space-y-3"><h4 className="font-semibold text-[#10294b]">{t.title}</h4>{!current?failed===context?null:<p role="status" className="text-sm text-slate-500">{language==="KU"?"بارکردنی ڕاستکردنەوەکان…":language==="AR"?"جارٍ تحميل التصحيحات…":"Loading corrections…"}</p>:requests.length===0?<p className="text-sm text-slate-500">{t.none}</p>:requests.map(x=><article key={x.id} className="rounded-lg border p-3">
   <div className="flex flex-wrap items-start justify-between gap-2"><div><p className="font-semibold">{x.receipt_number} · {x.student_number} · {x.full_name}</p><p className="text-xs text-slate-500">{labelType(x.request_type)} · {x.installment_label} · {x.request_date}</p></div><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{t[x.status as keyof typeof t]??x.status}</span></div>
   <p className="mt-2 text-sm">{t.original}: {x.original_payment_amount} {x.currency}{x.amount?" · "+t.amount+": "+x.amount+" "+x.currency:""}</p><p className="text-sm">{t.reasonCode}: <bdi>{x.reason_code}</bdi> · <bdi>{x.reason_details}</bdi></p>
   <p className="mt-1 text-xs text-slate-500">{t.evidence}: {x.policy_reference??"—"} · {x.supporting_document_reference??"—"} · {x.settlement_evidence_reference??"—"}</p>
   {x.status==="rejected"&&<p className="mt-1 text-sm text-red-700">{t.rejection}: {x.rejection_reason}</p>}{x.status==="approved"&&<><p className="mt-1 text-xs text-slate-500">{t.approvalRef}: {x.approval_reference} · {x.reviewed_at}</p><p className="mt-1 text-xs text-slate-500">{t.settlementState}: {t[x.settlement_status as keyof typeof t]??x.settlement_status??"—"}{x.execution_reference?" · "+x.execution_reference:""}</p></>}
   {x.status==="approved"&&(x.can_execute&&canExecute||x.can_confirm&&canConfirm)&&<div className="mt-3 space-y-2">
    {x.can_execute && canExecute && <form className="grid gap-2 sm:grid-cols-2" onSubmit={event => {
     event.preventDefault();
     void recordExecution(x, new FormData(event.currentTarget));
    }}>
     <label>{t.execution}<input name="reference" required maxLength={120} className="mt-1 w-full rounded-lg border p-2" /></label>
     <label>{t.executionEvidence}<input name="evidence" maxLength={1024} className="mt-1 w-full rounded-lg border p-2" /></label>
     <button disabled={busy} className="rounded bg-[#10294b] px-3 py-2 text-white">{t.recordExecution}</button>
    </form>}
    {x.can_confirm && canConfirm && <form key={x.execution_event_id} className="grid gap-2 sm:grid-cols-2" onSubmit={event => {
     event.preventDefault();
     const submitter = (event.nativeEvent as SubmitEvent).submitter;
     if (submitter) void decideSettlement(x, new FormData(event.currentTarget, submitter));
    }}>
     <label>{t.decisionReference}<input name="reference" required maxLength={120} className="mt-1 w-full rounded-lg border p-2" /></label>
     <label>{t.settlementEvidence}<input name="evidence" required={x.requires_settlement_evidence} maxLength={1024} className="mt-1 w-full rounded-lg border p-2" /></label>
     <button name="outcome" value="confirmed" disabled={busy} className="rounded bg-[#10294b] px-3 py-2 text-white">{t.confirmSettlement}</button>
     <button name="outcome" value="failed" disabled={busy} className="rounded border px-3 py-2">{t.failSettlement}</button>
    </form>}
   </div>}
   {x.status==="pending"&&(x.can_approve&&canApprove||x.can_cancel&&canRequest)&&<div className="mt-3 space-y-2">
    {x.can_approve&&canApprove&&<>{field(t.approvalRef,reviewId===x.id?decisionReference:"",v=>{if(reviewId!==x.id)setRejectionReason("");setReviewId(x.id);setDecisionReference(v);},true)}<div className="flex flex-wrap gap-2"><button type="button" disabled={busy||reviewId!==x.id||!decisionReference.trim()} onClick={()=>void decide("approve_payment_correction",x.id)} className="rounded bg-[#10294b] px-3 py-2 text-sm text-white disabled:opacity-50">{t.approve}</button><input value={reviewId===x.id?rejectionReason:""} onChange={e=>{if(reviewId!==x.id)setDecisionReference("");setReviewId(x.id);setRejectionReason(e.target.value);}} aria-label={t.rejection} placeholder={t.rejection} className="min-w-0 flex-1 rounded border p-2 text-sm"/><button type="button" disabled={busy||reviewId!==x.id||!decisionReference.trim()||rejectionReason.trim().length<5} onClick={()=>void decide("reject_payment_correction",x.id)} className="rounded border border-red-300 px-3 py-2 text-sm text-red-700 disabled:opacity-50">{t.reject}</button></div></>}
    {x.can_cancel&&canRequest&&<button type="button" disabled={busy} onClick={()=>void cancel(x.id)} className="rounded border px-3 py-2 text-sm">{t.cancel}</button>}
   </div>}
  </article>)}</div>
 </section>;
}
