"use client";
import { attendanceTimestamp } from "@/src/lib/attendance-display";

import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { attendanceCalculationReason } from "@/src/lib/attendance-calculation-copy";
import { opsError, opsLocale, opsStatus, opsText } from "@/src/lib/operations-copy";
import {useEffect,useState,type FormEvent} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
type EventOption={id:string;occurred_at:string;event_kind:string;device_code:string};
type Run={id:string;employee_id:string;attendance_date:string;source_mode:string;schedule_assignment_scope:string|null;classification:string;metrics:Record<string,unknown>;reason:string|null;evidence_complete:boolean;decision:{decision:string;decision_note:string|null}|null;employee?:{employee_number:string;full_name:string;full_name_ku?:string;full_name_ar?:string}|null};
export default function AttendanceCalculationPreviewPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const canView=permissions.includes("attendance.view")&&permissions.includes("attendance.calculate")&&permissions.includes("hr.view");
 const canConfirm=permissions.includes("attendance.confirm_evidence"),canApprove=permissions.includes("attendance.approve_calculations");
 const [historyResponse,setHistoryResponse]=useState<{key:string;rows:Run[];more:boolean}|null>(null);
 const [eventResponse,setEventResponse]=useState<{key:string;rows:EventOption[]}|null>(null);
 const [employee,setEmployee]=useState(""),[date,setDate]=useState(""),[source,setSource]=useState(""),[selected,setSelected]=useState<string[]>([]),[evidence,setEvidence]=useState(false),[decisionNote,setDecisionNote]=useState("");
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const w=language==="KU"?{title:"پێشبینینی هەژمارکردنی ئامادەبوون",employee:"کارمەند",date:"بەرواری ئامادەبوون",source:"سەرچاوە",manual:"دەستی",biometric:"بایۆمەتری",sessions:"کۆمەڵەی دانیشتنەکان (JSON)",manualEvidence:"شێوازی دەستی تەنها تۆماری پەسەندکراوی تۆماری ئامادەبوون بەکاردەهێنێت. سەرەتا تۆمارەکە لە تۆماری ئامادەبوون دروست بکە و پەسەندی بکە.",evidence:"تەواوی بەڵگەکان پشتڕاست کراونەتەوە",events:"ڕووداوە بایۆمەترییە پەسەندکراوەکان",calculate:"هەژمارکردن",history:"مێژووی هەژمارکردن",classification:"پۆلێنکردن",status:"دۆخ",reason:"هۆکار",decision:"بڕیار",approve:"پەسەند",reject:"ڕەتکردنەوە",pending:"چاوەڕوان",empty:"هیچ هەژمارێک نییە",noEvents:"هیچ ڕووداوێکی پەسەندکراو بۆ ئەم بەروارە نییە.",saved:"ئەنجامی هەژمارکردن تۆمارکرا.",approved:"بڕیار تۆمارکرا.",on_time:"لە کاتی خۆی",late:"دواکەوتن",early_departure:"دەرچوونی پێشوەخت",late_and_early_departure:"دواکەوتن و دەرچوونی پێشوەخت",partial_absence:"نەبوونی بەشێک",full_day_absence:"نەبوونی تەواو",holiday_exempt:"پشووی پەسەندکراو",approved_leave_exempt:"مۆڵەتی پەسەندکراو",non_working_day:"ڕۆژی پشوودار",not_assigned:"خشتە دیاری نەکراوە",ambiguous_schedule:"خشتە ناڕوونە",mode_not_configured:"شێوازی کار ڕێکنەخراوە",mode_mismatch:"شێوازی کار ناگونجێت",rules_not_configured:"یاساکان ڕێکنەخراون",needs_review:"پێویستی بە پێداچوونەوەیە",needs_configuration:"پێویستی بە ڕێکخستنە",ambiguous_calendar:"ساڵنامە ناڕوونە",partial_leave_requires_review:"مۆڵەتی بەشێک پێویستی بە پێداچوونەوەیە"}:language==="AR"?{title:"معاينة احتساب الحضور",employee:"الموظف",date:"تاريخ الحضور",source:"المصدر",manual:"يدوي",biometric:"بيومتري",sessions:"جلسات الحضور (JSON)",manualEvidence:"يستخدم الوضع اليدوي سجل الحضور المعتمد فقط. أنشئ سجل الحضور واعتمده أولاً في سجل الحضور.",evidence:"تم تأكيد اكتمال الأدلة",events:"أحداث بيومترية معتمدة",calculate:"احتساب",history:"سجل الاحتساب",classification:"التصنيف",status:"الحالة",reason:"السبب",decision:"القرار",approve:"موافقة",reject:"رفض",pending:"قيد الانتظار",empty:"لا توجد نتائج احتساب",noEvents:"لا توجد أحداث معتمدة لهذا التاريخ.",saved:"تم تسجيل نتيجة الاحتساب.",approved:"تم تسجيل القرار.",on_time:"في الوقت",late:"تأخير",early_departure:"مغادرة مبكرة",late_and_early_departure:"تأخير ومغادرة مبكرة",partial_absence:"غياب جزئي",full_day_absence:"غياب يوم كامل",holiday_exempt:"عطلة معتمدة",approved_leave_exempt:"إجازة معتمدة",non_working_day:"يوم غير عامل",not_assigned:"لا يوجد جدول",ambiguous_schedule:"جدول ملتبس",mode_not_configured:"نمط التشغيل غير مضبوط",mode_mismatch:"نمط التشغيل غير مطابق",rules_not_configured:"القواعد غير مضبوطة",needs_review:"يتطلب المراجعة",needs_configuration:"يتطلب الإعداد",ambiguous_calendar:"تقويم ملتبس",partial_leave_requires_review:"إجازة جزئية تتطلب المراجعة"}:{title:"Attendance calculation preview",employee:"Employee",date:"Attendance date",source:"Source mode",manual:"Manual",biometric:"Biometric",sessions:"Attendance sessions (JSON)",manualEvidence:"Manual mode reads only the approved Attendance Register record for this employee and date. Create and approve that register entry first.",evidence:"Evidence completeness confirmed",events:"Accepted biometric events",calculate:"Calculate",history:"Calculation history",classification:"Classification",status:"Status",reason:"Reason",decision:"Decision",approve:"Approve",reject:"Reject",pending:"Pending",empty:"No calculation results.",noEvents:"No accepted biometric events exist for this date.",saved:"Calculation result recorded.",approved:"Decision recorded.",on_time:"On time",late:"Late",early_departure:"Early departure",late_and_early_departure:"Late and early departure",partial_absence:"Partial absence",full_day_absence:"Full-day absence",holiday_exempt:"Approved holiday exemption",approved_leave_exempt:"Approved leave exemption",non_working_day:"Non-working day",not_assigned:"No schedule assigned",ambiguous_schedule:"Ambiguous schedule",mode_not_configured:"Operating mode not configured",mode_mismatch:"Operating mode mismatch",rules_not_configured:"Calculation rules not configured",needs_review:"Needs review",needs_configuration:"Needs configuration",ambiguous_calendar:"Ambiguous holiday calendar",partial_leave_requires_review:"Partial leave needs review"};
 const [page,setPage]=useState(1),[selectedOnly,setSelectedOnly]=useState(false);
 const filter=selectedOnly?employee:"";
 const {revision:historyRevision,invalidate:invalidateHistory,isCurrent:isHistoryCurrent}=useRegisterRevision();
 const {revision:eventRevision,invalidate:invalidateEvents,isCurrent:isEventCurrent}=useRegisterRevision();
 const historyKey=JSON.stringify([page,filter,historyRevision]);
 const eventKey=JSON.stringify([source,employee,date,eventRevision]);
 const historyReady=historyResponse?.key===historyKey;
 const eventsReady=eventResponse?.key===eventKey;
 const runs=historyReady?historyResponse.rows:[];
 const hasMore=historyReady&&historyResponse.more;
 const events=eventsReady?eventResponse.rows:[];
 const loadingLabel=language==="KU"?"بەڵگەکان بار دەکرێن…":language==="AR"?"جارٍ تحميل الأدلة…":"Loading evidence…";
 const refreshLabel=language==="KU"?"دووبارە بار بکەرەوە":language==="AR"?"إعادة التحميل":"Reload";
 const [eventFailedKey,setEventFailedKey]=useState(""),[historyFailedKey,setHistoryFailedKey]=useState("");
 const eventFailed=eventFailedKey===eventKey,historyFailed=historyFailedKey===historyKey;
 function resetEvidence(){invalidateEvents();setSelected([]);setEvidence(false);}
 const biometricReady=source!=="biometric"||eventsReady;
 const navigation=language==="KU"?["پێشوو","دواتر","تەنها کارمەندی هەڵبژێردراو","پۆلێن نەکراوە"]:
  language==="AR"?["السابق","التالي","الموظف المحدد فقط","غير مصنف"]:["Previous","Next","Selected employee only","Unclassified"];
 useEffect(()=>{
  if(!canView)return;
  const controller=new AbortController();
  void (async()=>{
   try{
    const q=new URLSearchParams({page:String(page)});if(filter)q.set("history_employee",filter);
    const r=await fetch("/api/attendance/calculations?"+q,{cache:"no-store",signal:controller.signal}),j=await r.json();
    if(!r.ok||!Array.isArray(j.runs))throw Error(j.error||"Unable to load calculation history.");
    if(!controller.signal.aborted&&isHistoryCurrent(historyRevision))setHistoryResponse({key:historyKey,rows:j.runs,more:j.has_more===true});
   }catch{
    if(!controller.signal.aborted&&isHistoryCurrent(historyRevision))setHistoryFailedKey(historyKey);
   }
  })();
  return()=>controller.abort();
 },[canView,page,filter,historyKey,historyRevision,isHistoryCurrent]);
 useEffect(()=>{
  if(!canView||source!=="biometric"||!employee||!date)return;
  const controller=new AbortController();
  void (async()=>{
   try{
    const q=new URLSearchParams({employee_id:employee,date});
    const r=await fetch("/api/attendance/calculations?"+q,{cache:"no-store",signal:controller.signal}),j=await r.json();
    if(!r.ok||!Array.isArray(j.events))throw Error(j.error||"Unable to load accepted biometric events.");
    if(!controller.signal.aborted&&isEventCurrent(eventRevision))setEventResponse({key:eventKey,rows:j.events});
   }catch{
    if(!controller.signal.aborted&&isEventCurrent(eventRevision))setEventFailedKey(eventKey);
   }
  })();
  return()=>controller.abort();
 },[canView,source,employee,date,eventKey,eventRevision,isEventCurrent]);
 async function calculate(e:FormEvent){
  e.preventDefault();if(busy||!canView||!employee||!date||!source||!biometricReady||!isEventCurrent(eventRevision))return;setBusy(true);setError("");setNotice("");
  try{
   const r=await fetch("/api/attendance/calculations",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({employee_id:employee,attendance_date:date,source_mode:source,sessions:[],biometric_event_ids:source==="biometric"?selected:[],evidence_complete:source==="biometric"&&canConfirm&&eventsReady&&evidence})}),j=await r.json();
   if(!r.ok)throw Error(j.error||"Unable to calculate attendance.");
   setNotice(w.saved);invalidateHistory();resetEvidence();
  }catch(e){setError(e instanceof Error?e.message:"Unable to calculate attendance.");}finally{setBusy(false);}
 }
 async function decide(runId:string,decision:"approved"|"rejected"){
  if(busy||!canApprove||!historyReady||!isHistoryCurrent(historyRevision)||!runs.some(r=>r.id===runId&&!r.decision))return;setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/calculations",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({action:"decision",calculation_run_id:runId,decision,decision_note:decisionNote||null})}),j=await r.json();if(!r.ok)throw Error(j.error||"Unable to record decision.");setNotice(w.approved);setDecisionNote("");invalidateHistory();}
  catch(e){setError(e instanceof Error?e.message:"Unable to record decision.");}finally{setBusy(false);}
 }
 const label=(v:string)=>v==="unclassified"?navigation[3]:w[v as keyof typeof w]??v;
 if(!canView)return null;
 return <section className="space-y-4 rounded-xl border bg-white p-4" dir={language==="EN"?"ltr":"rtl"} lang={opsLocale(language)}>
  <div><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="text-xs text-slate-600">{opsText(language, "Calculations use approved schedules, operating modes and rules. Unverified evidence never creates an absence result. Approved calculations do not alter payroll or post journals.")}</p></div>
  {error?<p role="alert" className="text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}{notice?<p role="status" className="text-sm text-emerald-700">{notice}</p>:null}
  <form onSubmit={calculate} className="grid gap-3 rounded-lg border bg-slate-50 p-3 sm:grid-cols-2">
   <h5 className="text-sm font-semibold sm:col-span-2">{w.calculate}</h5>
   <label className="text-xs">{w.employee}<WorkforceEmployeePicker language={language} date={date} value={employee} onChange={id=>{resetEvidence();invalidateHistory();setEmployee(id);setPage(1);}}
    className="mt-1 w-full rounded border bg-white p-2 text-sm" /></label>
   <label className="text-xs">{w.date}<input required type="date" value={date} onChange={e=>{resetEvidence();setDate(e.target.value);}} className="mt-1 w-full rounded border bg-white p-2 text-sm"/></label>
   <label className="text-xs sm:col-span-2">{w.source}<select required value={source} onChange={e=>{resetEvidence();setSource(e.target.value);}} className="mt-1 w-full rounded border bg-white p-2 text-sm"><option value="">—</option><option value="manual">{w.manual}</option><option value="biometric">{w.biometric}</option></select></label>
   {source==="manual"?<p className="rounded border bg-white p-3 text-xs text-slate-600 sm:col-span-2">{w.manualEvidence}</p>:null}
   {source==="biometric"?<div className="rounded border bg-white p-3 sm:col-span-2"><p className="mb-2 text-xs font-semibold">{w.events}</p>{!employee||!date?null:eventFailed?<><p role="alert" className="text-xs text-red-700">{opsError(language,"Unable to load accepted biometric events.","Unable to complete action.")}</p><button type="button" onClick={resetEvidence} className="rounded border px-2 py-1 text-xs">{refreshLabel}</button></>:!eventsReady?<p role="status" className="text-xs text-slate-500">{loadingLabel}</p>:events.length?events.map(ev=><label key={ev.id} className="flex items-center gap-2 border-b py-2 text-xs"><input type="checkbox" checked={selected.includes(ev.id)} onChange={e=>{if(!eventsReady||!isEventCurrent(eventRevision))return;setEvidence(false);setSelected(old=>e.target.checked?[...old,ev.id]:old.filter(x=>x!==ev.id));}}/><span>{attendanceTimestamp(ev.occurred_at,language)} · {opsStatus(language, ev.event_kind)} · {ev.device_code}</span></label>):<p className="text-xs text-slate-500">{w.noEvents}</p>}</div>:null}
   {source==="biometric"&&canConfirm?<label className="flex items-center gap-2 text-xs sm:col-span-2"><input type="checkbox" checked={eventsReady&&evidence} disabled={!eventsReady} onChange={e=>{if(eventsReady&&isEventCurrent(eventRevision))setEvidence(e.target.checked);}}/>{w.evidence}</label>:null}
   <button disabled={busy||!employee||!date||!source||!biometricReady} className="rounded bg-[#10294b] px-4 py-2 text-sm text-white disabled:opacity-50 sm:col-span-2">{w.calculate}</button>
  </form>
  <div><h5 className="mb-2 text-sm font-semibold">{w.history}</h5>
    <label className="mb-2 inline-flex gap-2 text-xs"><input type="checkbox" checked={selectedOnly}
    disabled={!employee} onChange={e=>{invalidateHistory();setSelectedOnly(e.target.checked);setPage(1);}} />{navigation[2]}</label><div className="overflow-x-auto rounded border"><table className="min-w-full text-start text-xs"><thead className="bg-slate-50"><tr><th className="p-2">{w.employee}</th><th className="p-2">{w.date}</th><th className="p-2">{w.source}</th><th className="p-2">{w.classification}</th><th className="p-2">{w.reason}</th><th className="p-2">{w.decision}</th></tr></thead><tbody>{!historyReady?<tr><td colSpan={6} className="p-3 text-center text-slate-500">{historyFailed?<><p role="alert">{opsError(language,"Unable to load calculation history.","Unable to complete action.")}</p><button type="button" onClick={invalidateHistory} className="rounded border px-2 py-1">{refreshLabel}</button></>:<p role="status">{loadingLabel}</p>}</td></tr>:runs.length?runs.map(run=><tr key={run.id} className="border-t"><td className="p-2">{run.employee?(language==="KU"?run.employee.full_name_ku:language==="AR"?run.employee.full_name_ar:run.employee.full_name)||run.employee.full_name:run.employee_id}</td><td className="p-2">{run.attendance_date}</td><td className="p-2">{label(run.source_mode)}</td><td className="p-2">{label(run.classification)}</td><td className="p-2">{attendanceCalculationReason(language,run.metrics?.reason_code,run.reason)}</td><td className="p-2">{run.decision?.decision ? opsStatus(language, run.decision.decision) : w.pending}{!run.decision&&canApprove?<div className="mt-1 flex gap-1"><button disabled={busy} onClick={()=>void decide(run.id,"approved")} hidden={run.classification==="unclassified"} className="rounded bg-emerald-700 px-2 py-1 text-white">{w.approve}</button><button disabled={busy} onClick={()=>void decide(run.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-white">{w.reject}</button></div>:null}</td></tr>):<tr><td colSpan={6} className="p-3 text-center text-slate-500">{w.empty}</td></tr>}</tbody></table></div>
    {(page>1||hasMore)&&<div className="mt-2 flex gap-2 text-xs">
      <button type="button" disabled={!historyReady||page===1} onClick={()=>{if(!historyReady||!isHistoryCurrent(historyRevision))return;invalidateHistory();setPage(p=>p-1);}} className="rounded border px-2 py-1 disabled:opacity-50">{navigation[0]}</button>
      <button type="button" disabled={!hasMore} onClick={()=>{if(!hasMore||!isHistoryCurrent(historyRevision))return;invalidateHistory();setPage(p=>p+1);}} className="rounded border px-2 py-1 disabled:opacity-50">{navigation[1]}</button>
    </div>}</div>
 </section>;
}
