"use client";
import AttendanceRegisterNav from "./attendance-register-nav";
import AttendanceApprovedPicker from "./attendance-approved-picker";

import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { opsError, opsLocale, opsStatus, opsText } from "@/src/lib/operations-copy";
import {useEffect,useRef,useState} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
type Schedule={id:string;schedule_code:string;name:string};
type Employee={id:string;employee_number:string;full_name:string};
type Group={id:string;group_code:string;name:string};
type Membership={id:string;group_id:string;employee_id:string;effective_from:string;effective_to:string|null;ends_membership_id?:string|null;end_state?:{end_request_id:string;end_date:string;end_status:string}|null;status:string};
type Shared={id:string;assignment_scope:"department"|"group";organisational_unit_id:string|null;group_id:string|null;schedule_id:string;effective_from:string;effective_to:string|null;replacement_kind?:"permanent"|"temporary"|null;status:string;department?:{id:string;unit_code:string;name:string;name_ku?:string|null;name_ar?:string|null}|null};
type Preview={count:number;employees:{id:string;employee_number:string;full_name:string;has_individual_override:boolean}[]};
export default function AttendanceSharedSchedulesPanel({permissions,language,schedules,employees}:{permissions:string[];language:"EN"|"KU"|"AR";schedules:Schedule[];employees:Employee[]}){
 const replacementCopy=language==="KU"?{label:"جۆری گۆڕانکاری خشتە",ordinary:"دابەشکردنی ئاسایی",permanent:"جێگرتنەوەی هەمیشەیی",temporary:"گۆڕانکاری کاتی (بە بەرواری کۆتایی)"}:language==="AR"?{label:"نوع تغيير الجدول",ordinary:"تعيين عادي",permanent:"استبدال دائم",temporary:"تغيير مؤقت (يتطلب تاريخ انتهاء)"}:{label:"Schedule change type",ordinary:"Ordinary assignment",permanent:"Permanent replacement",temporary:"Temporary override (requires end date)"};
 const endCopy=language==="KU"?{action:"داوای کۆتایی ئەندامێتی",from:"یەکەم ڕۆژی دەرچوون لە گرووپ",event:"داواکاری کۆتایی ئەندامێتی",cancel:"پاشگەزبوونەوە"}:language==="AR"?{action:"طلب إنهاء العضوية",from:"أول يوم خارج المجموعة",event:"طلب إنهاء العضوية",cancel:"إلغاء"}:{action:"Request membership end",from:"First day outside group",event:"Membership end request",cancel:"Cancel"};
 const [endingMembership,setEndingMembership]=useState(""),[membershipEndDate,setMembershipEndDate]=useState("");
 const [memberPage,setMemberPage]=useState(1),[sharedPage,setSharedPage]=useState(1);
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const registerKey=JSON.stringify([memberPage,sharedPage,revision]);
 const [snapshot,setSnapshot]=useState<{key:string;groups:Group[];members:Membership[];assignments:Shared[];membersMore:boolean;sharedMore:boolean}|null>(null);
 const [failedKey,setFailedKey]=useState("");
 const ready=snapshot?.key===registerKey,failed=failedKey===registerKey;
 const {groups=[],members=[],assignments=[],membersMore=false,sharedMore=false}=ready?snapshot:{};
 const writeLock=useRef(false);
 const [scope,setScope]=useState<"department"|"group">("department"),[target,setTarget]=useState(""),[schedule,setSchedule]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState(""),[replacementKind,setReplacementKind]=useState("");
 const [groupCode,setGroupCode]=useState(""),[groupName,setGroupName]=useState(""),[memberGroup,setMemberGroup]=useState(""),[memberEmployee,setMemberEmployee]=useState(""),[memberFrom,setMemberFrom]=useState(""),[memberTo,setMemberTo]=useState("");
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const {revision:previewRevision,invalidate:invalidatePreview,isCurrent:isPreviewCurrent}=useRegisterRevision();
 const previewKey=JSON.stringify([scope,target,from,to,previewRevision]);
 const [previewRead,setPreviewRead]=useState<{key:string;result:Preview|null;failed?:boolean}|null>(null);
 const [previewPending,setPreviewPending]=useState("");
 const preview=previewRead?.key===previewKey?previewRead.result:null;
 const previewFailed=previewRead?.key===previewKey&&previewRead.failed;
 const previewLoading=previewPending===previewKey;
 function clearPreview(){invalidatePreview();setPreviewRead(null);}
 const readStatus=(empty:string)=>failed?<span role="alert">{opsText(language,"Unable to complete action.")}</span>:!ready?<span role="status">{opsText(language,"Loading…")}</span>:empty;
 const canManage=permissions.includes("attendance.manage_assignments")&&permissions.includes("hr.view"),canRead=permissions.includes("attendance.view")&&permissions.includes("hr.view"),canApprove=permissions.includes("attendance.approve_assignments");
 const words=language==="KU"?{title:"دابەشکردنی هاوبەشی خشتە",dept:"بەش",group:"گرووپ",schedule:"خشتەی پەسەندکراو",from:"کاریگەرە لە",to:"کاریگەرە تا",create:"دروستکردنی دابەشکردن",newGroup:"دروستکردنی گرووپ",code:"کۆدی گرووپ",name:"ناوی گرووپ",addMember:"زیادکردنی ئەندام",employee:"کارمەند",save:"پاشەکەوت",pending:"چاوەڕوان",approve:"پەسەند",reject:"ڕەتکردنەوە",empty:"هیچ دابەشکردنێکی هاوبەش نییە.",help:"خشتەی گرووپ و بەش تەنها بنەمای هاوبەشە؛ دابەشکردنی تاکەکەسی هەمیشە پێشەنگە.",preview:"پێشبینینی کارمەندان",override:"دابەشکردنی تاکەکەسی پێشەنگە"}:language==="AR"?{title:"تعيينات الجداول المشتركة",dept:"القسم",group:"المجموعة",schedule:"الجدول المعتمد",from:"ساري من",to:"ساري حتى",create:"إنشاء التعيين",newGroup:"إنشاء مجموعة",code:"رمز المجموعة",name:"اسم المجموعة",addMember:"إضافة عضو",employee:"الموظف",save:"حفظ",pending:"قيد الانتظار",approve:"موافقة",reject:"رفض",empty:"لا توجد تعيينات مشتركة.",help:"تعيينات القسم والمجموعة افتراضات مشتركة فقط؛ ويظل التعيين الفردي أعلى أولوية.",preview:"معاينة الموظفين المتأثرين",override:"يوجد تعيين فردي أعلى أولوية"}:{title:"Shared schedule assignments",dept:"Department",group:"Selected group",schedule:"Approved schedule",from:"Effective from",to:"Effective to",create:"Create shared assignment",newGroup:"Create group",code:"Group code",name:"Group name",addMember:"Add group member",employee:"Employee",save:"Save",pending:"Pending",approve:"Approve",reject:"Reject",empty:"No shared assignments yet.",help:"Department and group schedules are shared defaults only; individual employee assignments always take priority.",preview:"Preview affected employees",override:"Individual override takes priority"};
 useEffect(()=>{
  if(!canRead)return;
  const controller=new AbortController(),options={cache:"no-store" as const,signal:controller.signal};
  void (async()=>{
   try{
    const requests=[fetch("/api/attendance/schedule-groups?page="+memberPage,options),fetch("/api/attendance/shared-assignments?page="+sharedPage,options)];
    const responses=await Promise.all(requests),json=await Promise.all(responses.map(x=>x.json()));
    if(responses.some(x=>!x.ok)||!Array.isArray(json[0].groups)||!Array.isArray(json[0].memberships)||!Array.isArray(json[1].assignments))throw Error();
    if(!controller.signal.aborted&&isCurrent(revision))setSnapshot({key:registerKey,groups:json[0].groups,members:json[0].memberships,membersMore:json[0].has_more===true,assignments:json[1].assignments,sharedMore:json[1].has_more===true});
   }catch{if(!controller.signal.aborted&&isCurrent(revision))setFailedKey(registerKey);}
  })();
  return()=>controller.abort();
 },[canRead,memberPage,sharedPage,registerKey,revision,isCurrent]);
 async function send(url:string,body:Record<string,string|null>){
  if(writeLock.current)return false;
  if(url.endsWith("shared-assignment-decisions")&&(!ready||!isCurrent(revision)||!canApprove||!assignments.some(row=>row.id===body.assignment_id&&row.status==="pending")))return false;
  if(url.endsWith("schedule-group-member-decisions")&&(!ready||!isCurrent(revision)||!canApprove||!members.some(row=>row.id===body.membership_id&&row.status==="pending")))return false;
  writeLock.current=true;setBusy(true);setError("");setNotice("");
  try{
   const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(body)}),j=await r.json();
   if(!r.ok)throw Error(j.error||"Unable to save.");
   setNotice(opsText(language,"Saved. Approval may be required before this takes effect."));invalidate();clearPreview();return true;
  }catch(e){setError(e instanceof Error?e.message:"Unable to save.");return false;}
  finally{writeLock.current=false;setBusy(false);}
 }
 async function endMembership(m:Membership){
  if(!ready||!isCurrent(revision)||!canManage||m.status!=="approved"||m.ends_membership_id||m.effective_to||m.end_state||!membershipEndDate)return;
  if(await send("/api/attendance/schedule-group-members",{group_id:m.group_id,employee_id:m.employee_id,effective_from:membershipEndDate,effective_to:null,ends_membership_id:m.id})){setEndingMembership("");setMembershipEndDate("");}
 }
 async function previewImpact(){
  if(!target||!from||previewLoading||busy)return;
  setPreviewPending(previewKey);setPreviewRead(null);
  try{
   const q=new URLSearchParams({scope,target_id:target,date:from}),r=await fetch("/api/attendance/schedule-assignment-preview?"+q,{cache:"no-store"}),j=await r.json();
   if(!r.ok||!j.preview||!Array.isArray(j.preview.employees))throw Error();
   if(isPreviewCurrent(previewRevision))setPreviewRead({key:previewKey,result:j.preview});
  }catch{if(isPreviewCurrent(previewRevision))setPreviewRead({key:previewKey,result:null,failed:true});}
  finally{setPreviewPending(old=>old===previewKey?"":old);}
 }
 if(!canRead)return null;
 return <section className="mt-5 space-y-4 rounded-xl border border-slate-200 bg-slate-50 p-4" dir={language==="EN"?"ltr":"rtl"} lang={opsLocale(language)}>
  <div><h4 className="font-semibold text-[#10294b]">{words.title}</h4><p className="mt-1 text-xs text-slate-600">{words.help}</p></div>
  {error?<p role="alert" className="text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}{notice?<p role="status" className="text-sm text-emerald-700">{notice}</p>:null}
  {canManage?<div className="grid gap-4 lg:grid-cols-2">
   <form className="space-y-2 rounded-lg border bg-white p-3" onSubmit={e=>{e.preventDefault();void send("/api/attendance/schedule-groups",{group_code:groupCode, name:groupName}).then(saved=>{if(saved){setGroupCode(old=>old===groupCode?"":old);setGroupName(old=>old===groupName?"":old);}});}}>
    <h5 className="text-sm font-semibold">{words.newGroup}</h5><input required disabled={busy} maxLength={80} placeholder={words.code} value={groupCode} onChange={e=>setGroupCode(e.target.value)} className="w-full rounded border p-2 text-sm"/><input required disabled={busy} maxLength={200} placeholder={words.name} value={groupName} onChange={e=>setGroupName(e.target.value)} className="w-full rounded border p-2 text-sm"/><button disabled={busy} className="rounded bg-[#10294b] px-3 py-2 text-sm text-white">{words.save}</button>
   </form>
   <form className="space-y-2 rounded-lg border bg-white p-3" onSubmit={e=>{e.preventDefault();void send("/api/attendance/schedule-group-members",{group_id:memberGroup,employee_id:memberEmployee,effective_from:memberFrom,effective_to:memberTo||null});}}>
    <h5 className="text-sm font-semibold">{words.addMember}</h5><AttendanceApprovedPicker kind="group" language={language} value={memberGroup} onChange={setMemberGroup} date={memberFrom}/><WorkforceEmployeePicker language={language} value={memberEmployee} onChange={id=>setMemberEmployee(id)} date={memberFrom} className="w-full rounded border p-2 text-sm"  fallback={employees.find(e=>e.id===memberEmployee)} /><div className="grid grid-cols-2 gap-2"><input required type="date" aria-label={words.from} value={memberFrom} onChange={e=>{setMemberFrom(e.target.value);setMemberGroup("");setMemberEmployee("");}} className="rounded border p-2 text-sm"/><input type="date" aria-label={words.to} min={memberFrom||undefined} value={memberTo} onChange={e=>{setMemberTo(e.target.value);setMemberGroup("");setMemberEmployee("");}} className="rounded border p-2 text-sm"/></div><button disabled={busy||!memberGroup||!memberEmployee||!memberFrom} className="rounded bg-[#10294b] px-3 py-2 text-sm text-white">{words.save}</button>
   </form>
  </div>:null}
  {canManage?<form className="grid gap-2 rounded-lg border bg-white p-3 md:grid-cols-2" onSubmit={e=>{e.preventDefault();void send("/api/attendance/shared-assignments",{assignment_scope:scope,organisational_unit_id:scope==="department"?target:null,group_id:scope==="group"?target:null,schedule_id:schedule,effective_from:from,effective_to:to||null,replacement_kind:replacementKind||null});}}>
   <h5 className="md:col-span-2 text-sm font-semibold">{words.create}</h5><select value={scope} onChange={e=>{setScope(e.target.value as "department"|"group");setTarget("");clearPreview();}} className="rounded border p-2 text-sm"><option value="department">{words.dept}</option><option value="group">{words.group}</option></select><>{scope==="group"?<AttendanceApprovedPicker kind="group" language={language} value={target} onChange={id=>{setTarget(id);clearPreview();}} date={from}/>:<AttendanceApprovedPicker kind="department" language={language} value={target} onChange={id=>{setTarget(id);clearPreview();}} date={from} end={to}/>}</><AttendanceApprovedPicker kind="schedule" language={language} value={schedule} onChange={setSchedule} date={from} end={to}/><div className="grid grid-cols-2 gap-2"><input required type="date" aria-label={words.from} value={from} onChange={e=>{setFrom(e.target.value);setSchedule("");setTarget("");clearPreview();}} className="rounded border p-2 text-sm"/><input required={replacementKind==="temporary"} type="date" aria-label={words.to} min={from||undefined} value={to} onChange={e=>{setTo(e.target.value);setSchedule("");setTarget("");clearPreview();}} className="rounded border p-2 text-sm"/></div><label className="text-xs text-slate-600 md:col-span-2">{replacementCopy.label}<select value={replacementKind} onChange={e=>{setReplacementKind(e.target.value);clearPreview();}} className="mt-1 block w-full rounded border p-2 text-sm"><option value="">{replacementCopy.ordinary}</option><option value="permanent">{replacementCopy.permanent}</option><option value="temporary">{replacementCopy.temporary}</option></select></label><div className="flex flex-wrap gap-2 md:col-span-2"><button type="button" disabled={busy||previewLoading||!target||!from} onClick={()=>void previewImpact()} className="rounded border border-[#10294b] px-3 py-2 text-sm text-[#10294b]">{words.preview}</button><button disabled={busy||!target||!schedule||!from||(replacementKind==="temporary"&&!to)} className="rounded bg-[#10294b] px-3 py-2 text-sm text-white">{words.save}</button></div>
  </form>:null}
  {previewLoading?<p role="status">{opsText(language,"Loading…")}</p>:previewFailed?<p role="alert">{opsText(language,"Unable to complete action.")}</p>:null}
  {preview?<div className="rounded-lg border bg-white p-3"><p className="text-sm font-semibold">{preview.count} {opsText(language, "employees in preview")}</p><ul className="mt-2 space-y-1 text-xs">{preview.employees.map(e=><li key={e.id}>{e.employee_number} · {e.full_name}{e.has_individual_override?" — "+words.override:""}</li>)}</ul></div>:null}
  <div className="overflow-x-auto rounded-lg border bg-white"><table className="min-w-full text-start text-xs"><thead className="bg-slate-100"><tr><th className="p-2">{words.group}/{words.dept}</th><th className="p-2">{words.schedule}</th><th className="p-2">{words.from}</th><th className="p-2">{words.to}</th><th className="p-2">{opsText(language, "Status")}</th><th className="p-2">{opsText(language, "Decision")}</th></tr></thead><tbody>{assignments.length?assignments.map(a=><tr key={a.id} className="border-t"><td className="p-2">{a.assignment_scope==="group"?groups.find(g=>g.id===a.group_id)?.name:(a.department?(language==="KU"?a.department.name_ku:language==="AR"?a.department.name_ar:a.department.name)||a.department.name:a.organisational_unit_id)}</td><td className="p-2">{schedules.find(s=>s.id===a.schedule_id)?.schedule_code??a.schedule_id}</td><td className="p-2">{a.effective_from}</td><td className="p-2">{a.effective_to||"—"}</td><td className="p-2">{opsStatus(language, a.status)}{a.replacement_kind?<span className="block text-slate-600">{replacementCopy[a.replacement_kind]}</span>:null}</td><td className="p-2">{a.status==="pending"&&canApprove?<span className="flex gap-1"><button disabled={busy} onClick={()=>void send("/api/attendance/shared-assignment-decisions",{assignment_id:a.id,decision:"approved"})} className="rounded bg-emerald-700 px-2 py-1 text-white">{words.approve}</button><button disabled={busy} onClick={()=>void send("/api/attendance/shared-assignment-decisions",{assignment_id:a.id,decision:"rejected"})} className="rounded bg-red-700 px-2 py-1 text-white">{words.reject}</button></span>:"—"}</td></tr>):<tr><td colSpan={6} className="p-4 text-center text-slate-500">{readStatus(words.empty)}</td></tr>}</tbody></table></div>
  <AttendanceRegisterNav page={sharedPage} more={sharedMore} onPage={page=>{invalidate();setSharedPage(page);}} language={language} busy={busy||!ready}/>
  {failed?<button type="button" onClick={invalidate} className="rounded border px-2 py-1 text-xs">{opsText(language,"Refresh")}</button>:null}
  <div className="space-y-1">{members.map(m=><div key={m.id} className="flex flex-wrap items-center justify-between gap-2 border-b py-1 text-xs"><span>{groups.find(g=>g.id===m.group_id)?.name} · {employees.find(e=>e.id===m.employee_id)?.full_name??m.employee_id} · {m.ends_membership_id?`${endCopy.event}: ${m.effective_from}`:<>{m.effective_from} – {m.effective_to||"…"}</>}</span><span className="flex flex-wrap items-center gap-2">{opsStatus(language, m.status)}{canManage&&m.status==="approved"&&!m.ends_membership_id&&!m.effective_to&&!m.end_state&&endingMembership!==m.id?<button type="button" disabled={busy} onClick={()=>{setEndingMembership(m.id);setMembershipEndDate("");}} className="rounded border px-2 py-1">{endCopy.action}</button>:null}{m.end_state?<span>{endCopy.event}: {m.end_state.end_date} · {opsStatus(language,m.end_state.end_status)}</span>:null}{endingMembership===m.id&&!m.end_state?<><label>{endCopy.from}<input type="date" value={membershipEndDate} onChange={e=>setMembershipEndDate(e.target.value)} className="rounded border p-1"/></label><button type="button" disabled={busy||!membershipEndDate} onClick={()=>void endMembership(m)} className="rounded bg-[#10294b] px-2 py-1 text-white">{endCopy.action}</button><button type="button" disabled={busy} onClick={()=>{setEndingMembership("");setMembershipEndDate("");}}>{endCopy.cancel}</button></>:null}{m.status==="pending"&&canApprove?<><button disabled={busy} onClick={()=>void send("/api/attendance/schedule-group-member-decisions",{membership_id:m.id,decision:"approved"})} className="rounded bg-emerald-700 px-2 py-1 text-white">{words.approve}</button><button disabled={busy} onClick={()=>void send("/api/attendance/schedule-group-member-decisions",{membership_id:m.id,decision:"rejected"})} className="rounded bg-red-700 px-2 py-1 text-white">{words.reject}</button></>:null}</span></div>)}</div>
  <AttendanceRegisterNav page={memberPage} more={membersMore} onPage={page=>{invalidate();setMemberPage(page);}} language={language} busy={busy||!ready}/>
 </section>;
}
