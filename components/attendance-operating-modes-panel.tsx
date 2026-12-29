"use client";

import AttendanceApprovedPicker from "./attendance-approved-picker";
import AttendanceRegisterNav from "./attendance-register-nav";
import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { opsError, opsLocale, opsText } from "@/src/lib/operations-copy";
import {useEffect,useRef,useState} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
type Target={id:string;code?:string;name:string;name_ku?:string|null;name_ar?:string|null;employee_number?:string;full_name?:string};
type ModeAssignment={id:string;assignment_scope:"university"|"department"|"group"|"employee";organisational_unit_id:string|null;group_id:string|null;employee_id:string|null;operating_mode:"manual"|"biometric";effective_from:string;effective_to:string|null;change_reason:string|null;status:string;decision?:{supersedes_assignment_id?:string|null}|null};
type Targets={departments:Target[];groups:Target[];employees:Target[]};
export default function AttendanceOperatingModesPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const [page,setPage]=useState(1);
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const key=page+"|"+revision;
 const [snapshot,setSnapshot]=useState<{key:string;assignments:ModeAssignment[];targets:Targets;more:boolean}|null>(null);
 const [failedKey,setFailedKey]=useState("");
 const writeLock=useRef(false);
 const [scope,setScope]=useState(""),[target,setTarget]=useState(""),[mode,setMode]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState(""),[reason,setReason]=useState("");
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const canRead=permissions.includes("attendance.view")&&permissions.includes("hr.view"),canManage=permissions.includes("attendance.manage_modes")&&permissions.includes("hr.view"),canApprove=permissions.includes("attendance.approve_modes");
 const ready=canRead&&snapshot?.key===key;
 const failed=failedKey===key;
 const {assignments=[],targets={departments:[],groups:[],employees:[]},more=false}=ready?snapshot:{};
 const w=language==="KU"?{title:"شێوازی کارکردنی ئامادەبوون",intro:"شێوازی دەستی یان بایۆمەتری بە کاریگەریی کاتی ڕێکبخە. هیچ شێوازێکی بنەڕەتی بە خۆکارانە دانانرێت.",scope:"ئاستی دابەشکردن",university:"زانکۆ",department:"بەش",group:"گرووپی هەڵبژێردراو",employee:"کارمەند",target:"ئامانج",mode:"شێوازی کار",manual:"دەستی",biometric:"بایۆمەتری",from:"کاریگەرە لە",to:"کاریگەرە تا",reason:"هۆکاری گۆڕانکاری",create:"دروستکردنی گۆڕانکاری",history:"مێژووی شێوازی کار",approve:"پەسەند",reject:"ڕەتکردنەوە",empty:"هیچ ڕێکخستنێکی شێوازی کار نییە.",warning:"گۆڕینی شێواز مێژووی ئامادەبوونی پەسەندکراو ناگۆڕێت و دووبارە هەژمار ناکات. هیچ شێوازێک تا پەسەند نەکرێت کاریگەر نابێت.",pending:"چاوەڕوان",approved:"پەسەندکراو",rejected:"ڕەتکراوەتەوە"}:language==="AR"?{title:"أنماط تشغيل الحضور",intro:"حدد الحضور اليدوي أو البيومتري بنطاق وتواريخ سريان محددة. لا يتم تعيين نمط افتراضي تلقائياً.",scope:"نطاق التعيين",university:"الجامعة",department:"القسم",group:"مجموعة محددة",employee:"الموظف",target:"الهدف",mode:"نمط التشغيل",manual:"يدوي",biometric:"بيومتري",from:"ساري من",to:"ساري حتى",reason:"سبب التغيير",create:"إنشاء تغيير",history:"سجل أنماط التشغيل",approve:"موافقة",reject:"رفض",empty:"لا توجد إعدادات لأنماط التشغيل.",warning:"لا يؤدي تغيير النمط إلى تعديل سجلات الحضور المعتمدة سابقاً أو إعادة احتسابها. لا يصبح أي تغيير نافذاً قبل اعتماده.",pending:"قيد الانتظار",approved:"معتمد",rejected:"مرفوض"}:{title:"Attendance operating modes",intro:"Configure manual or biometric attendance by scope and effective dates. No default mode is automatically selected.",scope:"Assignment scope",university:"University",department:"Department",group:"Selected group",employee:"Individual employee",target:"Target",mode:"Operating mode",manual:"Manual",biometric:"Biometric",from:"Effective from",to:"Effective to",reason:"Reason for change",create:"Create mode change",history:"Operating mode history",approve:"Approve",reject:"Reject",empty:"No operating mode settings have been recorded.",warning:"Changing the mode does not rewrite or recalculate previously approved attendance. A change has no effect until approved.",pending:"Pending",approved:"Approved",rejected:"Rejected"};
 const successorCopy=language==="KU"?{hint:"گۆڕانکارییەکی پەسەندکراو بۆ هەمان ئاست دەتوانێت شێوازێکی بێ بەرواری کۆتایی لە بەروارێکی داهاتووەوە جێگیر بکاتەوە. ئەگەر شێوازی نوێ کۆتایی بێت، شێوازی پێشوو بە خۆکار ناگەڕێتەوە.",successor:"جێگرەوەی شێوازی پێشوو",declaredTo:"بەرواری کۆتایی تۆمارکراو"}:language==="AR"?{hint:"يمكن لتغيير معتمد للنطاق نفسه أن يحل محل نمط مفتوح المدة ابتداءً من تاريخ مستقبلي. إذا انتهت مدة النمط الجديد فلن يعود النمط السابق تلقائياً.",successor:"يحل محل النمط السابق",declaredTo:"تاريخ الانتهاء المسجّل"}:{hint:"An approved change for the same target can replace an open-ended mode starting on a future date. If the replacement expires, the previous mode does not automatically resume.",successor:"Replaces previous mode",declaredTo:"Declared effective to"};
 useEffect(()=>{
  if(!canRead||busy)return;
  const controller=new AbortController();
  void(async()=>{
   try{
    const a=await fetch("/api/attendance/operating-modes?page="+page,{cache:"no-store",signal:controller.signal}),aj=await a.json();
    if(!a.ok||![aj.assignments,aj.departments,aj.groups,aj.employees].every(Array.isArray))throw new Error();
    if(!controller.signal.aborted&&isCurrent(revision))setSnapshot({key,assignments:aj.assignments,targets:aj,more:aj.has_more===true});
   }catch{if(!controller.signal.aborted&&isCurrent(revision))setFailedKey(key);}
  })();
  return()=>controller.abort();
 },[canRead,page,busy,key,revision,isCurrent]);
 async function send(url:string,body:Record<string,string|null>){
  const decision=url.endsWith("/operating-mode-decisions");
  if(writeLock.current||!ready||!isCurrent(revision)||!(decision?canApprove&&assignments.some(a=>a.id===body.assignment_id&&a.status==="pending"):canManage))return;
  writeLock.current=true;setBusy(true);setError("");setNotice("");invalidate();
  try{
   const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(body)}),j=await r.json();
   if(!r.ok)throw new Error(j.error||"Unable to save.");
   setNotice(decision?(language==="KU"?"بڕیار تۆمار کرا.":language==="AR"?"تم تسجيل القرار.":"Decision recorded."):opsText(language,"Saved. Independent approval is required before the change takes effect."));
  }
  catch(e){setError(e instanceof Error?e.message:"Unable to save.");}finally{invalidate();writeLock.current=false;setBusy(false);}
 }
 const localName=(t:Target|undefined)=>t&&(language==="KU"?t.name_ku:language==="AR"?t.name_ar:t.name)||t?.name;
 const targetName=(a:ModeAssignment)=>a.assignment_scope==="university"?w.university:a.assignment_scope==="department"?localName(targets.departments.find(x=>x.id===a.organisational_unit_id))??a.organisational_unit_id:a.assignment_scope==="group"?localName(targets.groups.find(x=>x.id===a.group_id))??a.group_id:targets.employees.find(x=>x.id===a.employee_id)?.full_name??a.employee_id;
 if(!canRead)return null;
 return <section className="space-y-4 rounded-xl border bg-white p-4" dir={language==="EN"?"ltr":"rtl"} lang={opsLocale(language)}>
  <div><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="mt-1 text-xs text-slate-600">{w.intro}</p><p className="mt-2 rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs text-amber-900">{w.warning} {successorCopy.hint}</p></div>
  {!ready&&!failed?<p role="status" className="text-sm text-slate-600">{opsText(language,"Loading…")}</p>:null}
  {failed?<div role="alert" className="text-sm text-red-700">{opsText(language,"Unable to complete action.")} <button type="button" onClick={()=>{invalidate();setError("");}} className="rounded border px-2 py-1">{opsText(language,"Refresh")}</button></div>:null}
  {error?<p role="alert" className="text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}{notice?<p role="status" className="text-sm text-emerald-700">{notice}</p>:null}
  {canManage?<form onSubmit={e=>{e.preventDefault();if(busy||!ready||!scope||!mode||!from||(scope!=="university"&&!target))return;void send("/api/attendance/operating-modes",{assignment_scope:scope,organisational_unit_id:scope==="department"?target:null,group_id:scope==="group"?target:null,employee_id:scope==="employee"?target:null,operating_mode:mode,effective_from:from,effective_to:to||null,change_reason:reason||null});}} className="grid gap-3 rounded-lg border bg-slate-50 p-4 sm:grid-cols-2">
   <h5 className="font-semibold text-sm text-[#10294b] sm:col-span-2">{w.create}</h5>
   <label className="text-xs font-medium text-slate-600">{w.scope}<select required value={scope} onChange={e=>{setScope(e.target.value);setTarget("");}} className="mt-1 w-full rounded border bg-white p-2 text-sm"><option value="">—</option><option value="university">{w.university}</option><option value="department">{w.department}</option><option value="group">{w.group}</option><option value="employee">{w.employee}</option></select></label>
   {scope!=="university"?<label className="text-xs font-medium text-slate-600">{w.target}{scope==="employee"?<WorkforceEmployeePicker language={language} value={target} onChange={setTarget} date={from} />:scope==="group"?<AttendanceApprovedPicker kind="group" language={language} value={target} onChange={setTarget} date={from}/>:scope==="department"?<AttendanceApprovedPicker kind="department" language={language} value={target} onChange={setTarget} date={from} end={to}/>:null}</label>:null}
   <label className="text-xs font-medium text-slate-600">{w.mode}<select required value={mode} onChange={e=>setMode(e.target.value)} className="mt-1 w-full rounded border bg-white p-2 text-sm"><option value="">—</option><option value="manual">{w.manual}</option><option value="biometric">{w.biometric}</option></select></label>
   <div className="grid grid-cols-2 gap-2"><label className="text-xs font-medium text-slate-600">{w.from}<input required type="date" value={from} onChange={e=>{setFrom(e.target.value);setTarget("");}} className="mt-1 w-full rounded border bg-white p-2 text-sm"/></label><label className="text-xs font-medium text-slate-600">{w.to}<input type="date" min={from||undefined} value={to} onChange={e=>{setTo(e.target.value);setTarget("");}} className="mt-1 w-full rounded border bg-white p-2 text-sm"/></label></div>
   <label className="text-xs font-medium text-slate-600 sm:col-span-2">{w.reason}<textarea maxLength={2000} rows={2} value={reason} onChange={e=>setReason(e.target.value)} className="mt-1 w-full rounded border bg-white p-2 text-sm"/></label>
   <button disabled={busy||!ready||!scope||!mode||!from||(scope!=="university"&&!target)} className="rounded bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50 sm:col-span-2">{w.create}</button>
  </form>:null}
  <div><h5 className="mb-2 text-sm font-semibold text-[#10294b]">{w.history}</h5><div className="overflow-x-auto rounded-lg border"><table className="min-w-full text-start text-xs"><thead className="bg-slate-50"><tr><th className="p-2">{w.scope}</th><th className="p-2">{w.target}</th><th className="p-2">{w.mode}</th><th className="p-2">{w.from}</th><th className="p-2">{successorCopy.declaredTo}</th><th className="p-2">{opsText(language, "Status")}</th><th className="p-2">{opsText(language, "Decision")}</th></tr></thead><tbody>{!ready?null:assignments.length?assignments.map(a=><tr key={a.id} className="border-t"><td className="p-2">{w[a.assignment_scope]}</td><td className="p-2">{targetName(a)}</td><td className="p-2">{a.operating_mode==="manual"?w.manual:w.biometric}</td><td className="p-2">{a.effective_from}</td><td className="p-2">{a.effective_to||"—"}</td><td className="p-2">{w[a.status as "pending"|"approved"|"rejected"]??a.status}{a.decision?.supersedes_assignment_id?<span className="block text-slate-600">{successorCopy.successor}</span>:null}</td><td className="p-2">{a.status==="pending"&&canApprove?<span className="flex gap-1"><button disabled={busy} onClick={()=>void send("/api/attendance/operating-mode-decisions",{assignment_id:a.id,decision:"approved"})} className="rounded bg-emerald-700 px-2 py-1 text-white">{w.approve}</button><button disabled={busy} onClick={()=>void send("/api/attendance/operating-mode-decisions",{assignment_id:a.id,decision:"rejected"})} className="rounded bg-red-700 px-2 py-1 text-white">{w.reject}</button></span>:"—"}</td></tr>):<tr><td colSpan={7} className="p-4 text-center text-slate-500">{w.empty}</td></tr>}</tbody></table></div></div>
 <AttendanceRegisterNav page={page} more={more} onPage={next=>{invalidate();setPage(next);}} language={language} busy={busy||!ready}/>
 </section>;
}
