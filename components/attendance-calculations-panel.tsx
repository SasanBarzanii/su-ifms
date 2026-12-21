"use client";
import {useCallback,useEffect,useState,type FormEvent} from "react";
type Scope="employee"|"group"|"department"|"employee_rank"|"employee_category"|"university";
type Target={id:string;name:string;employee_number?:string;group_code?:string;unit_code?:string};
type Policy={id:string;scope_type:Scope;employee_id:string|null;group_id:string|null;organisational_unit_id:string|null;selector_value:string|null;rules:Record<string,{enabled:boolean;[key:string]:unknown}>;effective_from:string;effective_to:string|null;policy_note:string|null;created_by:string;status:string;decision?:{decision:string;decision_note:string|null;decided_by:string}|null};
type Run={id:string;employee_id:string;attendance_date:string;version:number;calculation_status:string;operating_mode:string|null;result:Record<string,unknown>;created_by:string;decision?:{decision:string;decision_note:string|null;decided_by:string}|null};
export default function AttendanceCalculationsPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN",canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canPolicy=permissions.includes("attendance.manage_calculation_policies")&&permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canApprovePolicy=permissions.includes("attendance.approve_calculation_policies");
 const canCalculate=permissions.includes("attendance.calculate")&&canView;
 const canReview=permissions.includes("attendance.review_calculations");
 const words={
  EN:{title:"Attendance Calculations",intro:"Apply approved, effective-dated rules to reviewed attendance evidence. Results are separate from Payroll and never post salary or accounting entries.",policies:"Calculation policies",results:"Daily results",scope:"Policy applies to",employee:"Individual employee",group:"Selected group",department:"Department",rank:"Employee rank / position title",category:"Employee category / HR assignment type",university:"University-wide",target:"Target",selector:"Exact HR value",from:"Effective from",to:"Effective to (optional)",note:"Policy note",late:"Late arrival",early:"Early departure",partial:"Partial absence / missed time",full:"Full-day absence",enable:"Enable rule",grace:"Grace minutes",threshold:"Minimum minutes before event",missed:"Minimum missed minutes",save:"Save policy draft",approve:"Approve",reject:"Reject",pending:"Pending",approved:"Approved",rejected:"Rejected",noPolicies:"No calculation policies yet.",runTitle:"Calculate one employee day",run:"Calculate day",date:"Attendance date",employeePick:"Employee",noRuns:"No calculation results yet.",calculated:"Calculated",exempt:"Exempt",needsConfig:"Needs configuration",needsReview:"Needs review",review:"Approve result",rejectResult:"Reject result",events:"Calculated events",reason:"Result explanation",source:"Evidence source",notAbsence:"Missing punches, missing device events or device silence are not automatically treated as absence.",fullStatus:"Full-day absence is only classified from an explicitly approved attendance status.",payroll:"This module records attendance calculations only. It does not calculate salary deductions, change payroll or post journals.",emptyTargets:"No eligible targets available.",required:"Complete the enabled rule thresholds and effective dates.",failed:"The operation could not be completed.",saved:"Saved.",done:"Calculation saved.",scopeHint:"Rank and category values must exactly match the effective HR employee assignment (position title / assignment type)."},
  KU:{title:"ژمێریاری ئامادەبوون",intro:"یاساکانی پەسەندکراو و کاریگەر بەسەر بەڵگەی پشکنراوی ئامادەبووندا جێبەجێ دەکات. ئەنجامەکان لە مووچە جیاوازن و هیچ تۆمارێکی مووچە یان ژمێریاری دروست ناکەن.",policies:"سیاسەتەکانی ژمێریاری",results:"ئەنجامە ڕۆژانەکان",scope:"سیاسەت بۆ",employee:"کارمەندی دیاریکراو",group:"گروپی دیاریکراو",department:"بەش",rank:"پلە / ناونیشانی پیشەیی",category:"پۆلی کارمەند / جۆری دابەشکردنی HR",university:"ئاستی زانکۆ",target:"ئامانج",selector:"بەهای وردی HR",from:"کاریگەر لە",to:"کاریگەر تا (ئارەزوومەندانە)",note:"تێبینی سیاسەت",late:"دواکەوتنی هاتن",early:"زوو چوونەدەرەوە",partial:"نەبوونی بەشێکی کات / کاتی لەدەستچوو",full:"نەبوونی تەواوی ڕۆژ",enable:"چالاککردنی یاسا",grace:"خولەکی لێبووردەیی",threshold:"کەمترین خولەک بۆ تۆمارکردنی ڕووداو",missed:"کەمترین خولەکی کاتی لەدەستچوو",save:"پاشەکەوتکردنی ڕەشنووسی سیاسەت",approve:"پەسەندکردن",reject:"ڕەتکردنەوە",pending:"چاوەڕوان",approved:"پەسەندکراو",rejected:"ڕەتکراوەتەوە",noPolicies:"هێشتا سیاسەتی ژمێریاری نییە.",runTitle:"ژمێریاری ڕۆژی یەک کارمەند",run:"ژمێریاری ڕۆژ",date:"بەرواری ئامادەبوون",employeePick:"کارمەند",noRuns:"هێشتا ئەنجامی ژمێریاری نییە.",calculated:"ژمێردرا",exempt:"بەخشراو",needsConfig:"پێویستی بە ڕێکخستن",needsReview:"پێویستی بە پشکنین",review:"پەسەندکردنی ئەنجام",rejectResult:"ڕەتکردنەوەی ئەنجام",events:"ڕووداوە ژمێریاریکراوەکان",reason:"ڕوونکردنەوەی ئەنجام",source:"سەرچاوەی بەڵگە",notAbsence:"نەبوونی مۆر، نەبوونی ڕووداوی ئامێر یان بێدەنگی ئامێر بە خۆکارانە نەبوونی کارمەند نییە.",fullStatus:"نەبوونی تەواوی ڕۆژ تەنها لە دۆخی ئامادەبوونی پەسەندکراوی ڕوونەوە دەستنیشان دەکرێت.",payroll:"ئەم بەشە تەنها ژمێریاری ئامادەبوون تۆمار دەکات؛ داشکاندنی مووچە یان تۆماری ژمێریاری دروست ناکات.",emptyTargets:"ئامانجی گونجاو نییە.",required:"بەهاکانی یاسای چالاک و ماوەی کاریگەر تەواو بکە.",failed:"تەواوکردنی کردارەکە سەرکەوتوو نەبوو.",saved:"پاشەکەوت کرا.",done:"ژمێریاری پاشەکەوت کرا.",scopeHint:"بەهای پلە و پۆل دەبێت بە تەواوی لەگەڵ دابەشکردنی کاریگەری HR (ناونیشانی پیشەیی / جۆری دابەشکردن) بگونجێت."},
  AR:{title:"حسابات الحضور",intro:"تطبق القواعد المعتمدة والمؤرخة على أدلة الحضور التي تمت مراجعتها. النتائج منفصلة عن الرواتب ولا تنشئ قيود رواتب أو قيوداً محاسبية.",policies:"سياسات الحساب",results:"النتائج اليومية",scope:"نطاق السياسة",employee:"موظف محدد",group:"مجموعة محددة",department:"قسم",rank:"رتبة الموظف / المسمى الوظيفي",category:"فئة الموظف / نوع تكليف الموارد البشرية",university:"على مستوى الجامعة",target:"الهدف",selector:"قيمة الموارد البشرية المطابقة",from:"ساري من",to:"ساري حتى (اختياري)",note:"ملاحظة السياسة",late:"التأخر في الحضور",early:"المغادرة المبكرة",partial:"الغياب الجزئي / الوقت المفقود",full:"الغياب ليوم كامل",enable:"تفعيل القاعدة",grace:"دقائق السماح",threshold:"الحد الأدنى للدقائق لاحتساب الحدث",missed:"الحد الأدنى لدقائق الوقت المفقود",save:"حفظ مسودة السياسة",approve:"موافقة",reject:"رفض",pending:"قيد الانتظار",approved:"معتمد",rejected:"مرفوض",noPolicies:"لا توجد سياسات حساب بعد.",runTitle:"حساب يوم موظف واحد",run:"حساب اليوم",date:"تاريخ الحضور",employeePick:"الموظف",noRuns:"لا توجد نتائج حساب بعد.",calculated:"تم الحساب",exempt:"مستثنى",needsConfig:"يتطلب الإعداد",needsReview:"يتطلب المراجعة",review:"اعتماد النتيجة",rejectResult:"رفض النتيجة",events:"الأحداث المحسوبة",reason:"تفسير النتيجة",source:"مصدر الدليل",notAbsence:"لا تُعامل البصمات المفقودة أو أحداث الجهاز المفقودة أو صمت الجهاز تلقائياً كغياب.",fullStatus:"لا يُصنف الغياب ليوم كامل إلا من خلال حالة حضور معتمدة وصريحة.",payroll:"يسجل هذا الجزء حسابات الحضور فقط. ولا يحسب استقطاعات الرواتب أو يغير الرواتب أو يرحل قيوداً.",emptyTargets:"لا توجد أهداف مؤهلة.",required:"أكمل حدود القواعد المفعلة وفترة سريان السياسة.",failed:"تعذر إكمال العملية.",saved:"تم الحفظ.",done:"تم حفظ الحساب.",scopeHint:"يجب أن تطابق قيم الرتبة والفئة تكليف الموارد البشرية الفعلي (المسمى الوظيفي / نوع التكليف) تماماً."}
 } as const;
 const t=words[language];
 const [policies,setPolicies]=useState<Policy[]>([]),[runs,setRuns]=useState<Run[]>([]);
 const [employees,setEmployees]=useState<Target[]>([]),[groups,setGroups]=useState<Target[]>([]),[departments,setDepartments]=useState<Target[]>([]);
 const [scope,setScope]=useState<Scope>("university"),[target,setTarget]=useState(""),[selector,setSelector]=useState("");
 const [from,setFrom]=useState(""),[to,setTo]=useState(""),[note,setNote]=useState("");
 const [late,setLate]=useState(false),[early,setEarly]=useState(false),[partial,setPartial]=useState(false),[full,setFull]=useState(false);
 const [lateGrace,setLateGrace]=useState(""),[lateMin,setLateMin]=useState(""),[earlyGrace,setEarlyGrace]=useState(""),[earlyMin,setEarlyMin]=useState(""),[partialMin,setPartialMin]=useState("");
 const [runEmployee,setRunEmployee]=useState(""),[runDate,setRunDate]=useState("");
 const [busy,setBusy]=useState(false),[loading,setLoading]=useState(true),[message,setMessage]=useState(""),[error,setError]=useState("");
 const load=useCallback(async()=>{
  setLoading(true);setError("");
  try{
   const [p,r]=await Promise.all([fetch("/api/attendance/calculation-policies",{cache:"no-store"}),fetch("/api/attendance/calculations",{cache:"no-store"})]);
   const [pj,rj]=await Promise.all([p.json(),r.json()]);
   if(!p.ok||!r.ok)throw new Error(pj.error||rj.error||t.failed);
   setPolicies(pj.policies??[]);setRuns(rj.runs??[]);
   if(canPolicy||canCalculate){
    const o=await fetch("/api/attendance/calculation-policy-options",{cache:"no-store"}),oj=await o.json();if(!o.ok)throw new Error(oj.error||t.failed);
    setEmployees(oj.employees??[]);setGroups(oj.groups??[]);setDepartments(oj.departments??[]);
   }
  }catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setLoading(false);}
 },[canPolicy,canCalculate,t.failed]);
 useEffect(()=>{void load();},[load]);
 const scopeOptions:[Scope,string][]=[["employee",t.employee],["group",t.group],["department",t.department],["employee_rank",t.rank],["employee_category",t.category],["university",t.university]];
 const post=async(url:string,body:Record<string,unknown>,success:string)=>{
  setBusy(true);setError("");setMessage("");
  try{const r=await fetch(url,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),j=await r.json();if(!r.ok)throw new Error(j.error||t.failed);setMessage(success);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 };
 const savePolicy=(e:FormEvent)=>{
  e.preventDefault();
  if(!from||(to&&to<from)||(scope==="employee"||scope==="group"||scope==="department")&&!target||(["employee_rank","employee_category"].includes(scope)&&!selector.trim())||
   late&&(!lateGrace.trim()||!lateMin.trim())||early&&(!earlyGrace.trim()||!earlyMin.trim())||partial&&!partialMin.trim()){setError(t.required);return;}
  const rules={
   late_arrival:{enabled:late,...(late?{grace_minutes:Number(lateGrace),minimum_minutes:Number(lateMin)}:{})},
   early_departure:{enabled:early,...(early?{grace_minutes:Number(earlyGrace),minimum_minutes:Number(earlyMin)}:{})},
   partial_absence:{enabled:partial,...(partial?{minimum_missed_minutes:Number(partialMin)}:{})},
   full_day_absence:{enabled:full,...(full?{source:"approved_status"}:{})}
  };
  void post("/api/attendance/calculation-policies",{scope_type:scope,employee_id:scope==="employee"?target:null,group_id:scope==="group"?target:null,organisational_unit_id:scope==="department"?target:null,selector_value:["employee_rank","employee_category"].includes(scope)?selector.trim():null,effective_from:from,effective_to:to||null,policy_note:note||null,rules},t.saved);
 };
 const decision=(id:string,approved:boolean)=>void post("/api/attendance/calculation-policy-decisions",{policy_id:id,decision:approved?"approved":"rejected"},t.saved);
 const calculate=(e:React.FormEvent)=>{e.preventDefault();if(!runEmployee||!runDate){setError(t.required);return;}void post("/api/attendance/calculations",{employee_id:runEmployee,attendance_date:runDate},t.done);};
 const review=(id:string,approved:boolean)=>void post("/api/attendance/calculation-run-decisions",{run_id:id,decision:approved?"approved":"rejected"},t.saved);
 const targetList=scope==="employee"?employees:scope==="group"?groups:departments;
 const statusLabel=(s:string)=>s==="calculated"?t.calculated:s==="exempt"?t.exempt:s==="needs_configuration"?t.needsConfig:t.needsReview;
 const eventLabel=(e:Record<string,unknown>)=>String(e.event_type??"");
 return <section dir={rtl?"rtl":"ltr"} className="space-y-5 rounded-2xl border bg-white p-4 sm:p-6">
  <header><h3 className="text-xl font-bold text-[#10294b]">{t.title}</h3><p className="mt-1 text-sm text-slate-600">{t.intro}</p></header>
  {error?<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</p>:null}
  {message?<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{message}</p>:null}
  {canPolicy?<div className="space-y-4 rounded-xl border p-4">
   <h4 className="font-semibold text-[#10294b]">{t.policies}</h4>
   <form onSubmit={savePolicy} className="space-y-3">
    <div className="grid gap-3 sm:grid-cols-2">
     <label className="text-sm">{t.scope}<select value={scope} onChange={e=>{setScope(e.target.value as Scope);setTarget("");setSelector("");}} className="mt-1 w-full rounded-lg border p-2">{scopeOptions.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></label>
     {["employee","group","department"].includes(scope)?<label className="text-sm">{t.target}<select required value={target} onChange={e=>setTarget(e.target.value)} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.target}</option>{targetList.map(x=><option key={x.id} value={x.id}>{x.employee_number?x.employee_number+" · ":""}{x.name}</option>)}</select></label>:null}
     {["employee_rank","employee_category"].includes(scope)?<label className="text-sm">{t.selector}<input required value={selector} onChange={e=>setSelector(e.target.value)} maxLength={200} className="mt-1 w-full rounded-lg border p-2"/></label>:null}
     <label className="text-sm">{t.from}<input type="date" required value={from} onChange={e=>setFrom(e.target.value)} className="mt-1 w-full rounded-lg border p-2"/></label>
     <label className="text-sm">{t.to}<input type="date" min={from||undefined} value={to} onChange={e=>setTo(e.target.value)} className="mt-1 w-full rounded-lg border p-2"/></label>
    </div>
    <p className="text-xs text-slate-500">{t.scopeHint}</p>
    <div className="grid gap-3 sm:grid-cols-2">
     <Rule title={t.late} enabled={late} onEnabled={setLate} fields={[{label:t.grace,value:lateGrace,set:setLateGrace},{label:t.threshold,value:lateMin,set:setLateMin}]}/>
     <Rule title={t.early} enabled={early} onEnabled={setEarly} fields={[{label:t.grace,value:earlyGrace,set:setEarlyGrace},{label:t.threshold,value:earlyMin,set:setEarlyMin}]}/>
     <Rule title={t.partial} enabled={partial} onEnabled={setPartial} fields={[{label:t.missed,value:partialMin,set:setPartialMin}]}/>
     <div className="rounded-lg border p-3"><label className="flex items-center gap-2 text-sm font-medium"><input type="checkbox" checked={full} onChange={e=>setFull(e.target.checked)}/>{t.full}</label><p className="mt-2 text-xs text-slate-500">{t.fullStatus}</p></div>
    </div>
    <label className="block text-sm">{t.note}<input value={note} onChange={e=>setNote(e.target.value)} maxLength={2000} className="mt-1 w-full rounded-lg border p-2"/></label>
    <button disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.save}</button>
   </form>
   <div className="space-y-2">{policies.length?policies.map(p=><article key={p.id} className="rounded-lg border p-3 text-sm">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{scopeOptions.find(x=>x[0]===p.scope_type)?.[1]??p.scope_type} · {p.selector_value??p.employee_id??p.group_id??p.organisational_unit_id??t.university}</strong><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{p.status}</span></div>
    <p className="mt-1 text-xs text-slate-500">{p.effective_from} — {p.effective_to??"∞"}</p>
    <pre className="mt-2 overflow-x-auto rounded bg-slate-50 p-2 text-xs">{JSON.stringify(p.rules,null,2)}</pre>
    {p.status==="pending"&&canApprovePolicy?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>decision(p.id,true)} className="rounded border px-3 py-1">{t.approve}</button><button disabled={busy} onClick={()=>decision(p.id,false)} className="rounded border px-3 py-1">{t.reject}</button></div>:null}
   </article>):<p className="text-sm text-slate-500">{t.noPolicies}</p>}</div>
  </div>:null}
  {canCalculate?<div className="rounded-xl border p-4">
   <h4 className="font-semibold text-[#10294b]">{t.runTitle}</h4>
   <form onSubmit={calculate} className="mt-3 grid gap-3 sm:grid-cols-3">
    <label className="text-sm">{t.employeePick}<select required value={runEmployee} onChange={e=>setRunEmployee(e.target.value)} className="mt-1 w-full rounded-lg border p-2"><option value="">{t.employeePick}</option>{employees.map(x=><option key={x.id} value={x.id}>{x.employee_number} · {x.name}</option>)}</select></label>
    <label className="text-sm">{t.date}<input type="date" required value={runDate} onChange={e=>setRunDate(e.target.value)} className="mt-1 w-full rounded-lg border p-2"/></label>
    <div className="flex items-end"><button disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.run}</button></div>
   </form>
  </div>:null}
  {canView?<div className="space-y-3"><h4 className="font-semibold text-[#10294b]">{t.results}</h4>
   {runs.length?runs.map(r=><article key={r.id} className="rounded-xl border p-3 text-sm">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{employees.find(e=>e.id===r.employee_id)?.name??r.employee_id} · {r.attendance_date} · v{r.version}</strong><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{statusLabel(r.calculation_status)}</span></div>
    <p className="mt-1 text-xs text-slate-500">{r.operating_mode??"—"}</p>
    {typeof r.result.reason==="string"?<p className="mt-2">{t.reason}: {r.result.reason}</p>:null}
    {Array.isArray(r.result.events)&&r.result.events.length?<ul className="mt-2 list-disc space-y-1 ps-5">{(r.result.events as Record<string,unknown>[]).map((ev,i)=><li key={i}>{eventLabel(ev)} · {typeof ev.minutes==="number"?ev.minutes+" min":""}</li>)}</ul>:null}
    {r.decision?<p className="mt-2 text-xs">{r.decision.decision}</p>:null}
    {!r.decision&&r.calculation_status==="calculated"&&canReview?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>review(r.id,true)} className="rounded border px-3 py-1">{t.review}</button><button disabled={busy} onClick={()=>review(r.id,false)} className="rounded border px-3 py-1">{t.rejectResult}</button></div>:null}
   </article>):<p className="text-sm text-slate-500">{t.noRuns}</p>}
  </div>:null}
  <div className="space-y-1 rounded-lg bg-slate-50 p-3 text-xs text-slate-600"><p>{t.notAbsence}</p><p>{t.payroll}</p></div>
  {loading?<p className="text-sm text-slate-500">Loading…</p>:null}
 </section>;
}
function Rule({title,enabled,onEnabled,fields}:{title:string;enabled:boolean;onEnabled:(v:boolean)=>void;fields:{label:string;value:string;set:(v:string)=>void}[]}){
 return <div className="rounded-lg border p-3"><label className="flex items-center gap-2 text-sm font-medium"><input type="checkbox" checked={enabled} onChange={e=>onEnabled(e.target.checked)}/>{title}</label>{enabled?<div className="mt-3 grid gap-2 sm:grid-cols-2">{fields.map(f=><label key={f.label} className="text-xs text-slate-600">{f.label}<input type="number" min="0" step="1" required value={f.value} onChange={e=>f.set(e.target.value)} className="mt-1 w-full rounded-lg border p-2 text-sm"/></label>)}</div>:null}</div>;
}
