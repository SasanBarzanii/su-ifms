"use client";

import { useEffect,useRef,useState,type FormEvent } from "react";
import { usePathname,useRouter } from "next/navigation";
import { useBrandLanguage } from "@/components/brand-experience";
import { moduleLabel } from "@/src/lib/workspace-navigation";
import { AI_MODULES,type AiModuleId,type AiLanguage } from "@/src/lib/ai-sib/catalog";
import { aiCopy } from "@/src/lib/ai-sib/copy";
import { containsObviousSensitiveText,parseJournalProposal,readCapacity,MAX_QUESTION_CHARS,type AiCapacity,type AiTurn,type JournalProposal } from "@/src/lib/ai-sib/contract";
import { checkPendingAiProposal,setPendingAiProposal,type PendingAiProposal } from "@/src/lib/ai-sib/pending-proposal";

type Source={module:AiModuleId;policyAvailability:string;policies:{key:string;state:string;version?:number;effective_from?:string;effective_to?:string|null}[];facts:{label:string;state:string;count?:number}[]};
type Result={answer:string;requestId:string;model:string;effectiveDate:string;actorId:string;proposal:JournalProposal|null;fingerprint:string|null;proposalUnavailable:boolean;sources:Source[];modules:AiModuleId[]};
const today=()=>new Date().toISOString().slice(0,10);
function label(id:AiModuleId,language:AiLanguage){
  const extra={budget:{EN:"Budget Management",KU:"بەڕێوەبردنی بودجە",AR:"إدارة الموازنة"},assets:{EN:"Fixed Assets",KU:"سامانە جێگیرەکان",AR:"الأصول الثابتة"},currencies:{EN:"Currencies & Exchange Rates",KU:"دراو و نرخی ئاڵوگۆڕ",AR:"العملات وأسعار الصرف"}} as const;
  if(id in extra)return extra[id as keyof typeof extra][language];
  const m=AI_MODULES.find(m=>m.id===id);
  return m?moduleLabel(m.name,language):id;
}
const allowedPath=(path:string)=>path==="/"||path.startsWith("/journal-entries")||path.startsWith("/chart-of-accounts");
export default function AiSibLauncher({configured}:{configured:boolean}){
  const path=usePathname(),router=useRouter(),language=useBrandLanguage(),t=aiCopy[language];
  const [status,setStatus]=useState<{path:string;enabled:boolean;modules:AiModuleId[];actorId?:string;model?:string;capacity?:AiCapacity|null}|null>(null);
  const [open,setOpen]=useState(false),[modules,setModules]=useState<AiModuleId[]>([]),[date,setDate]=useState(today),[question,setQuestion]=useState(""),[ack,setAck]=useState(false);
  const [busy,setBusy]=useState(false),[error,setError]=useState(""),[history,setHistory]=useState<AiTurn[]>([]),[result,setResult]=useState<Result|null>(null);
  const request=useRef<AbortController|null>(null);
  const generation=useRef(0);
  useEffect(()=>{
    if(!configured||!allowedPath(path))return;
    const controller=new AbortController();
    void fetch("/api/ai-sib",{cache:"no-store",signal:controller.signal}).then(async response=>{
      const data=await response.json();if(!response.ok||controller.signal.aborted)return;
      const allowed=Array.isArray(data.modules)?AI_MODULES.filter(m=>data.modules.includes(m.id)).map(m=>m.id):[];
      setStatus({path,enabled:data.enabled===true&&allowed.length>0,modules:allowed,actorId:data.actorId,model:data.model,capacity:readCapacity(data.capacity)});
      setModules(allowed.includes(path.startsWith("/journal-entries")?"journals":path.startsWith("/chart-of-accounts")?"accounts":"dashboard")?[path.startsWith("/journal-entries")?"journals":path.startsWith("/chart-of-accounts")?"accounts":"dashboard"]:[...allowed.slice(0,1)]);
      setResult(null);setHistory([]);setQuestion("");setError("");setAck(false);setOpen(false);setBusy(false);
    }).catch(()=>{if(!controller.signal.aborted)setStatus({path,enabled:false,modules:[]});});
    return ()=>{controller.abort();request.current?.abort();};
  },[configured,path]);
  function close(){generation.current++;request.current?.abort();request.current=null;setBusy(false);setOpen(false);setResult(null);setHistory([]);setQuestion("");setError("");setAck(false);}
  useEffect(()=>{
    if(!open)return;
    function key(e:KeyboardEvent){if(e.key==="Escape"){generation.current++;request.current?.abort();request.current=null;setBusy(false);setOpen(false);setResult(null);setHistory([]);setQuestion("");setError("");setAck(false);}}
    window.addEventListener("keydown",key);return()=>window.removeEventListener("keydown",key);
  },[open]);
  function toggle(id:AiModuleId){
    setModules(v=>v.includes(id)?v.filter(x=>x!==id):v.length<3?[...v,id]:v);
    setResult(null);setHistory([]);setError("");
  }
  async function ask(e:FormEvent){
    e.preventDefault();
    if(busy||!question.trim()||!ack||modules.length<1||modules.length>3||!date||!status?.actorId)return;
    if(containsObviousSensitiveText(question)){setError(t.errors.invalid_request);return;}
    const current=++generation.current, controller=new AbortController();
    request.current?.abort();request.current=controller;setBusy(true);setError("");setResult(null);
    const submitted=question.trim(),picked=[...modules];
    try {
      const r=await fetch("/api/ai-sib",{method:"POST",headers:{"Content-Type":"application/json"},cache:"no-store",signal:controller.signal,
        body:JSON.stringify({question:submitted,modules:picked,effectiveDate:date,language,syntheticAcknowledgement:true,history:history.slice(-4).map(h=>({...h,text:h.text.slice(0,1200)}))})});
      const data=await r.json();
      if(generation.current!==current||controller.signal.aborted)return;
      if(!r.ok)throw Error(t.errors[data.error as keyof typeof t.errors]??t.errors.unavailable);
      if(typeof data.answer!=="string"||data.actorId!==status.actorId)throw Error(t.errors.invalid_response);
      const proposal=parseJournalProposal(data.journalProposal);
      const fingerprint=typeof data.proposalFingerprint==="string"&&/^[a-f0-9]{64}$/.test(data.proposalFingerprint)?data.proposalFingerprint:null;
      setResult({answer:data.answer,requestId:data.requestId,model:data.model,effectiveDate:data.effectiveDate,actorId:data.actorId,
        proposal:proposal&&fingerprint?proposal:null,fingerprint,proposalUnavailable:data.proposalUnavailable===true,
        sources:Array.isArray(data.sources)?data.sources:[],modules:picked});
      setHistory(prev=>[...prev,{role:"user" as const,text:submitted},{role:"assistant" as const,text:data.answer}].slice(-4));setQuestion("");
    }catch(err){if(!controller.signal.aborted&&generation.current===current)setError(err instanceof Error?err.message:t.errors.unavailable);}
    finally{if(generation.current===current){setBusy(false);request.current=null;}}
  }

  async function review(){
    if(!result||!result.proposal||!result.fingerprint||busy)return;
    const p:PendingAiProposal={proposal:result.proposal,actorId:result.actorId,modules:result.modules,fingerprint:result.fingerprint,effectiveDate:result.effectiveDate};
    const current=++generation.current;setBusy(true);setError("");
    const valid=await checkPendingAiProposal(p);
    if(generation.current!==current)return;
    setBusy(false);
    if(!valid){setError(t.policyChanged);return;}
    setPendingAiProposal(p);close();router.push("/journal-entries/new");
  }

  if(!configured||!allowedPath(path)||status?.path!==path||!status.enabled)return null;
  const stateLabel=(state:string)=>state==="approved_effective"?t.configured:state==="not_configured"?t.missing:state==="too_large"?t.large:state==="authoritative_ledger"?t.ledger:t.withheld;
  return <div dir={language==="EN"?"ltr":"rtl"} lang={language==="EN"?"en":language==="KU"?"ckb":"ar"} className="fixed z-[45] bottom-4 end-4">
    {!open?<button type="button" aria-label={t.open} onClick={()=>setOpen(true)} className="flex min-h-12 items-center gap-2 rounded-full border border-[#c4a757] bg-[#10294b] px-5 py-3 text-sm font-semibold text-white shadow-xl"><span aria-hidden="true" className="rounded-full bg-[#e4c66e] px-2 text-[#10294b]">AI</span>{t.title}</button>:
    <section role="dialog" aria-label={t.title} className="flex max-h-[85dvh] w-[min(95vw,37rem)] flex-col overflow-hidden rounded-2xl border border-slate-200 bg-white text-slate-900 shadow-2xl">
      <header className="flex shrink-0 items-start justify-between gap-3 bg-[#10294b] p-4 text-white">
        <div><h2 className="text-xl font-bold tracking-wide">{t.title}</h2><p className="text-xs text-blue-100">{t.subtitle}</p><p className="mt-1 text-xs font-medium text-[#e4c66e]">{t.pilot} · {status.model}</p></div>
        <button type="button" aria-label={t.close} onClick={close} className="rounded-lg border border-blue-100/40 px-3 py-2 text-lg" >×</button>
      </header>
      <div className="space-y-4 overflow-y-auto p-4">
        <p className="text-sm text-slate-600">{t.intro}</p>
        {status.capacity&&<p className="rounded-lg bg-slate-50 p-3 text-xs text-slate-600">{t.quotaUser} <bdi>{status.capacity.user_requests_hour}</bdi> · {t.quotaShared} <bdi>{status.capacity.shared_requests_day}</bdi>. {t.quotaCaveat}</p>}
        <form onSubmit={ask} className="space-y-3">
          <fieldset disabled={busy} className="rounded-lg border border-slate-200 p-3">
            <legend className="px-1 text-sm font-semibold">{t.modules}</legend>
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">{status.modules.map(id=>
              <label key={id} className="flex items-start gap-2 text-sm"><input type="checkbox" checked={modules.includes(id)} disabled={!modules.includes(id)&&modules.length>=3} onChange={()=>toggle(id)}/><span>{label(id,language)}</span></label>)}</div>
            <p className="mt-2 text-xs text-slate-500">{t.moduleLimit}</p>
          </fieldset>
          <label className="block text-sm font-medium">{t.date}<input required type="date" disabled={busy} value={date} onChange={e=>{setDate(e.target.value);setResult(null);setHistory([]);setError("");}} className="mt-1 block w-full rounded-lg border border-slate-300 p-2" /></label>
          <label className="block text-sm font-medium">{t.question}<textarea rows={3} required disabled={busy} maxLength={MAX_QUESTION_CHARS} value={question} onChange={e=>setQuestion(e.target.value)} placeholder={t.placeholder} className="mt-1 block w-full rounded-lg border border-slate-300 p-3" /></label>
          <label className="flex items-start gap-2 rounded-lg bg-amber-50 p-3 text-xs text-amber-900"><input type="checkbox" required disabled={busy} checked={ack} onChange={e=>setAck(e.target.checked)}/><span>{t.ack}</span></label>
          <div className="flex flex-wrap gap-2"><button disabled={!ack||busy||!question.trim()||!date||!modules.length} className="min-h-11 rounded-lg bg-[#10294b] px-4 text-sm font-semibold text-white disabled:opacity-40">{busy?t.thinking:t.ask}</button>
          <button type="button" disabled={busy} onClick={()=>{setHistory([]);setResult(null);setQuestion("");setError("");}} className="min-h-11 rounded-lg border px-3 text-sm">{t.clear}</button></div>
        </form>
        {error&&<p role="alert" className="rounded-lg bg-rose-50 p-3 text-sm text-rose-800">{error}</p>}
        {busy&&<p role="status" className="text-sm font-medium text-slate-600">{t.thinking}</p>}
        {result&&<article aria-live="polite" className="space-y-3 rounded-xl border border-slate-200 bg-slate-50 p-3">
          <p className="whitespace-pre-wrap break-words text-sm leading-6">{result.answer}</p>
          <p className="text-xs text-slate-500">{t.answerNotice}</p>
          <details className="rounded-lg bg-white p-2 text-xs">
            <summary className="cursor-pointer font-semibold">{t.sources} ({result.effectiveDate})</summary>
            {result.sources.map(s=><div key={s.module} className="mt-2 border-t pt-2"><strong>{label(s.module,language)}</strong>
              {s.policyAvailability!=="available"||!s.policies.length?<p>{t.noSources}</p>:s.policies.map(p=><p key={p.key} className="break-words"><bdi>{p.key}</bdi> · {stateLabel(p.state)}{p.version? " · "+t.version+" "+p.version:""}{p.effective_from? " · "+p.effective_from:""}</p>)}
              {s.facts.map(f=><p key={f.label}><bdi>{f.label}</bdi>: {f.state==="available"&&typeof f.count==="number"?f.count:t.unavailable}</p>)}</div>)}
            <p className="mt-2 break-all">{t.request}: <bdi>{result.requestId}</bdi></p>
          </details>
          {result.proposalUnavailable&&<p className="rounded-lg bg-amber-50 p-2 text-xs">{t.proposalUnavailable}</p>}
          {result.proposal&&<div className="rounded-lg border border-amber-300 bg-white p-3">
            <h3 className="font-semibold">{t.proposal}</h3>
            <p className="mt-1 text-xs">{result.proposal.entry_date} · {result.proposal.currency}</p><p className="break-words text-sm">{result.proposal.description}</p>
            <div className="mt-2 overflow-x-auto"><table className="w-full text-start text-xs"><thead><tr><th className="p-1">{language==="AR"?"الحساب":language==="KU"?"هەژمار":"Account"}</th><th className="p-1">{language==="AR"?"مدين":language==="KU"?"قەرزداری":"Debit"}</th><th className="p-1">{language==="AR"?"دائن":language==="KU"?"قەرزدەر":"Credit"}</th></tr></thead><tbody>{result.proposal.lines.map((l,i)=><tr key={i} className="border-t"><td className="p-1"><bdi>{l.account_code} · {l.account_name}</bdi></td><td className="p-1" dir="ltr">{l.debit}</td><td className="p-1" dir="ltr">{l.credit}</td></tr>)}</tbody></table></div>
            <p className="my-2 text-xs text-slate-600">{t.proposalNotice}</p><button type="button" disabled={busy} onClick={review} className="min-h-11 rounded-lg bg-[#10294b] px-3 text-sm text-white disabled:opacity-40">{t.review}</button>
          </div>}
        </article>}
      </div>
    </section>}
  </div>;
}
