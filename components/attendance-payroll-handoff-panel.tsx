"use client";
import {useCallback,useEffect,useState} from "react";
type Impact={id:string;calculation_run_id:string;employee_id:string;attendance_date:string;event_type:string;proposed_amount:string|number;currency_code:string;impact_status:string;policy_version_id:string;approval:{id:string;decided_by:string;decided_at:string}};
type Employee={id:string;employee_number:string;full_name:string};
type Item={id:string;batch_id:string;impact_id:string;calculation_run_id:string;employee_id:string;employee_number:string;attendance_date:string;event_type:string;quantity:number|null;quantity_unit:string|null;proposed_amount:string|number;currency_code:string;classification_value_id:string|null;policy_version_id:string;impact_decision_id:string;impact_approved_by:string;impact_approved_at:string;source_snapshot:Record<string,unknown>};
type Ack={id:string;outcome:string;external_reference:string;acknowledged_at:string};
type Batch={id:string;batch_reference:string;consumer_system:string;contract_version:string;item_count:number;payload_hash:string;created_at:string;acknowledgement:Ack|null};
export default function AttendancePayrollHandoffPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN",canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canExport=permissions.includes("attendance.export_financial_impacts"),canAcknowledge=permissions.includes("attendance.acknowledge_financial_handoff");
 const [eligible,setEligible]=useState<Impact[]>([]),[items,setItems]=useState<Item[]>([]),[batches,setBatches]=useState<Batch[]>([]),[employees,setEmployees]=useState<Employee[]>([]);
 const [selected,setSelected]=useState<string[]>([]),[busy,setBusy]=useState(false),[loading,setLoading]=useState(true),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [ackRefs,setAckRefs]=useState<Record<string,string>>({});
 const w=language==="KU"?{
  title:"دەرهێنانی کاریگەرییە داراییەکان بۆ Payroll",intro:"تەنها کاریگەرییە ژمێریارییە پەسەندکراوە سەربەخۆکان دەردەهێنرێن. ئەمە گرێبەستی داتای داهاتووی Payrollە؛ هیچ مووچەیەک ناگۆڕێت و هیچ سیستەمی Payrollێک پەیوەست نییە.",
  eligible:"کاریگەرییە پەسەندکراوە ئامادەکان",employee:"کارمەند",date:"بەروار",event:"ڕووداو",amount:"بڕ",select:"هەڵبژاردن",prepare:"ئامادەکردنی پاکەت",selected:"هەڵبژێردراو",none:"هیچ کاریگەرییەکی پەسەندکراو ئامادە نییە.",batches:"پاکەتەکانی دەرهێنان",reference:"ژمارەی پاکەت",count:"ژمارەی تۆمار",version:"وەشانی گرێبەست",checksum:"پشکنینی ناوەڕۆک",created:"دروستکراو",status:"دۆخ",copy:"کۆپیکردنی JSON",ack:"وەڵامی Payroll",noAck:"هێشتا وەڵام نییە",accepted:"وەرگیراوە",rejected:"ڕەتکراوەتەوە",external:"ژمارەی سەرچاوەی دەرەکی",recordAck:"تۆمارکردنی وەڵام",copied:"JSON کۆپی کرا.",saved:"پاکەتی دەرهێنان ئامادە کرا.",failed:"کردارەکە سەرکەوتوو نەبوو.",already:"ئەم کاریگەرییە پێشتر نێردراوە."
 } : language==="AR"?{
  title:"تصدير الأثر المالي إلى Payroll",intro:"يتم تصدير الآثار المالية المعتمدة بشكل مستقل فقط. هذا عقد بيانات مستقبلي لـ Payroll؛ لا يتم تعديل الرواتب ولا يوجد اتصال فعلي بنظام Payroll.",
  eligible:"الآثار المعتمدة الجاهزة",employee:"الموظف",date:"التاريخ",event:"الحدث",amount:"المبلغ",select:"تحديد",prepare:"إعداد حزمة التصدير",selected:"المحدد",none:"لا توجد آثار معتمدة جاهزة.",batches:"حزم التصدير",reference:"مرجع الحزمة",count:"عدد السجلات",version:"إصدار العقد",checksum:"بصمة المحتوى",created:"تاريخ الإنشاء",status:"الحالة",copy:"نسخ JSON",ack:"إقرار Payroll",noAck:"لا يوجد إقرار بعد",accepted:"مقبول",rejected:"مرفوض",external:"المرجع الخارجي",recordAck:"تسجيل الإقرار",copied:"تم نسخ JSON.",saved:"تم إعداد حزمة التصدير.",failed:"تعذر إكمال العملية.",already:"تم تصدير هذا الأثر مسبقاً."
 }:{
  title:"Payroll Handoff Export",intro:"Only independently approved financial impacts can be exported. This defines a future Payroll data contract; it does not change salaries and no Payroll system is connected.",
  eligible:"Eligible approved impacts",employee:"Employee",date:"Date",event:"Event",amount:"Amount",select:"Select",prepare:"Prepare export batch",selected:"Selected",none:"No approved impacts are ready for export.",batches:"Export batches",reference:"Batch reference",count:"Records",version:"Contract version",checksum:"Payload checksum",created:"Created",status:"Status",copy:"Copy JSON",ack:"Payroll acknowledgement",noAck:"No acknowledgement yet",accepted:"Accepted",rejected:"Rejected",external:"External reference",recordAck:"Record acknowledgement",copied:"JSON copied.",saved:"Export batch prepared.",failed:"The operation could not be completed.",already:"This impact was already exported."
 };
 const load=useCallback(async()=>{
  setLoading(true);setError("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{cache:"no-store"}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setEligible(j.eligibleImpacts??[]);setItems(j.items??[]);setBatches(j.batches??[]);setEmployees(j.employees??[]);}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setLoading(false);}
 },[w.failed]);
 useEffect(()=>{if(canView)void load();else setLoading(false);},[canView,load]);
 async function prepare(){
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"prepare",impact_ids:selected,idempotency_key:crypto.randomUUID()})}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setSelected([]);setNotice(w.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setBusy(false);}
 }
 async function copyBatch(batch:Batch){
  const rows=items.filter(x=>x.batch_id===batch.id);
  const payload={schema:"su-ifms.attendance.payroll-handoff",contract_version:batch.contract_version,batch_reference:batch.batch_reference,consumer_system:batch.consumer_system,item_count:batch.item_count,payload_checksum:batch.payload_hash,created_at:batch.created_at,items:rows.map(x=>({source_system:"SU-IFMS",source_table:"attendance_financial_impacts",source_id:x.impact_id,calculation_run_id:x.calculation_run_id,employee_id:x.employee_id,employee_number:x.employee_number,attendance_date:x.attendance_date,event_type:x.event_type,quantity:x.quantity,quantity_unit:x.quantity_unit,proposed_amount:x.proposed_amount,currency_code:x.currency_code,classification_value_id:x.classification_value_id,policy_version_id:x.policy_version_id,approval:{decision:"approved",decision_id:x.impact_decision_id,decided_by:x.impact_approved_by,decided_at:x.impact_approved_at,note:x.source_snapshot?.approval_note??null},source_snapshot:{impact_status:x.source_snapshot?.impact_status,base_reference:x.source_snapshot?.base_reference,rule_snapshot:x.source_snapshot?.rule_snapshot,breakdown:x.source_snapshot?.breakdown,reason:x.source_snapshot?.reason,source_created_at:x.source_snapshot?.source_created_at}}))};
  try{await navigator.clipboard.writeText(JSON.stringify(payload,null,2));setNotice(w.copied);setError("");}catch{setError(w.failed);}
 }
 async function acknowledge(batch:Batch,outcome:"accepted"|"rejected"){
  const external_reference=ackRefs[batch.id]??"";
  if(!external_reference.trim()){setError(w.external);return;}
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"acknowledge",batch_id:batch.id,outcome,external_reference,response_payload:{contract_version:batch.contract_version,batch_reference:batch.batch_reference}})}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setNotice(w.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setBusy(false);}
 }
 if(!canView)return null;
 return <section dir={rtl?"rtl":"ltr"} className="space-y-4 rounded-xl border bg-white p-4">
  <header><h4 className="font-semibold text-[#10294b]">{w.title}</h4><p className="mt-1 text-xs text-slate-600">{w.intro}</p></header>
  {error?<p role="alert" className="rounded border border-red-200 bg-red-50 p-2 text-xs text-red-700">{error}</p>:null}
  {notice?<p role="status" className="rounded border border-emerald-200 bg-emerald-50 p-2 text-xs text-emerald-800">{notice}</p>:null}
  <div className="space-y-2"><h5 className="text-sm font-semibold">{w.eligible}</h5>
   {eligible.length===0?<p className="text-xs text-slate-500">{w.none}</p>:<div className="overflow-x-auto"><table className="min-w-full text-left text-xs"><thead className="bg-slate-50"><tr><th className="p-2">{w.select}</th><th className="p-2">{w.employee}</th><th className="p-2">{w.date}</th><th className="p-2">{w.event}</th><th className="p-2">{w.amount}</th></tr></thead><tbody>{eligible.map(x=><tr key={x.id} className="border-t"><td className="p-2"><input aria-label={w.select+" "+x.id} type="checkbox" checked={selected.includes(x.id)} disabled={!canExport||busy||(!selected.includes(x.id)&&selected.length>=500)} onChange={e=>setSelected(old=>e.target.checked?[...old,x.id]:old.filter(id=>id!==x.id))}/></td><td className="p-2">{employees.find(e=>e.id===x.employee_id)?.employee_number??x.employee_id} · {employees.find(e=>e.id===x.employee_id)?.full_name??""}</td><td className="p-2">{x.attendance_date}</td><td className="p-2">{x.event_type}</td><td className="p-2">{String(x.proposed_amount)} {x.currency_code}</td></tr>)}</tbody></table></div>}
   {canExport?<button type="button" disabled={busy||selected.length===0} onClick={()=>void prepare()} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{w.prepare} ({selected.length})</button>:null}
  </div>
  <div className="space-y-2"><h5 className="text-sm font-semibold">{w.batches}</h5>
   {batches.length===0?<p className="text-xs text-slate-500">{w.none}</p>:batches.map(b=><article key={b.id} className="space-y-2 rounded-lg border p-3 text-xs">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{b.batch_reference}</strong><span>{b.acknowledgement?(b.acknowledgement.outcome==="accepted"?w.accepted:w.rejected):w.noAck}</span></div>
    <p>{w.count}: {b.item_count} · {w.version}: {b.contract_version}</p><p>{w.checksum}: <span className="font-mono">{b.payload_hash}</span></p><p>{w.created}: {new Date(b.created_at).toLocaleString()}</p>
    <div className="flex flex-wrap gap-2"><button type="button" onClick={()=>void copyBatch(b)} className="rounded border px-3 py-2">{w.copy}</button>
     {canAcknowledge&&!b.acknowledgement?<><input value={ackRefs[b.id]??""} onChange={e=>setAckRefs(old=>({...old,[b.id]:e.target.value}))} placeholder={w.external} className="min-w-0 flex-1 rounded border p-2"/><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"accepted")} className="rounded border px-3 py-2">{w.accepted}</button><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"rejected")} className="rounded border px-3 py-2">{w.rejected}</button></>:null}
    </div>
   </article>)}
  </div>
  {loading?<p className="text-xs text-slate-500">Loading…</p>:null}
 </section>;
}
