"use client";

import { useEffect,useRef,useState,type FormEvent } from "react";
import { useRouter } from "next/navigation";
import { useBrandLanguage } from "@/components/brand-experience";
import { moduleLabel } from "@/src/lib/workspace-navigation";
import { AI_MODULES,type AiModuleId,type AiLanguage } from "@/src/lib/ai-sib/catalog";
import { aiCopy } from "@/src/lib/ai-sib/copy";
import { localizedFactLabel } from "@/src/lib/ai-sib/fact-copy";
import { containsObviousSensitiveText,parseJournalProposal,MAX_QUESTION_CHARS,type AiTurn,type JournalProposal } from "@/src/lib/ai-sib/contract";
import { checkPendingAiProposal,setPendingAiProposal,type PendingAiProposal } from "@/src/lib/ai-sib/pending-proposal";
import { AiClientError,aiClientErrorCode,requestAiAnswer,type AiErrorCode,type AiSibStatus } from "@/src/lib/ai-sib/client";

type Source={module:AiModuleId;policyAvailability:string;policies:{key:string;scope?:string;state:string;version?:number;effective_from?:string;effective_to?:string|null}[];facts:{label:string;state:string;count?:number}[];records?:{reference:string;kind:string;state:string}[]};
type Result={answer:string;requestId:string;effectiveDate:string;actorId:string;routingMethod?:string;officialIdentity?:{name:string;role:string;institution:string;system:string;motto:string}|null;workflowControls?:string[];workflowConflict?:boolean;proposal:JournalProposal|null;fingerprint:string|null;proposalUnavailable:boolean;sources:Source[];modules:AiModuleId[]};
type ChatItem={id:number;question:string;result?:Result;error?:AiErrorCode};
const today=()=>{const x=new Date();return x.getFullYear()+"-"+String(x.getMonth()+1).padStart(2,"0")+"-"+String(x.getDate()).padStart(2,"0");};
function label(id:AiModuleId,language:AiLanguage){
  const extra={budget:{EN:"Budget Management",KU:"بەڕێوەبردنی بودجە",AR:"إدارة الموازنة"},assets:{EN:"Fixed Assets",KU:"سامانە جێگیرەکان",AR:"الأصول الثابتة"},currencies:{EN:"Currencies & Exchange Rates",KU:"دراو و نرخی ئاڵوگۆڕ",AR:"العملات وأسعار الصرف"}} as const;
  if(id in extra)return extra[id as keyof typeof extra][language];
  const m=AI_MODULES.find(m=>m.id===id);
  return m?moduleLabel(m.name,language):id;
}

export default function AiSibPanel({status,active}:{status:AiSibStatus;active:boolean}){
 const language=useBrandLanguage(),t=aiCopy[language],router=useRouter();
 const [question,setQuestion]=useState(""),[ack,setAck]=useState(false),[busy,setBusy]=useState(false),[error,setError]=useState<AiErrorCode|"policyChanged"|null>(null);
 const [items,setItems]=useState<ChatItem[]>([]);
 const request=useRef<AbortController|null>(null),generation=useRef(0),sequence=useRef(0),last=useRef<HTMLDivElement|null>(null);
 useEffect(()=>()=>request.current?.abort(),[]);
 useEffect(()=>{if(active&&items.length)last.current?.scrollIntoView({block:"nearest",behavior:"smooth"});},[active,items.length,busy]);
 function clear(){
   generation.current++;request.current?.abort();request.current=null;setBusy(false);setItems([]);setQuestion("");setError(null);
 }
 async function ask(e:FormEvent){
  e.preventDefault();
  const written=question.trim();
  if(busy||!ack||!written)return;
  if(containsObviousSensitiveText(written)){setError("invalid_request");return;}
  const history:AiTurn[]=items.filter(x=>x.result).map(x=>({role:"user" as const,text:x.question})).slice(-2).map(x=>({...x,text:x.text.slice(0,1200)})).filter(x=>!containsObviousSensitiveText(x.text));
  const id=++sequence.current,current=++generation.current,controller=new AbortController();
  request.current?.abort();request.current=controller;
  setBusy(true);setError(null);setItems(prev=>[...prev.slice(-11),{id,question:written}]);setQuestion("");
  try{
   const data=await requestAiAnswer({autoRoute:true,question:written,effectiveDate:today(),language,...(status.dataMode==="live"?{dataAcknowledgement:true}:{syntheticAcknowledgement:true}),history},controller.signal);
   if(generation.current!==current||controller.signal.aborted)return;
   if(typeof data.answer!=="string"||typeof data.requestId!=="string"||typeof data.effectiveDate!=="string"||data.actorId!==status.actorId||!Array.isArray(data.modules)||data.modules.some((m:unknown)=>!status.modules.includes(m as AiModuleId)))throw new AiClientError("invalid_response");
   const proposal=parseJournalProposal(data.journalProposal),fingerprint=typeof data.proposalFingerprint==="string"&&/^[a-f0-9]{64}$/.test(data.proposalFingerprint)?data.proposalFingerprint:null;
   const identity=data.officialIdentity&&typeof data.officialIdentity==="object"&&!Array.isArray(data.officialIdentity)?data.officialIdentity as Record<string,unknown>:null;
   const result:Result={answer:data.answer,requestId:data.requestId,effectiveDate:data.effectiveDate,actorId:data.actorId,modules:data.modules as AiModuleId[],routingMethod:typeof data.routingMethod==="string"?data.routingMethod:undefined,officialIdentity:identity&&typeof identity.name==="string"&&typeof identity.role==="string"&&typeof identity.institution==="string"&&typeof identity.system==="string"&&typeof identity.motto==="string"?{name:identity.name,role:identity.role,institution:identity.institution,system:identity.system,motto:identity.motto}:null,workflowControls:Array.isArray(data.workflowControls)?data.workflowControls.filter((x:unknown)=>typeof x==="string"):[],workflowConflict:data.workflowConflict===true,
      proposal:proposal&&fingerprint?proposal:null,fingerprint,proposalUnavailable:data.proposalUnavailable===true,sources:Array.isArray(data.sources)?data.sources:[]};
   setItems(prev=>prev.map(item=>item.id===id?{...item,result}:item));
  }catch(err){if(!controller.signal.aborted&&generation.current===current)setItems(prev=>prev.map(item=>item.id===id?{...item,error:aiClientErrorCode(err)}:item));}
  finally{if(generation.current===current){setBusy(false);request.current=null;}}
 }
 async function review(result:Result){
  if(!result.proposal||!result.fingerprint||busy)return;
  const pending:PendingAiProposal={proposal:result.proposal,actorId:result.actorId,modules:result.modules,fingerprint:result.fingerprint,effectiveDate:result.effectiveDate};
  const current=++generation.current;setBusy(true);setError(null);
  const valid=await checkPendingAiProposal(pending);
  if(generation.current!==current)return;
  setBusy(false);
  if(!valid){setError("policyChanged");return;}
  setPendingAiProposal(pending);router.push("/journal-entries/new");
 }
 const stateLabel=(s:string)=>s==="approved_effective"?t.configured:s==="not_configured"?t.missing:s==="too_large"?t.large:s==="authoritative_ledger"?t.ledger:t.withheld;
 return <section aria-label={t.title} dir={language==="EN"?"ltr":"rtl"} lang={language==="EN"?"en":language==="KU"?"ckb":"ar"} className="mx-auto flex min-h-[65vh] max-w-4xl flex-col gap-4 rounded-2xl border border-slate-200 bg-white shadow-sm">
   <header className="flex flex-wrap items-center justify-between gap-3 rounded-t-2xl bg-gradient-to-br from-[#10294b] to-[#173f66] p-5 text-white sm:p-7">
    <div className="flex items-start gap-3"><span aria-hidden="true" className="mt-1 rounded-xl bg-[#e4c66e] p-3 font-bold text-[#10294b]">AI</span><div><h2 className="text-2xl font-bold tracking-wide">{t.title}</h2><p className="text-sm text-blue-100">{t.subtitle}</p><p className="mt-2 text-xs font-medium text-[#e4c66e]">{status.dataMode==="live"?t.liveMode:t.pilot}</p></div></div>
    <button type="button" disabled={busy} onClick={clear} className="min-h-11 rounded-lg border border-white/40 px-4 text-sm text-white disabled:opacity-40">{t.clear}</button>
   </header>
   <div className="space-y-4 px-4 sm:px-7">
    <p className="text-sm text-slate-600">{t.quotaUser} <bdi>{status.capacity.user_requests_hour}</bdi> · {t.quotaShared} <bdi>{status.capacity.shared_requests_day}</bdi>. {t.quotaCaveat}</p>
    <p className="rounded-lg border border-blue-100 bg-blue-50 p-3 text-xs text-slate-700">{t.permissionBoundary}</p>
    <div className="space-y-5" aria-live="polite" aria-label={t.conversation}>
     {!items.length&&<div className="py-7 text-center sm:py-12"><h3 className="text-xl font-semibold text-[#10294b]">{t.welcome}</h3><p className="mx-auto mt-3 max-w-lg text-sm text-slate-600">{t.chatIntro}</p></div>}
     {items.map(item=><div key={item.id} className="space-y-3">
       <div className="ms-auto max-w-[88%] whitespace-pre-wrap break-words rounded-2xl bg-[#10294b] px-4 py-3 text-sm leading-6 text-white">{item.question}</div>
       {item.error?<p role="alert" className="rounded-xl bg-rose-50 p-4 text-sm text-rose-800">{t.errors[item.error]}</p>:item.result?<article className="space-y-3 rounded-xl border border-slate-200 bg-slate-50 p-4 sm:p-5">
         <div className="flex items-center gap-2 text-xs font-semibold text-[#10294b]"><span aria-hidden="true" className="rounded bg-[#e4c66e] px-2 py-1">AI</span>{t.title}</div>
         <p className="whitespace-pre-wrap break-words text-sm leading-7">{item.result.answer.split(/(\*\*[^*\n]+\*\*)/g).map((part,index)=>part.startsWith("**")&&part.endsWith("**")?<strong key={index}>{part.slice(2,-2)}</strong>:part)}</p>
         {item.result.officialIdentity&&<div className="rounded-xl border border-[#d7c285] bg-white p-4"><h4 className="font-semibold text-[#10294b]">{t.identityTitle}</h4><p className="mt-2 font-semibold"><bdi>{item.result.officialIdentity.name}</bdi></p><p className="text-sm text-slate-600">{item.result.officialIdentity.role}</p><p className="mt-2 text-sm">{item.result.officialIdentity.institution} · {item.result.officialIdentity.system}</p><p className="mt-2 text-sm font-medium text-[#8a6b24]">{item.result.officialIdentity.motto}</p></div>}
                {item.result.workflowControls&&item.result.workflowControls.length>0&&<details open={item.result.workflowConflict||undefined} className={item.result.workflowConflict?"rounded-lg border border-amber-300 bg-amber-50 p-3 text-xs":"rounded-lg border border-slate-200 bg-white p-3 text-xs"}><summary className="cursor-pointer font-semibold text-[#10294b]">{t.verifiedControls}</summary><ul className="mt-2 list-disc space-y-1 ps-5">{item.result.workflowControls.map(control=><li key={control}>{control}</li>)}</ul></details>}
         {item.result.sources.length>0&&<p className="text-xs text-slate-500">{t.answerNotice}</p>}
         <details className="rounded-lg bg-white p-3 text-xs">
          <summary className="cursor-pointer font-semibold">{t.sources} ({item.result.effectiveDate})</summary>
          {!item.result.sources.length&&<p>{t.generalSources}</p>}
          {item.result.sources.map(s=><div key={s.module} className="mt-2 border-t pt-2"><strong>{label(s.module,language)}</strong>
            {s.policyAvailability!=="available"||!s.policies.length?<p>{t.noSources}</p>:s.policies.map(p=><p key={p.key+":"+(p.scope??"")+":"+(p.version??"")} className="break-words"><bdi>{p.key}{p.scope?" ("+p.scope+")":""}</bdi> · {stateLabel(p.state)}{p.version?" · "+t.version+" "+p.version:""}{p.effective_from?" · "+p.effective_from:""}</p>)}
            {s.facts.map(f=><p key={f.label}>{localizedFactLabel(f.label,language)}: {f.state==="available"&&typeof f.count==="number"?f.count:t.unavailable}</p>)}
            {s.records?.map((r,index)=><p key={r.reference+":"+r.kind+":"+index}>{status.dataMode==="live"?t.liveRecordReference:t.recordReference}: <bdi>{r.reference}</bdi> · {r.state==="found"?t.recordFound:r.state==="ambiguous"?t.recordAmbiguous:t.unavailable}</p>)}</div>)}
          {item.result.routingMethod&&<p className="mt-2">{t.contextMethod}: {item.result.routingMethod==="model"?t.modelContext:item.result.routingMethod==="identity"?t.generalContext:t.localContext}</p>}
          <p className="mt-2 break-all">{t.request}: <bdi>{item.result.requestId}</bdi></p>
         </details>
         {item.result.proposalUnavailable&&<p className="rounded-lg bg-amber-50 p-3 text-xs">{t.proposalUnavailable}</p>}
         {item.result.proposal&&<div className="rounded-lg border border-amber-300 bg-white p-3">
           <h3 className="font-semibold">{t.proposal}</h3><p className="mt-1 text-xs">{item.result.proposal.entry_date} · {item.result.proposal.currency}</p><p className="break-words text-sm">{item.result.proposal.description}</p>
           <div className="mt-2 overflow-x-auto"><table className="w-full text-start text-xs"><thead><tr><th className="p-1">{language==="AR"?"الحساب":language==="KU"?"هەژمار":"Account"}</th><th className="p-1">{language==="AR"?"مدين":language==="KU"?"قەرزداری":"Debit"}</th><th className="p-1">{language==="AR"?"دائن":language==="KU"?"قەرزدەر":"Credit"}</th></tr></thead><tbody>{item.result.proposal.lines.map((line,i)=><tr key={i} className="border-t"><td className="p-1"><bdi>{line.account_code} · {line.account_name}</bdi></td><td className="p-1" dir="ltr">{line.debit}</td><td className="p-1" dir="ltr">{line.credit}</td></tr>)}</tbody></table></div>
           <p className="my-2 text-xs text-slate-600">{t.proposalNotice}</p><button type="button" disabled={busy} onClick={()=>void review(item.result!)} className="min-h-11 rounded-lg bg-[#10294b] px-3 text-sm text-white disabled:opacity-40">{t.review}</button>
         </div>}
       </article>:<p role="status" className="text-sm text-slate-600">{t.thinking}</p>}
     </div>)}
     <div ref={last} />
    </div>
   </div>
   <form onSubmit={ask} className="mt-auto space-y-3 border-t border-slate-200 px-4 pb-5 pt-4 sm:px-7">
    <label className="flex items-start gap-2 rounded-lg bg-amber-50 p-3 text-xs text-amber-900"><input type="checkbox" required disabled={busy} checked={ack} onChange={e=>setAck(e.target.checked)}/><span>{status.dataMode==="live"?t.liveAck:t.ack}</span></label>
    <label className="block text-sm font-medium sr-only" htmlFor="ai-sib-question">{t.question}</label>
    <div className="flex flex-col gap-2 sm:flex-row sm:items-end">
      <textarea id="ai-sib-question" rows={3} required maxLength={MAX_QUESTION_CHARS} disabled={busy} value={question} onChange={e=>setQuestion(e.target.value)} onKeyDown={e=>{if(e.key==="Enter"&&!e.shiftKey&&!e.nativeEvent.isComposing){e.preventDefault();if(!busy&&ack&&question.trim())e.currentTarget.form?.requestSubmit();}}} placeholder={t.chatPlaceholder} className="w-full min-w-0 rounded-xl border border-slate-300 p-3 text-sm focus:border-[#a48b45] focus:outline-none" />
      <button disabled={!ack||busy||!question.trim()} className="min-h-12 shrink-0 rounded-xl bg-[#10294b] px-5 py-3 text-sm font-semibold text-white disabled:opacity-40">{busy?t.thinking:t.ask}</button>
    </div>
    {error&&<p role="alert" className="rounded-lg bg-rose-50 p-3 text-sm text-rose-800">{error==="policyChanged"?t.policyChanged:t.errors[error]}</p>}
   </form>
 </section>;
}
