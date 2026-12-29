"use client";
import { attendanceTimestamp } from "@/src/lib/attendance-display";
import {currentRegisterSnapshot} from "@/src/lib/workforce-register-freshness";

import { opsError, opsLocale, opsText } from "@/src/lib/operations-copy";
import AttendanceRegisterNav from "@/components/attendance-register-nav";
import {useEffect,useMemo,useRef,useState} from "react";
type Period={id:string;employee_id:string;period_start:string;period_end:string;version:number;period_status:string;total_amount:string|number|null;currency_code:string|null;impact_count:number;impact_ids:string[];approval:{decision:string;decided_by:string;decided_at:string}};
type Employee={id:string;employee_number:string;full_name:string};
type Item={id:string;batch_id:string;period_id:string;period_start:string;period_end:string;impact_id:string;employee_id:string;employee_number:string;attendance_date:string;event_type:string;proposed_amount:string|number;currency_code:string;source_record_id:string|null;source_event_ids:unknown;source_mode:string};
type PayloadPeriod={id:string;period_id:string;attendance_financial_impact_periods?:{employee_id:string};period_start:string;period_end:string;period_version:number;period_status:string;total_amount:string|number;currency_code:string|null;impact_count:number};
type Ack={id:string;outcome:string;external_reference:string;acknowledged_at:string};
type Batch={id:string;batch_reference:string;consumer_system:string;contract_version:string;period_ids:string[];handoff_action:string;supersedes_batch_ids:string[];period_count:number;item_count:number;payload_hash:string;created_at:string;payload:Record<string,unknown>|null;acknowledgement:Ack|null};
export default function AttendancePayrollHandoffPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN",canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canExport=permissions.includes("attendance.export_financial_impacts"),canAcknowledge=permissions.includes("attendance.acknowledge_financial_handoff");
 const [loaded,setLoaded]=useState<{context:object;eligible:Period[];batches:Batch[];employees:Employee[];eligibleMore:boolean;batchMore:boolean}>();
 const [failedContext,setFailedContext]=useState<object>(),[version,refresh]=useState(0);
 const writeLock=useRef(false);
 const [selected,setSelected]=useState<string[]>([]),[idempotency,setIdempotency]=useState<{ids:string[];key:string}|null>(null),[busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [eligiblePage,setEligiblePage]=useState(1),[batchPage,setBatchPage]=useState(1);
 const [ackRefs,setAckRefs]=useState<Record<string,string>>({});
 const w=language==="KU"?{
  title:"دەرهێنانی پوختەی ماوەی دارایی بۆ Payroll",intro:"تەنها پوختەی ماوەی دارایی کە وەشانی نوێی پەسەندکراوی سەربەخۆیان هەیە دەردەهێنرێن. ئەمە بەڵگەی پەسەندکراو بۆ بەشی مووچە دابین دەکات؛ بەخۆی هیچ مووچەیەک ناگۆڕێت.",
  eligible:"ماوە داراییە پەسەندکراوە ئامادەکان",employee:"کارمەند",period:"ماوە",version:"وەشان",items:"ڕووداوەکان",amount:"کۆی بڕ",status:"دۆخ",calculated:"هەژمارکراو",noImpact:"بێ کاریگەری",select:"هەڵبژاردن",prepare:"ئامادەکردنی پاکەت",selected:"هەڵبژێردراو",none:"هیچ پوختەی ماوەی پەسەندکراوی نوێ ئامادە نییە.",batches:"پاکەتەکانی دەرهێنان",reference:"ژمارەی پاکەت",count:"ژمارەی تۆمار",periodCount:"ژمارەی ماوە",initial:"یەکەم دەرهێنان",replacement:"جێگرەوە / چاککراوە",contract:"وەشانی گرێبەست",checksum:"پشکنینی تۆمارەکان",created:"دروستکراو",copy:"کۆپیکردنی JSON",ack:"وەڵامی Payroll",noAck:"هێشتا وەڵام نییە",accepted:"وەرگیراوە",rejected:"ڕەتکراوەتەوە",external:"ژمارەی سەرچاوەی دەرەکی",recordAck:"تۆمارکردنی وەڵام",copied:"JSON کۆپی کرا.",saved:"پاکەتی دەرهێنان ئامادە کرا.",ackSaved:"وەڵامی Payroll تۆمارکرا.",failed:"کردارەکە سەرکەوتوو نەبوو."
 } : language==="AR"?{
  title:"تصدير ملخصات الفترات المالية إلى Payroll",intro:"يتم تصدير أحدث ملخص فترة معتمد بشكل مستقل فقط. يوفر هذا المستند الأدلة المعتمدة لوحدة الرواتب، ولا يعدّل الرواتب مباشرة.",
  eligible:"الفترات المالية المعتمدة الجاهزة",employee:"الموظف",period:"الفترة",version:"الإصدار",items:"الأحداث",amount:"الإجمالي",status:"الحالة",calculated:"محتسب",noImpact:"بلا أثر",select:"تحديد",prepare:"إعداد حزمة التصدير",selected:"المحدد",none:"لا توجد ملخصات فترات معتمدة حديثة جاهزة.",batches:"حزم التصدير",reference:"مرجع الحزمة",count:"عدد السجلات",periodCount:"عدد الفترات",initial:"تصدير أولي",replacement:"استبدال / تصحيح",contract:"إصدار العقد",checksum:"بصمة السجلات",created:"تاريخ الإنشاء",copy:"نسخ JSON",ack:"إقرار Payroll",noAck:"لا يوجد إقرار بعد",accepted:"مقبول",rejected:"مرفوض",external:"المرجع الخارجي",recordAck:"تسجيل الإقرار",copied:"تم نسخ JSON.",saved:"تم إعداد حزمة التصدير.",ackSaved:"تم تسجيل إقرار Payroll.",failed:"تعذر إكمال العملية."
 }:{
  title:"Payroll Handoff Export",intro:"Only the latest independently approved pay-period summaries can be exported. This provides approved evidence to Payroll; it does not alter salaries directly.",
  eligible:"Eligible approved pay periods",employee:"Employee",period:"Period",version:"Version",items:"Events",amount:"Total",status:"Status",calculated:"Calculated",noImpact:"No impact",select:"Select",prepare:"Prepare export batch",selected:"Selected",none:"No latest approved period summaries are ready for export.",batches:"Export batches",reference:"Batch reference",count:"Records",periodCount:"Periods",initial:"Initial export",replacement:"Replacement / correction",contract:"Contract version",checksum:"Items checksum",created:"Created",copy:"Copy JSON",ack:"Payroll acknowledgement",noAck:"No acknowledgement yet",accepted:"Accepted",rejected:"Rejected",external:"External reference",recordAck:"Record acknowledgement",copied:"JSON copied.",saved:"Export batch prepared.",ackSaved:"Payroll acknowledgement recorded.",failed:"The operation could not be completed."
 };
 const context=useMemo(()=>({eligiblePage,batchPage,version,canView}),[eligiblePage,batchPage,version,canView]);
 const current=currentRegisterSnapshot(loaded,context,snapshot=>snapshot.context,failedContext);
 const ready=!!current,loading=!ready&&failedContext!==context;
 const {eligible=[],batches=[],employees=[],eligibleMore=false,batchMore=false}=current??{};
 useEffect(()=>{
  if(!canView)return;
  const controller=new AbortController();
  void fetch(`/api/attendance/financial-handoffs?eligible_page=${context.eligiblePage}&batch_page=${context.batchPage}`,{cache:"no-store",signal:controller.signal})
   .then(async r=>{const j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);return j;})
   .then(j=>{if(!controller.signal.aborted)setLoaded({context,eligible:j.eligiblePeriods??[],batches:j.batches??[],employees:j.employees??[],eligibleMore:!!j.eligible_has_more,batchMore:!!j.batch_has_more});})
   .catch(e=>{if(!controller.signal.aborted){setFailedContext(context);setError(e instanceof Error?e.message:w.failed);}});
  return()=>controller.abort();
 },[canView,w.failed,context]);
 const employeeLabel=(id:string)=>{const e=employees.find(x=>x.id===id);return e?e.employee_number+" · "+e.full_name:id;};
 async function prepare(){
  if(!ready||!canExport||writeLock.current||!selected.length)return;
  writeLock.current=true;setBusy(true);setError("");setNotice("");
  try{const ids=[...selected].sort(),key=idempotency&&idempotency.ids.join("|")===ids.join("|")?idempotency.key:crypto.randomUUID();setIdempotency({ids,key});const r=await fetch("/api/attendance/financial-handoffs",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"prepare",period_ids:ids,idempotency_key:key})}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setSelected([]);setIdempotency(null);setNotice(w.saved);refresh(value=>value+1);}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{writeLock.current=false;setBusy(false);}
 }
 async function copyBatch(batch:Batch){
  if(!ready||!canExport||!batches.some(row=>row.id===batch.id))return;
  try{const r=await fetch("/api/attendance/financial-handoffs?batch_id="+encodeURIComponent(batch.id),{cache:"no-store"}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);await navigator.clipboard.writeText(JSON.stringify({payload:j.batch.payload,payload_hash:j.batch.payload_hash},null,2));setNotice(w.copied);setError("");}
  catch(e){setError(e instanceof Error?e.message:w.failed);}
 }
 async function acknowledge(batch:Batch,outcome:"accepted"|"rejected"){
  if(!ready||!canAcknowledge||writeLock.current||!batches.some(row=>row.id===batch.id&&!row.acknowledgement))return;
  const external_reference=ackRefs[batch.id]??"";
  if(!external_reference.trim()){setError(w.external);return;}
  writeLock.current=true;setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"acknowledge",batch_id:batch.id,outcome,external_reference,response_payload:{contract_version:batch.contract_version,batch_reference:batch.batch_reference}})}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setNotice(w.ackSaved);refresh(value=>value+1);}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{writeLock.current=false;setBusy(false);}
 }
 if(!canView)return null;
 return <section dir={rtl?"rtl":"ltr"} lang={opsLocale(language)} className="space-y-4 rounded-xl border bg-white p-4">
  <header><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="mt-1 text-xs text-slate-600">{w.intro}</p></header>
  {error?<p role="alert" className="rounded border border-red-200 bg-red-50 p-2 text-xs text-red-700">{opsError(language, error, "Unable to complete action.")}</p>:null}
  {failedContext===context&&<button type="button" disabled={busy} onClick={()=>{setError("");refresh(value=>value+1);}} className="rounded border px-3 py-2 text-xs">{opsText(language,"Refresh")}</button>}
  {notice?<p role="status" className="rounded border border-emerald-200 bg-emerald-50 p-2 text-xs text-emerald-800">{notice}</p>:null}
  <div className="space-y-2"><h5 className="text-sm font-semibold">{w.eligible}</h5>
   {!ready?null:eligible.length===0?<p className="text-xs text-slate-500">{w.none}</p>:<div className="overflow-x-auto"><table className="min-w-full text-start text-xs"><thead className="bg-slate-50"><tr><th className="p-2">{w.select}</th><th className="p-2">{w.employee}</th><th className="p-2">{w.period}</th><th className="p-2">{w.version}</th><th className="p-2">{w.items}</th><th className="p-2">{w.amount}</th><th className="p-2">{w.status}</th></tr></thead><tbody>{eligible.map(x=><tr key={x.id} className="border-t"><td className="p-2"><input aria-label={w.select+" "+x.id} type="checkbox" checked={selected.includes(x.id)} disabled={!canExport||busy||(!selected.includes(x.id)&&selected.length>=100)} onChange={e=>setSelected(old=>e.target.checked?[...old,x.id]:old.filter(id=>id!==x.id))}/></td><td className="p-2">{employeeLabel(x.employee_id)}</td><td className="p-2">{x.period_start} – {x.period_end}</td><td className="p-2">v{x.version}</td><td className="p-2">{x.impact_count}</td><td className="p-2">{x.total_amount===null?"0":String(x.total_amount)} {x.currency_code??"—"}</td><td className="p-2">{x.period_status==="no_impact"?w.noImpact:w.calculated}</td></tr>)}</tbody></table></div>}
   <AttendanceRegisterNav page={eligiblePage} more={eligibleMore} onPage={page=>{setError("");setEligiblePage(page);refresh(value=>value+1);}} language={language} busy={busy||loading}/>
   {canExport?<button type="button" disabled={busy||!ready||selected.length===0} onClick={()=>void prepare()} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{w.prepare} ({selected.length})</button>:null}
  </div>
  <div className="space-y-2"><h5 className="text-sm font-semibold">{w.batches}</h5>
   {!ready?null:batches.length===0?<p className="text-xs text-slate-500">{language==="KU"?"هیچ پاکەتێکی دەرهێنان نییە.":language==="AR"?"لا توجد حزم تصدير.":"No export batches."}</p>:batches.map(b=><article key={b.id} className="space-y-2 rounded-lg border p-3 text-xs">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{b.batch_reference}</strong><span>{b.acknowledgement?(b.acknowledgement.outcome==="accepted"?w.accepted:w.rejected):w.noAck}</span></div>
    <p>{w.periodCount}: {b.period_count} · {w.count}: {b.item_count} · {w.contract}: {b.contract_version} · {b.handoff_action==="replacement"?w.replacement:w.initial}</p>{b.supersedes_batch_ids.length?<p className="break-all text-slate-500">{opsText(language, "Supersedes:")} {b.supersedes_batch_ids.join(", ")}</p>:null}<p>{w.checksum}: <span className="font-mono">{b.payload_hash}</span></p><p>{w.created}: {attendanceTimestamp(b.created_at,language)}</p>
    <HandoffDetail batch={b} detail="periods" language={language} label={w.period} render={row=>{const p=row as PayloadPeriod;return <li key={p.id} className="border-t pt-1">{employeeLabel(p.attendance_financial_impact_periods?.employee_id??p.period_id)} · {p.period_start} – {p.period_end} · v{p.period_version} · {String(p.total_amount??"0")} {p.currency_code??"—"} · {p.period_status==="no_impact"?w.noImpact:w.calculated} · {p.impact_count} {w.items.toLowerCase()}</li>}}/>
    <HandoffDetail batch={b} detail="items" language={language} label={w.items} render={row=>{const x=row as Item;return <li key={x.id} className="border-t pt-1 break-words">{x.employee_number} · {x.attendance_date} · {x.event_type} · {String(x.proposed_amount)} {x.currency_code} · {x.period_start} – {x.period_end} · {x.source_mode} · {x.source_record_id??JSON.stringify(x.source_event_ids)}</li>}}/>
    <div className="flex flex-wrap gap-2">{canExport?<button type="button" onClick={()=>void copyBatch(b)} className="rounded border px-3 py-2">{w.copy}</button>:null}
     {canAcknowledge&&!b.acknowledgement?<><input value={ackRefs[b.id]??""} onChange={e=>setAckRefs(old=>({...old,[b.id]:e.target.value}))} placeholder={w.external} className="min-w-0 flex-1 rounded border p-2"/><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"accepted")} className="rounded border px-3 py-2">{w.accepted}</button><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"rejected")} className="rounded border px-3 py-2">{w.rejected}</button></>:null}
    </div>
   </article>)}
   <AttendanceRegisterNav page={batchPage} more={batchMore} onPage={page=>{setError("");setBatchPage(page);refresh(value=>value+1);}} language={language} busy={busy||loading}/>
  </div>
  {loading?<p role="status" className="text-xs text-slate-500">{opsText(language, "Loading…")}</p>:null}
 </section>;
}

function HandoffDetail({batch,detail,language,label,render}:{batch:Batch;detail:"items"|"periods";language:"EN"|"KU"|"AR";label:string;render:(row:Item|PayloadPeriod)=>React.ReactNode}){
 const [open,setOpen]=useState(false),[page,setPage]=useState(1);
 const [loaded,setLoaded]=useState<{page:number;rows:(Item|PayloadPeriod)[];more:boolean;error?:boolean}>();
 useEffect(()=>{
  if(!open)return;
  const controller=new AbortController();
  const params=new URLSearchParams({detail_batch_id:batch.id,detail,page:String(page)});
  void fetch("/api/attendance/financial-handoffs?"+params,{cache:"no-store",signal:controller.signal})
   .then(async response=>{const responseJson=await response.json();if(!response.ok)throw new Error();return responseJson})
   .then(data=>{if(!controller.signal.aborted)setLoaded({page,rows:data.rows??[],more:!!data.has_more})})
   .catch(()=>{if(!controller.signal.aborted)setLoaded({page,rows:[],more:false,error:true})});
  return()=>controller.abort();
 },[open,page,batch.id,detail]);
 const current=loaded?.page===page?loaded:undefined;
 const total=detail==="items"?batch.item_count:batch.period_count;
 return <details className="rounded border p-2" onToggle={event=>setOpen(event.currentTarget.open)}><summary className="cursor-pointer">{label}: {total}</summary>
 {open&&<>{!current?<p role="status">{opsText(language,"Loading…")}</p>:current.error?<p role="alert">{opsText(language,"Unable to complete action.")}</p>:<>
 <ul className="mt-2 space-y-1">{current.rows.map(render)}</ul>
 <AttendanceRegisterNav page={page} more={current.more} onPage={setPage} language={language}/>
 </>}</>}</details>;
}
