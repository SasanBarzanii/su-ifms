"use client";
import { opsError, opsLocale, opsStatus, opsText } from "@/src/lib/operations-copy";
import {useEffect,useState,type FormEvent} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
type Setting={id:string;setting_key:string;version:number;status:string;effective_from:string;effective_to:string|null;created_by:string;approval_reference:string|null;value_text:string|null};
type Rules={lateness:Record<string,unknown>;early_departure:Record<string,unknown>;absence:Record<string,unknown>;leave:Record<string,unknown>;holiday:Record<string,unknown>};
const n=(v:string)=>v.trim()===""?null:Number(v);
const b=(v:string)=>v===""?null:v==="true";
export default function AttendanceCalculationRulesPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canManage=permissions.includes("policy_settings.manage"),canApprove=permissions.includes("policy_settings.approve");
 const [date,setDate]=useState(""),[effectiveFrom,setEffectiveFrom]=useState(""),[effectiveTo,setEffectiveTo]=useState("");
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const key=JSON.stringify([date,revision]);
 const [read,setRead]=useState<{key:string;context:{status:string;reason?:string;version?:number;setting_id?:string;rules?:Rules}|null;settings:Setting[]}|null>(null);
 const [failedKey,setFailedKey]=useState("");
 const ready=read?.key===key;
 const failed=failedKey===key;
 const current=ready?read.context:null,settings=ready?read.settings:[];
 const loadingLabel=language==="KU"?"یاساکان بار دەکرێن…":language==="AR"?"جارٍ تحميل القواعد…":"Loading rules…";
 const reloadLabel=language==="KU"?"دووبارە بار بکەرەوە":language==="AR"?"إعادة التحميل":"Reload";

 const [latenessEnabled,setLatenessEnabled]=useState(""),[grace,setGrace]=useState(""),[lateRound,setLateRound]=useState(""),[lateInterval,setLateInterval]=useState("");
 const [earlyEnabled,setEarlyEnabled]=useState(""),[earlyThreshold,setEarlyThreshold]=useState(""),[earlyRound,setEarlyRound]=useState(""),[earlyInterval,setEarlyInterval]=useState("");
 const [fullDay,setFullDay]=useState(""),[partial,setPartial]=useState(""),[missingPunch,setMissingPunch]=useState("");
 const [leaveUnit,setLeaveUnit]=useState(""),[leaveUnitsPerDay,setLeaveUnitsPerDay]=useState(""),[leaveMethod,setLeaveMethod]=useState("");
 const [holidayExempt,setHolidayExempt]=useState(""),[approvalReference,setApprovalReference]=useState("");
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const w=language==="KU"?{title:"یاساکانی هەژمارکردنی ئامادەبوون",intro:"ڕێکخستنی کاریگەر بە مێژوو بۆ دواکەوتن، دەرچوونی پێشوەخت، نەبوون، مۆڵەت و پشوو. بەهاکان بەتاڵ دەمێنن تا لەلایەن دەسەڵاتدارەوە دیاری و پەسەند بکرێن.",current:"ڕێکخستنی ئێستا",notConfigured:"یاسای پەسەندکراو نییە بۆ ئەم بەروارە.",lateness:"دواکەوتن",enabled:"چالاک",grace:"ماوەی لێبوردن (خولەک)",round:"شێوازی گەڕاندنەوە",interval:"ماوەی گەڕاندنەوە (خولەک)",early:"دەرچوونی پێشوەخت",threshold:"سنووری خولەک",absence:"نەبوون",full:"مەرجی نەبوونی تەواو",partial:"مەرجی نەبوونی بەشێک",missing:"مامەڵە لەگەڵ تۆماری ونبوو",leave:"مۆڵەت",unit:"یەکەی پێوانە",unitsDay:"یەکە بۆ هەر ڕۆژێک",leaveMatch:"شێوازی هاوتاکردنی مۆڵەتی تەواو",holiday:"پشوو",holidayExempt:"پشوو لە نەبوون دەربکە؟",from:"کاریگەرە لە",to:"کاریگەرە تا",draft:"تۆمارکردنی وەشانی پێشنیارکراو",pending:"وەشانە چاوەڕوانەکان",reference:"ژمارە/بەستەری پەسەندکردن",approve:"پەسەندکردن",none:"— دیاری نەکراوە —",create:"دروستکردنی پێشنیار",saved:"پێشنیار تۆمارکرا؛ پەسەندکردنی سەربەخۆ پێویستە.",approved:"یاساکان پەسەند و چالاک کران.",version:"وەشان",status:"دۆخ",empty:"هیچ وەشانێک نییە.",yes:"بەڵێ",no:"نەخێر",roundNone:"بێ گەڕاندنەوە",nearest:"نزیکترین",up:"بەرەو سەرەوە",down:"بەرەو خوارەوە"}:language==="AR"?{title:"قواعد احتساب الحضور",intro:"إعدادات مؤرخة للتأخير والمغادرة المبكرة والغياب والإجازة والعطلات. تبقى القيم فارغة حتى يحددها مستخدم مخول وتعتمد.",current:"الإعداد الحالي",notConfigured:"لا توجد قواعد معتمدة لهذا التاريخ.",lateness:"التأخير",enabled:"مفعّل",grace:"فترة السماح (دقائق)",round:"طريقة التقريب",interval:"فاصل التقريب (دقائق)",early:"المغادرة المبكرة",threshold:"الحد بالدقائق",absence:"الغياب",full:"شرط الغياب الكامل",partial:"شرط الغياب الجزئي",missing:"التعامل مع البصمة المفقودة",leave:"الإجازة",unit:"وحدة القياس",unitsDay:"الوحدات لكل يوم",leaveMatch:"مطابقة الإجازة الكاملة",holiday:"العطلة",holidayExempt:"استثناء العطلة من الغياب؟",from:"ساري من",to:"ساري حتى",draft:"إنشاء نسخة مقترحة",pending:"النسخ المعلقة",reference:"مرجع الاعتماد",approve:"اعتماد",none:"— غير محدد —",create:"إنشاء مسودة",saved:"تم إنشاء المسودة؛ يلزم اعتماد مستقل.",approved:"تم اعتماد القواعد وتفعيلها.",version:"الإصدار",status:"الحالة",empty:"لا توجد إصدارات.",yes:"نعم",no:"لا",roundNone:"بدون تقريب",nearest:"الأقرب",up:"للأعلى",down:"للأسفل"}:{title:"Attendance calculation rules",intro:"Effective-dated controls for lateness, early departure, absence, leave and holidays. Values remain blank until an authorized user sets and approves them.",current:"Current configuration",notConfigured:"No approved rules cover this date.",lateness:"Lateness",enabled:"Enabled",grace:"Grace period (minutes)",round:"Rounding method",interval:"Rounding interval (minutes)",early:"Early departure",threshold:"Threshold (minutes)",absence:"Absence",full:"Full-day absence condition",partial:"Partial-session absence condition",missing:"Missing-punch handling",leave:"Leave",unit:"Measurement unit",unitsDay:"Units per calendar day",leaveMatch:"Full-day leave matching",holiday:"Holiday",holidayExempt:"Exempt approved calendar holidays from absence?",from:"Effective from",to:"Effective to",draft:"Create proposed version",pending:"Pending versions",reference:"Approval reference",approve:"Approve",none:"— Not configured —",create:"Create draft",saved:"Draft created; independent approval is required.",approved:"Rules approved and activated.",version:"Version",status:"Status",empty:"No versions recorded.",yes:"Yes",no:"No",roundNone:"No rounding",nearest:"Nearest",up:"Round up",down:"Round down"};
 useEffect(()=>{
  if(!canView||!date)return;
  const controller=new AbortController();
  void (async()=>{
   try{
    const r=await fetch("/api/attendance/calculation-rules?date="+encodeURIComponent(date),{cache:"no-store",signal:controller.signal}),j=await r.json();
    if(!r.ok||!Array.isArray(j.settings))throw Error();
    if(!controller.signal.aborted&&isCurrent(revision))setRead({key,context:j.context??null,settings:j.settings});
   }catch{if(!controller.signal.aborted&&isCurrent(revision))setFailedKey(key);}
  })();
  return()=>controller.abort();
 },[canView,date,key,revision,isCurrent]);
 useEffect(()=>{const today=new Date();setDate([today.getFullYear(),String(today.getMonth()+1).padStart(2,"0"),String(today.getDate()).padStart(2,"0")].join("-"));},[]);
 async function post(body:Record<string,unknown>,success:string){
  if(busy||(body.action==="approve"&&(!canApprove||!ready||!isCurrent(revision)||!settings.some(row=>row.id===body.setting_id&&row.status==="draft"))))return;
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/calculation-rules",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(body)}),j=await r.json();if(!r.ok)throw Error(j.error||"Unable to save.");setNotice(success);invalidate();}
  catch(e){setError(e instanceof Error?e.message:"Unable to save.");}finally{setBusy(false);}
 }
 function createDraft(e:FormEvent){
  e.preventDefault();
  const rules:Rules={
   lateness:{enabled:b(latenessEnabled),grace_period_minutes:n(grace),rounding_method:lateRound||null,rounding_interval_minutes:n(lateInterval)},
   early_departure:{enabled:b(earlyEnabled),threshold_minutes:n(earlyThreshold),rounding_method:earlyRound||null,rounding_interval_minutes:n(earlyInterval)},
   absence:{full_day_condition:fullDay||null,partial_session_condition:partial||null,missing_punch_action:missingPunch||null},
   leave:{measurement_unit:leaveUnit.trim()||null,units_per_day:n(leaveUnitsPerDay),full_day_match_method:leaveMethod||null},
   holiday:{exempt_when_calendar_entry:b(holidayExempt)}
  };
  void post({action:"create_draft",effective_from:effectiveFrom,effective_to:effectiveTo||null,rules},w.saved);
 }
 const select=(value:string,set:(v:string)=>void,items:{value:string;label:string}[])=> <select value={value} onChange={e=>set(e.target.value)} className="mt-1 w-full rounded border bg-white p-2 text-sm"><option value="">{w.none}</option>{items.map(x=><option key={x.value} value={x.value}>{x.label}</option>)}</select>;
 const field=(label:string,value:string,set:(v:string)=>void,type="number")=><label className="text-xs font-medium text-slate-600">{label}<input type={type} min={type==="number"?"0":undefined} step={type==="number"?"1":undefined} value={value} onChange={e=>set(e.target.value)} className="mt-1 w-full rounded border bg-white p-2 text-sm"/></label>;
 if(!canView)return null;
 const drafts=settings.filter(x=>x.status==="draft"),currentSetting=settings.find(x=>x.status==="active"&&x.id===current?.setting_id);
 return <section className="space-y-4 rounded-xl border bg-white p-4" dir={language==="EN"?"ltr":"rtl"} lang={opsLocale(language)}>
  <div><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="mt-1 text-xs text-slate-600">{w.intro}</p></div>
  {error?<p role="alert" className="text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}{notice?<p role="status" className="text-sm text-emerald-700">{notice}</p>:null}
  <div className="rounded-lg border bg-slate-50 p-3"><div className="flex flex-wrap items-center justify-between gap-2"><h5 className="text-sm font-semibold">{w.current}</h5><label className="text-xs">{w.from}<input type="date" value={date} onChange={e=>{invalidate();setApprovalReference("");setDate(e.target.value);}} className="ms-2 rounded border bg-white p-1.5"/></label></div>
   {!date?null:failed?<><p role="alert" className="mt-2 text-xs text-red-700">{opsError(language,"Unable to load calculation rules.","Unable to complete action.")}</p><button type="button" onClick={invalidate} className="rounded border px-2 py-1 text-xs">{reloadLabel}</button></>:!ready?<p role="status" className="mt-2 text-xs text-slate-600">{loadingLabel}</p>:current?.status==="configured"?<><p className="mt-2 text-xs text-emerald-700">{w.version}: {current.version} · {currentSetting?.effective_from??""}</p><pre className="mt-2 max-h-56 overflow-auto rounded bg-white p-2 text-xs" dir="ltr">{JSON.stringify(current.rules,null,2)}</pre></>:<p className="mt-2 text-xs text-slate-600">{w.notConfigured}</p>}
  </div>
  {canManage?<form onSubmit={createDraft} className="space-y-3 rounded-lg border p-3">
   <h5 className="text-sm font-semibold text-[#10294b]">{w.draft}</h5>
   <div className="grid gap-3 sm:grid-cols-2">{field(w.from,effectiveFrom,setEffectiveFrom,"date")}{field(w.to,effectiveTo,setEffectiveTo,"date")}</div>
   <div className="grid gap-3 sm:grid-cols-2">
    <div className="rounded border p-3"><h6 className="mb-2 text-sm font-semibold">{w.lateness}</h6>{select(latenessEnabled,setLatenessEnabled,[{value:"true",label:w.yes},{value:"false",label:w.no}])}{field(w.grace,grace,setGrace)}{select(lateRound,setLateRound,[{value:"none",label:w.roundNone},{value:"nearest",label:w.nearest},{value:"up",label:w.up},{value:"down",label:w.down}])}{field(w.interval,lateInterval,setLateInterval)}</div>
    <div className="rounded border p-3"><h6 className="mb-2 text-sm font-semibold">{w.early}</h6>{select(earlyEnabled,setEarlyEnabled,[{value:"true",label:w.yes},{value:"false",label:w.no}])}{field(w.threshold,earlyThreshold,setEarlyThreshold)}{select(earlyRound,setEarlyRound,[{value:"none",label:w.roundNone},{value:"nearest",label:w.nearest},{value:"up",label:w.up},{value:"down",label:w.down}])}{field(w.interval,earlyInterval,setEarlyInterval)}</div>
    <div className="rounded border p-3"><h6 className="mb-2 text-sm font-semibold">{w.absence}</h6>{select(fullDay,setFullDay,[{value:"no_valid_sessions",label:opsText(language, "No valid sessions")}])}{select(partial,setPartial,[{value:"one_or_more_required_shifts_missing",label:opsText(language, "One or more required shifts missing")}])}{select(missingPunch,setMissingPunch,[{value:"needs_review",label:opsText(language, "Needs review")},{value:"do_not_classify",label:opsText(language, "Do not classify")}])}</div>
    <div className="rounded border p-3"><h6 className="mb-2 text-sm font-semibold">{w.leave}</h6>{field(w.unit,leaveUnit,setLeaveUnit,"text")}{field(w.unitsDay,leaveUnitsPerDay,setLeaveUnitsPerDay)}{select(leaveMethod,setLeaveMethod,[{value:"equal_units_per_calendar_day",label:opsText(language, "Equal units per calendar day")}])}</div>
    <div className="rounded border p-3 sm:col-span-2"><h6 className="mb-2 text-sm font-semibold">{w.holiday}</h6>{select(holidayExempt,setHolidayExempt,[{value:"true",label:w.yes},{value:"false",label:w.no}])}</div>
   </div>
   <button disabled={busy||!effectiveFrom} className="rounded bg-[#10294b] px-4 py-2 text-sm text-white disabled:opacity-50">{w.create}</button>
  </form>:null}
  {(canApprove||canManage)?<div className="space-y-2"><h5 className="text-sm font-semibold">{w.pending}</h5>{!ready?null:drafts.length?drafts.map(d=><div key={d.id} className="rounded border p-3 text-xs"><div>{w.version} {d.version} · {d.effective_from} – {d.effective_to||"—"} · {w.status}: {opsStatus(language, d.status)}</div>{canApprove?<div className="mt-2 flex flex-wrap gap-2"><input value={approvalReference} onChange={e=>setApprovalReference(e.target.value)} maxLength={300} placeholder={w.reference} className="min-w-0 flex-1 rounded border p-2"/><button disabled={busy||!ready||!approvalReference.trim()} onClick={()=>void post({action:"approve",setting_id:d.id,approval_reference:approvalReference},w.approved)} className="rounded bg-emerald-700 px-3 py-2 text-white">{w.approve}</button></div>:null}</div>):<p className="text-xs text-slate-500">{w.empty}</p>}</div>:null}
 </section>;
}
