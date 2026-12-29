"use client";
import { attendanceTimestamp } from "@/src/lib/attendance-display";

import AttendanceApprovedPicker from "./attendance-approved-picker";
import AttendanceRegisterNav from "./attendance-register-nav";
import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { opsError, opsLocale, opsStatus, opsText } from "@/src/lib/operations-copy";
import {useEffect,useRef,useState} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
import {biometricNotice,type BiometricNotice} from "@/src/lib/attendance-biometric-copy";
type Device={id:string;device_code:string;display_name:string;adapter_key:string;timezone_name:string|null;status:string;last_sync?:{status:string;finished_at:string;received_count:number;stored_count:number;duplicate_count:number}|null};
type SyncRun={id:string;device_id:string;status:string;started_at:string;finished_at:string|null;received_count:number;stored_count:number;duplicate_count:number;rejected_count:number};
type Mapping={id:string;device_user_key:string;employee_id:string;effective_from:string;status:string};
type Employee={id:string;employee_number:string;full_name:string};
type EventRow={id:string;device_user_key:string;employee_id:string|null;occurred_at:string;event_status:string;decision:{decision:string}|null};
export default function AttendanceBiometricDevicesPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const canView=permissions.includes("attendance.view")&&permissions.includes("hr.view"),manage=permissions.includes("attendance.manage_devices"),approve=permissions.includes("attendance.approve_devices"),map=permissions.includes("attendance.manage_device_mappings"),mapApprove=permissions.includes("attendance.approve_device_mappings"),imp=permissions.includes("attendance.import_device_events"),review=permissions.includes("attendance.review_device_events");
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const writeLock=useRef(false);
 const [code,setCode]=useState(""),[name,setName]=useState(""),[vendor,setVendor]=useState(""),[adapter,setAdapter]=useState("file_import"),[connection,setConnection]=useState("file"),[endpoint,setEndpoint]=useState(""),[timezone,setTimezone]=useState(""),[vault,setVault]=useState("");
 const [device,setDevice]=useState(""),[deviceKey,setDeviceKey]=useState(""),[employee,setEmployee]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState("");
 const [batchDevice,setBatchDevice]=useState(""),[started,setStarted]=useState(""),[finished,setFinished]=useState(""),[payload,setPayload]=useState("[]");
 const [busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState<BiometricNotice|null>(null);
 const [devicePage,setDevicePage]=useState(1),[mappingPage,setMappingPage]=useState(1),[runPage,setRunPage]=useState(1),[batchAdapter,setBatchAdapter]=useState("");
 const [eventPage,setEventPage]=useState(1);
 const deviceScope=manage||approve||imp||review,mappingScope=map||mapApprove,eventScope=imp||review;
 const registerKey=JSON.stringify([devicePage,mappingPage,runPage,eventPage,revision,canView,deviceScope,mappingScope,eventScope]);
 type Snapshot={key:string;devices:Device[];mappings:Mapping[];events:EventRow[];employees:Employee[];runs:SyncRun[];runDevices:Pick<Device,"id"|"device_code"|"display_name">[];deviceMore:boolean;mappingMore:boolean;runMore:boolean;eventHasMore:boolean};
 const [snapshot,setSnapshot]=useState<Snapshot|null>(null),[failedKey,setFailedKey]=useState("");
 const ready=snapshot?.key===registerKey,failed=failedKey===registerKey;
 const {devices=[],mappings=[],events=[],employees=[],runs=[],runDevices=[],deviceMore=false,mappingMore=false,runMore=false,eventHasMore=false}=ready?snapshot:{};
 const readStatus=(empty:string)=>failed?<span role="alert">{opsText(language,"Unable to complete action.")}</span>:!ready?<span role="status">{opsText(language,"Loading…")}</span>:empty;
 const pageLabels=language==="KU"?["پێشوو","دواتر"]:language==="AR"?["السابق","التالي"]:["Previous","Next"];
 const w=language==="KU"?{title:"ئامێرە بایۆمەترییەکان",intro:"چوارچێوەی گشتیی پەیوەندی و وەرگرتنی ڕووداو. پێوەکراوی تایبەتی بەرهەمهێنەر پێویستی بە زانیاریی ئامێری ڕاستەقینە هەیە.",device:"ئامێر",code:"کۆد",name:"ناو",vendor:"بەرهەمهێنەر",adapter:"پێوەکراو",connection:"پەیوەندی",endpoint:"ناونیشان",timezone:"ناوچەی کاتی IANA",vault:"بەستەری نهێنی لە دەرەوە",register:"تۆمارکردن",approve:"پەسەند",reject:"ڕەتکردنەوە",mapping:"بەستنەوەی ناسنامە",deviceKey:"ناسنامەی ئامێر",employee:"کارمەند",from:"لە",to:"تا",save:"تۆمارکردنی بەستنەوە",import:"وەرگرتنی کۆمەڵە",events:"ڕووداوەکان بە JSONی پاککراوە",start:"دەستپێک",finish:"کۆتایی",status:"دۆخ",lastSync:"دوایین هاوکاتکردن",notTested:"هێشتا هاوکات نەکراوە",pending:"چاوەڕوان",empty:"تۆمار نییە",privacy:"وێنە، قاڵبی بایۆمەتری، وشەی نهێنی یان بارەی خامی بەرهەمهێنەر هەڵناگیرێت. ناوچەی کاتی بەبێ دیاریکردن، ڕووداوەکان ناپەسەندکراو دەهێڵێتەوە.",mapped:"هاوتاکراو",unmapped:"ناسنامە نییە",ambiguous_mapping:"بەستنەوە ناڕوونە",mode_not_configured:"شێواز ڕێکنەخراوە",mode_mismatch:"شێواز ناگونجێت",timezone_not_configured:"ناوچەی کاتی نییە"}:language==="AR"?{title:"أجهزة البصمة",intro:"إطار عام للاتصال واستقبال الأحداث. يتطلب الموصل الخاص بالشركة المصنعة تفاصيل الجهاز الفعلي.",device:"الجهاز",code:"الرمز",name:"الاسم",vendor:"الشركة",adapter:"الموصل",connection:"الاتصال",endpoint:"العنوان",timezone:"منطقة IANA الزمنية",vault:"مرجع سر خارجي",register:"تسجيل",approve:"موافقة",reject:"رفض",mapping:"ربط الهوية",deviceKey:"معرّف الجهاز",employee:"الموظف",from:"من",to:"إلى",save:"حفظ الربط",import:"استيراد دفعة",events:"الأحداث بصيغة JSON منقحة",start:"البدء",finish:"الانتهاء",status:"الحالة",lastSync:"آخر مزامنة",notTested:"لم تتم المزامنة بعد",pending:"قيد الانتظار",empty:"لا توجد سجلات",privacy:"لا تُخزن الصور أو القوالب البيومترية أو كلمات المرور أو حمولات الشركة الخام. الأحداث دون منطقة زمنية لا يمكن اعتمادها.",mapped:"مرتبط",unmapped:"غير مرتبط",ambiguous_mapping:"ربط ملتبس",mode_not_configured:"النمط غير مضبوط",mode_mismatch:"النمط غير مطابق",timezone_not_configured:"المنطقة الزمنية غير مضبوطة"}:{title:"Biometric devices",intro:"Vendor-neutral connection and event-intake framework. A vendor-specific connector requires the actual device details.",device:"Device",code:"Code",name:"Name",vendor:"Vendor",adapter:"Adapter",connection:"Connection",endpoint:"Endpoint",timezone:"IANA timezone",vault:"External vault reference",register:"Register",approve:"Approve",reject:"Reject",mapping:"Identity mapping",deviceKey:"Device user identity",employee:"Employee",from:"Effective from",to:"Effective to",save:"Save mapping",import:"Import batch",events:"Sanitized events JSON",start:"Started",finish:"Finished",status:"Status",lastSync:"Last sync",notTested:"Not synced yet",pending:"Pending",empty:"No records",privacy:"No images, biometric templates, passwords or raw vendor payloads are stored. Events without a configured timezone cannot be accepted.",mapped:"Mapped",unmapped:"Unmapped identity",ambiguous_mapping:"Ambiguous mapping",mode_not_configured:"Mode not configured",mode_mismatch:"Mode mismatch",timezone_not_configured:"Timezone not configured"};
 useEffect(()=>{
  if(!canView)return;
  const controller=new AbortController(),options={cache:"no-store" as const,signal:controller.signal};
  const load=async(url:string)=>{const r=await fetch(url,options),j=await r.json();if(!r.ok)throw Error();return j;};
  void (async()=>{
   try{
    const [d,m,e]=await Promise.all([
     deviceScope?load(`/api/attendance/biometric-devices?page=${devicePage}&runs_page=${runPage}`):{devices:[],runs:[],runDevices:[]},
     mappingScope?load("/api/attendance/biometric-mappings?page="+mappingPage):{mappings:[],employees:[]},
     eventScope?load("/api/attendance/biometric-events?page="+eventPage):{events:[]}
    ]);
    if(![d.devices,d.runs,d.runDevices,m.mappings,m.employees,e.events].every(Array.isArray))throw Error();
    if(!controller.signal.aborted&&isCurrent(revision))setSnapshot({key:registerKey,devices:d.devices,runs:d.runs,runDevices:d.runDevices,deviceMore:d.has_more===true,runMore:d.runs_more===true,mappings:m.mappings,employees:m.employees,mappingMore:m.has_more===true,events:e.events,eventHasMore:e.has_more===true});
   }catch{if(!controller.signal.aborted&&isCurrent(revision))setFailedKey(registerKey);}
  })();
  return()=>controller.abort();
 },[canView,deviceScope,mappingScope,eventScope,devicePage,runPage,mappingPage,eventPage,registerKey,revision,isCurrent]);
 async function post(url:string,body:Record<string,unknown>,msg:BiometricNotice){
  if(writeLock.current)return;
  if(url.endsWith("biometric-device-decisions")&&(!ready||!isCurrent(revision)||!approve||!devices.some(row=>row.id===body.device_id&&row.status==="pending")))return;
  if(url.endsWith("biometric-mapping-decisions")&&(!ready||!isCurrent(revision)||!mapApprove||!mappings.some(row=>row.id===body.mapping_id&&row.status==="pending")))return;
  if(url.endsWith("biometric-event-decisions")&&(!ready||!isCurrent(revision)||!review||!events.some(row=>row.id===body.event_id&&!row.decision&&(body.decision!=="accepted"||row.event_status==="mapped"))))return;
  writeLock.current=true;setBusy(true);setError("");setNotice(null);
  try{
   const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(body)}),j=await r.json();
   if(!r.ok)throw Error(j.error||"Unable to save.");setNotice(msg);invalidate();
  }catch(e){setError(e instanceof Error?e.message:"Unable to save.");}
  finally{writeLock.current=false;setBusy(false);}
 }
 const label=(v:string)=>w[v as keyof typeof w]??v;
 if(!canView)return null;
 return <section className="space-y-4 rounded-xl border bg-white p-4" dir={language==="EN"?"ltr":"rtl"} lang={opsLocale(language)}>
  <header><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="text-xs text-slate-600">{w.intro}</p><p className="mt-2 rounded border bg-sky-50 p-3 text-xs">{w.privacy}</p></header>
  {error?<p role="alert" className="text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}{notice?<p role="status" className="text-sm text-emerald-700">{biometricNotice(language,notice)}</p>:null}
  {failed?<button type="button" onClick={invalidate} className="rounded border px-2 py-1 text-xs">{opsText(language,"Refresh")}</button>:null}
  {manage?<form className="grid gap-2 rounded border bg-slate-50 p-3 sm:grid-cols-2" onSubmit={e=>{e.preventDefault();void post("/api/attendance/biometric-devices",{device_code:code,display_name:name,vendor_name:vendor||null,adapter_key:adapter,connection_type:connection,endpoint_url:connection==="network"?endpoint:null,timezone_name:timezone||null,credential_reference:vault||null},"deviceSubmitted");}}>
   <h5 className="text-sm font-semibold sm:col-span-2">{w.register}</h5>
   <input required placeholder={w.code} value={code} onChange={e=>setCode(e.target.value)} className="rounded border p-2 text-sm"/>
   <input required placeholder={w.name} value={name} onChange={e=>setName(e.target.value)} className="rounded border p-2 text-sm"/>
   <input placeholder={w.vendor} value={vendor} onChange={e=>setVendor(e.target.value)} className="rounded border p-2 text-sm"/>
   <select value={adapter} onChange={e=>setAdapter(e.target.value)} className="rounded border p-2 text-sm"><option value="file_import">{opsText(language, "File import")}</option><option value="generic_pull">{opsText(language, "Generic pull")}</option><option value="generic_push">{opsText(language, "Generic push")}</option><option value="api_connector">{opsText(language, "API connector")}</option></select>
   <select value={connection} onChange={e=>setConnection(e.target.value)} className="rounded border p-2 text-sm"><option value="file">{opsText(language, "File")}</option><option value="network">{opsText(language, "Network")}</option><option value="manual_gateway">{opsText(language, "Manual gateway")}</option></select>
   {connection==="network"?<input required type="url" placeholder={w.endpoint} value={endpoint} onChange={e=>setEndpoint(e.target.value)} className="rounded border p-2 text-sm"/>:null}
   <input required placeholder={w.timezone} value={timezone} onChange={e=>setTimezone(e.target.value)} className="rounded border p-2 text-sm"/>
   <input placeholder={w.vault} value={vault} onChange={e=>setVault(e.target.value)} className="rounded border p-2 text-sm sm:col-span-2"/>
   <button disabled={busy} className="rounded bg-[#10294b] p-2 text-sm text-white sm:col-span-2">{w.register}</button>
  </form>:null}
  {(manage||approve)?<div><h5 className="mb-2 text-sm font-semibold">{w.device}</h5><div className="overflow-x-auto rounded border"><table className="min-w-full text-start text-xs"><thead><tr><th className="p-2">{w.code}</th><th className="p-2">{w.name}</th><th className="p-2">{w.adapter}</th><th className="p-2">{w.timezone}</th><th className="p-2">{w.status}</th><th className="p-2">{w.lastSync}</th><th/></tr></thead><tbody>{devices.length?devices.map(d=><tr key={d.id} className="border-t"><td className="p-2">{d.device_code}</td><td className="p-2">{d.display_name}</td><td className="p-2">{d.adapter_key}</td><td className="p-2">{d.timezone_name||"—"}</td><td className="p-2">{label(d.status)}</td><td className="p-2">{d.last_sync?.status ? opsStatus(language, d.last_sync.status) : w.notTested}</td><td className="p-2">{d.status==="pending"&&approve?<span className="flex gap-1"><button disabled={busy} onClick={()=>void post("/api/attendance/biometric-device-decisions",{device_id:d.id,decision:"approved"},"deviceApproved")} className="rounded bg-emerald-700 px-2 py-1 text-white">{w.approve}</button><button disabled={busy} onClick={()=>void post("/api/attendance/biometric-device-decisions",{device_id:d.id,decision:"rejected"},"deviceRejected")} className="rounded bg-red-700 px-2 py-1 text-white">{w.reject}</button></span>:null}</td></tr>):<tr><td colSpan={6} className="p-3 text-center">{readStatus(w.empty)}</td></tr>}</tbody></table></div></div>:null}
  {(manage||approve)?<AttendanceRegisterNav page={devicePage} more={deviceMore} onPage={page=>{invalidate();setDevicePage(page);}} language={language} busy={busy||!ready}/>:null}
  {map?<form className="grid gap-2 rounded border bg-slate-50 p-3 sm:grid-cols-2" onSubmit={e=>{e.preventDefault();void post("/api/attendance/biometric-mappings",{device_id:device,device_user_key:deviceKey,employee_id:employee,effective_from:from,effective_to:to||null},"mappingSubmitted");}}>
   <h5 className="text-sm font-semibold sm:col-span-2">{w.mapping}</h5>
   <AttendanceApprovedPicker kind="device" language={language} value={device} onChange={setDevice}/>
   <input required placeholder={w.deviceKey} value={deviceKey} onChange={e=>setDeviceKey(e.target.value)} className="rounded border p-2 text-sm"/>
   <WorkforceEmployeePicker language={language} value={employee} onChange={id=>setEmployee(id)} className="rounded border p-2 text-sm"  fallback={employees.find(e=>e.id===employee)} />
   <div className="grid grid-cols-2 gap-2"><input required type="date" value={from} onChange={e=>setFrom(e.target.value)} className="rounded border p-2 text-sm"/><input type="date" min={from||undefined} value={to} onChange={e=>setTo(e.target.value)} className="rounded border p-2 text-sm"/></div>
   <button disabled={busy||!device||!employee||!from} className="rounded bg-[#10294b] p-2 text-sm text-white sm:col-span-2">{w.save}</button>
  </form>:null}
  {(map||mapApprove)?<div><h5 className="mb-2 text-sm font-semibold">{w.mapping}</h5><div className="overflow-x-auto rounded border"><table className="min-w-full text-start text-xs"><thead><tr><th className="p-2">{w.deviceKey}</th><th className="p-2">{w.employee}</th><th className="p-2">{w.from}</th><th className="p-2">{w.status}</th><th/></tr></thead><tbody>{mappings.length?mappings.map(m=><tr key={m.id} className="border-t"><td className="p-2">{m.device_user_key}</td><td className="p-2">{employees.find(e=>e.id===m.employee_id)?.full_name??m.employee_id}</td><td className="p-2">{m.effective_from}</td><td className="p-2">{label(m.status)}</td><td className="p-2">{m.status==="pending"&&mapApprove?<span className="flex gap-1"><button disabled={busy} onClick={()=>void post("/api/attendance/biometric-mapping-decisions",{mapping_id:m.id,decision:"approved"},"mappingApproved")} className="rounded bg-emerald-700 px-2 py-1 text-white">{w.approve}</button><button disabled={busy} onClick={()=>void post("/api/attendance/biometric-mapping-decisions",{mapping_id:m.id,decision:"rejected"},"mappingRejected")} className="rounded bg-red-700 px-2 py-1 text-white">{w.reject}</button></span>:null}</td></tr>):<tr><td colSpan={5} className="p-3 text-center">{readStatus(w.empty)}</td></tr>}</tbody></table></div></div>:null}
  {(map||mapApprove)?<AttendanceRegisterNav page={mappingPage} more={mappingMore} onPage={page=>{invalidate();setMappingPage(page);}} language={language} busy={busy||!ready}/>:null}
  {imp?<form className="grid gap-2 rounded border bg-slate-50 p-3 sm:grid-cols-2" onSubmit={e=>{e.preventDefault();if(!batchDevice||!batchAdapter||!Number.isFinite(Date.parse(started))||!Number.isFinite(Date.parse(finished)))return;let parsed:unknown;try{parsed=JSON.parse(payload);if(!Array.isArray(parsed))throw new Error();}catch{setError("Invalid JSON event list.");return;}void post("/api/attendance/biometric-events",{device_id:batchDevice,adapter_key:batchAdapter,started_at:new Date(started).toISOString(),finished_at:new Date(finished).toISOString(),events:parsed},"batchImported");}}>
   <h5 className="text-sm font-semibold sm:col-span-2">{w.import}</h5>
   <AttendanceApprovedPicker kind="device" language={language} value={batchDevice} onChange={(id,choice)=>{setBatchDevice(id);setBatchAdapter(choice?.adapter_key??"");}}/>
   <div className="grid grid-cols-2 gap-2"><input required type="datetime-local" value={started} onChange={e=>setStarted(e.target.value)} className="rounded border p-2 text-xs"/><input required type="datetime-local" value={finished} onChange={e=>setFinished(e.target.value)} className="rounded border p-2 text-xs"/></div>
   <textarea required rows={5} value={payload} onChange={e=>setPayload(e.target.value)} placeholder={w.events} className="rounded border p-2 font-mono text-xs sm:col-span-2"/>
   <button disabled={busy||!batchDevice||!batchAdapter} className="rounded bg-[#10294b] p-2 text-sm text-white sm:col-span-2">{w.import}</button>
  </form>:null}
  {(manage||approve||imp||review)?<div className="space-y-2"><h5 className="text-sm font-semibold">{language==="KU"?"مێژووی هاوکاتکردن":language==="AR"?"سجل المزامنة":"Import / sync history"}</h5>{!runs.length?<p className="text-xs">{readStatus(w.empty)}</p>:runs.map(r=><article key={r.id} className="rounded border p-2 text-xs"><strong>{runDevices.find(d=>d.id===r.device_id)?.display_name??r.device_id}</strong> · {opsStatus(language,r.status)} · {attendanceTimestamp(r.started_at,language)}<p>{language==="KU"?"وەرگیراو / هەڵگیراو / دووبارە / ڕەتکراوە":language==="AR"?"مستلم / محفوظ / مكرر / مرفوض":"Received / stored / duplicate / rejected"}: {r.received_count} / {r.stored_count} / {r.duplicate_count} / {r.rejected_count}</p></article>)}<AttendanceRegisterNav page={runPage} more={runMore} onPage={page=>{invalidate();setRunPage(page);}} language={language} busy={busy||!ready}/></div>:null}
  {(imp||review)?<div><h5 className="mb-2 text-sm font-semibold">{w.events}</h5><div className="overflow-x-auto rounded border"><table className="min-w-full text-start text-xs"><thead><tr><th className="p-2">{w.deviceKey}</th><th className="p-2">{w.employee}</th><th className="p-2">{opsText(language, "Timestamp")}</th><th className="p-2">{w.status}</th><th/></tr></thead><tbody>{events.length?events.map(ev=><tr key={ev.id} className="border-t"><td className="p-2">{ev.device_user_key}</td><td className="p-2">{ev.employee_id||"—"}</td><td className="p-2">{attendanceTimestamp(ev.occurred_at,language)}</td><td className="p-2">{label(ev.event_status)}</td><td className="p-2">{!ev.decision&&review?<span className="flex gap-1"><button disabled={busy||ev.event_status!=="mapped"} onClick={()=>void post("/api/attendance/biometric-event-decisions",{event_id:ev.id,decision:"accepted"},"eventAccepted")} className="rounded bg-emerald-700 px-2 py-1 text-white">{w.approve}</button><button disabled={busy} onClick={()=>void post("/api/attendance/biometric-event-decisions",{event_id:ev.id,decision:"rejected"},"eventRejected")} className="rounded bg-red-700 px-2 py-1 text-white">{w.reject}</button></span>:ev.decision?.decision??w.pending}</td></tr>):<tr><td colSpan={5} className="p-3 text-center">{readStatus(w.empty)}</td></tr>}</tbody></table></div></div>:null}
   {(imp||review)&&(eventPage>1||eventHasMore)&&<div className="flex gap-2 text-sm">
    <button type="button" disabled={busy||!ready||eventPage===1} onClick={()=>{if(!ready||!isCurrent(revision))return;invalidate();setEventPage(p=>p-1);}} className="rounded border px-2 py-1 disabled:opacity-50">{pageLabels[0]}</button>
    <button type="button" disabled={busy||!ready||!eventHasMore} onClick={()=>{if(!ready||!isCurrent(revision))return;invalidate();setEventPage(p=>p+1);}} className="rounded border px-2 py-1 disabled:opacity-50">{pageLabels[1]}</button>
  </div>}
</section>;
}
