"use client";
import {useCallback,useEffect,useState} from "react";
type Period={id:string;employee_id:string;period_start:string;period_end:string;version:number;period_status:string;total_amount:string|number;currency_code:string;impact_count:number;impact_ids:string[];approval:{decision:string;decided_by:string;decided_at:string}};
type Employee={id:string;employee_number:string;full_name:string};
type Item={id:string;batch_id:string;period_id:string;period_version:number;period_start:string;period_end:string;period_decision_id:string;period_approved_by:string;period_approved_at:string;period_approval_note:string|null;impact_id:string;calculation_run_id:string;employee_id:string;employee_number:string;attendance_date:string;event_type:string;quantity:number|null;quantity_unit:string|null;proposed_amount:string|number;currency_code:string;classification_value_id:string|null;policy_version_id:string;impact_decision_id:string;impact_approved_by:string;impact_approved_at:string;impact_approval_note:string|null;source_record_id:string|null;source_event_ids:unknown;source_mode:string;source_snapshot:Record<string,unknown>};
type Ack={id:string;outcome:string;external_reference:string;acknowledged_at:string};
type Batch={id:string;batch_reference:string;consumer_system:string;contract_version:string;period_ids:string[];period_count:number;item_count:number;payload_hash:string;created_at:string;acknowledgement:Ack|null};
export default function AttendancePayrollHandoffPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN",canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canExport=permissions.includes("attendance.export_financial_impacts"),canAcknowledge=permissions.includes("attendance.acknowledge_financial_handoff");
 const [eligible,setEligible]=useState<Period[]>([]),[items,setItems]=useState<Item[]>([]),[batches,setBatches]=useState<Batch[]>([]),[employees,setEmployees]=useState<Employee[]>([]);
 const [selected,setSelected]=useState<string[]>([]),[busy,setBusy]=useState(false),[loading,setLoading]=useState(true),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [ackRefs,setAckRefs]=useState<Record<string,string>>({});
 const w=language==="KU"?{
  title:"دەرهێنانی پوختەی ماوەی دارایی بۆ Payroll",intro:"تەنها پوختەی ماوەی دارایی کە وەشانی نوێی پەسەندکراوی سەربەخۆیان هەیە دەردەهێنرێن. ئەمە گرێبەستی داتای داهاتووی Payrollە؛ هیچ مووچەیەک ناگۆڕێت و هیچ سیستەمی Payrollێک پەیوەست نییە.",
  eligible:"ماوە داراییە پەسەندکراوە ئامادەکان",employee:"کارمەند",period:"ماوە",version:"وەشان",items:"ڕووداوەکان",amount:"کۆی بڕ",select:"هەڵبژاردن",prepare:"ئامادەکردنی پاکەت",selected:"هەڵبژێردراو",none:"هیچ پوختەی ماوەی پەسەندکراوی نوێ ئامادە نییە.",batches:"پاکەتەکانی دەرهێنان",reference:"ژمارەی پاکەت",count:"ژمارەی تۆمار",periodCount:"ژمارەی ماوە",contract:"وەشانی گرێبەست",checksum:"پشکنینی تۆمارەکان",created:"دروستکراو",status:"دۆخ",copy:"کۆپیکردنی JSON",ack:"وەڵامی Payroll",noAck:"هێشتا وەڵام نییە",accepted:"وەرگیراوە",rejected:"ڕەتکراوەتەوە",external:"ژمارەی سەرچاوەی دەرەکی",recordAck:"تۆمارکردنی وەڵام",copied:"JSON کۆپی کرا.",saved:"پاکەتی دەرهێنان ئامادە کرا.",failed:"کردارەکە سەرکەوتوو نەبوو."
 } : language==="AR"?{
  title:"تصدير ملخصات الفترات المالية إلى Payroll",intro:"يتم تصدير أحدث ملخص فترة معتمد بشكل مستقل فقط. هذا عقد بيانات مستقبلي لـ Payroll؛ لا يتم تعديل الرواتب ولا يوجد اتصال فعلي بنظام Payroll.",
  eligible:"الفترات المالية المعتمدة الجاهزة",employee:"الموظف",period:"الفترة",version:"الإصدار",items:"الأحداث",amount:"الإجمالي",select:"تحديد",prepare:"إعداد حزمة التصدير",selected:"المحدد",none:"لا توجد ملخصات فترات معتمدة حديثة جاهزة.",batches:"حزم التصدير",reference:"مرجع الحزمة",count:"عدد السجلات",periodCount:"عدد الفترات",contract:"إصدار العقد",checksum:"بصمة السجلات",created:"تاريخ الإنشاء",status:"الحالة",copy:"نسخ JSON",ack:"إقرار Payroll",noAck:"لا يوجد إقرار بعد",accepted:"مقبول",rejected:"مرفوض",external:"المرجع الخارجي",recordAck:"تسجيل الإقرار",copied:"تم نسخ JSON.",saved:"تم إعداد حزمة التصدير.",failed:"تعذر إكمال العملية."
 }:{
  title:"Payroll Handoff Export",intro:"Only the latest independently approved pay-period summaries can be exported. This defines a future Payroll data contract; it does not change salaries and no Payroll system is connected.",
  eligible:"Eligible approved pay periods",employee:"Employee",period:"Period",version:"Version",items:"Events",amount:"Total",select:"Select",prepare:"Prepare export batch",selected:"Selected",none:"No latest approved period summaries are ready for export.",batches:"Export batches",reference:"Batch reference",count:"Records",periodCount:"Periods",contract:"Contract version",checksum:"Items checksum",created:"Created",status:"Status",copy:"Copy JSON",ack:"Payroll acknowledgement",noAck:"No acknowledgement yet",accepted:"Accepted",rejected:"Rejected",external:"External reference",recordAck:"Record acknowledgement",copied:"JSON copied.",saved:"Export batch prepared.",failed:"The operation could not be completed."
 };
 const load=useCallback(async()=>{
  setLoading(true);setError("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{cache:"no-store"}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setEligible(j.eligiblePeriods??[]);setItems(j.items??[]);setBatches(j.batches??[]);setEmployees(j.employees??[]);}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setLoading(false);}
 },[w.failed]);
 useEffect(()=>{
  if(!canView)return;
  let active=true;
  fetch("/api/attendance/financial-handoffs",{cache:"no-store"})
   .then(async r=>{const j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);return j;})
   .then(j=>{if(active){setEligible(j.eligiblePeriods??[]);setItems(j.items??[]);setBatches(j.batches??[]);setEmployees(j.employees??[]);}})
   .catch(e=>{if(active)setError(e instanceof Error?e.message:w.failed);})
   .finally(()=>{if(active)setLoading(false);});
  return()=>{active=false;};
 },[canView,w.failed]);
 const employeeLabel=(id:string)=>{const e=employees.find(x=>x.id===id);return e?e.employee_number+" · "+e.full_name:id;};
 async function prepare(){
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/financial-handoffs",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action:"prepare",period_ids:selected,idempotency_key:crypto.randomUUID()})}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setSelected([]);setNotice(w.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setBusy(false);}
 }
 async function copyBatch(batch:Batch){
  const rows=items.filter(x=>x.batch_id===batch.id);
  const payload={schema:"su-ifms.attendance.payroll-handoff",contract_version:batch.contract_version,batch_reference:batch.batch_reference,consumer_system:batch.consumer_system,period_count:batch.period_count,period_ids:batch.period_ids,item_count:batch.item_count,items_checksum:batch.payload_hash,created_at:batch.created_at,items:rows.map(x=>({source_system:"SU-IFMS",source_table:"attendance_financial_impacts",source_id:x.impact_id,period:{source_table:"attendance_financial_impact_periods",source_id:x.period_id,version:x.period_version,start:x.period_start,end:x.period_end,approval:{decision:"approved",decision_id:x.period_decision_id,decided_by:x.period_approved_by,decided_at:x.period_approved_at,note:x.period_approval_note}},calculation_run_id:x.calculation_run_id,employee_id:x.employee_id,employee_number:x.employee_number,attendance_date:x.attendance_date,event_type:x.event_type,quantity:x.quantity,quantity_unit:x.quantity_unit,proposed_amount:x.proposed_amount,currency_code:x.currency_code,classification_value_id:x.classification_value_id,policy_version_id:x.policy_version_id,approval:{decision:"approved",decision_id:x.impact_decision_id,decided_by:x.impact_approved_by,decided_at:x.impact_approved_at,note:x.impact_approval_note},source_snapshot:{impact_status:x.source_snapshot?.impact_status,base_reference:x.source_snapshot?.base_reference,rule_snapshot:x.source_snapshot?.rule_snapshot,breakdown:x.source_snapshot?.breakdown,reason:x.source_snapshot?.reason,source_created_at:x.source_snapshot?.source_created_at,calculation_source:x.source_snapshot?.calculation_source}}))};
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
   {eligible.length===0?<p className="text-xs text-slate-500">{w.none}</p>:<div className="overflow-x-auto"><table className="min-w-full text-left text-xs"><thead className="bg-slate-50"><tr><th className="p-2">{w.select}</th><th className="p-2">{w.employee}</th><th className="p-2">{w.period}</th><th className="p-2">{w.version}</th><th className="p-2">{w.items}</th><th className="p-2">{w.amount}</th></tr></thead><tbody>{eligible.map(x=><tr key={x.id} className="border-t"><td className="p-2"><input aria-label={w.select+" "+x.id} type="checkbox" checked={selected.includes(x.id)} disabled={!canExport||busy||(!selected.includes(x.id)&&selected.length>=100)} onChange={e=>setSelected(old=>e.target.checked?[...old,x.id]:old.filter(id=>id!==x.id))}/></td><td className="p-2">{employeeLabel(x.employee_id)}</td><td className="p-2">{x.period_start} – {x.period_end}</td><td className="p-2">v{x.version}</td><td className="p-2">{x.impact_count}</td><td className="p-2">{String(x.total_amount)} {x.currency_code}</td></tr>)}</tbody></table></div>}
   {canExport?<button type="button" disabled={busy||selected.length===0} onClick={()=>void prepare()} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{w.prepare} ({selected.length})</button>:null}
  </div>
  <div className="space-y-2"><h5 className="text-sm font-semibold">{w.batches}</h5>
   {batches.length===0?<p className="text-xs text-slate-500">{w.none}</p>:batches.map(b=><article key={b.id} className="space-y-2 rounded-lg border p-3 text-xs">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{b.batch_reference}</strong><span>{b.acknowledgement?(b.acknowledgement.outcome==="accepted"?w.accepted:w.rejected):w.noAck}</span></div>
    <p>{w.periodCount}: {b.period_count} · {w.count}: {b.item_count} · {w.contract}: {b.contract_version}</p><p>{w.checksum}: <span className="font-mono">{b.payload_hash}</span></p><p>{w.created}: {new Date(b.created_at).toLocaleString()}</p>
    <div className="flex flex-wrap gap-2"><button type="button" onClick={()=>void copyBatch(b)} className="rounded border px-3 py-2">{w.copy}</button>
     {canAcknowledge&&!b.acknowledgement?<><input value={ackRefs[b.id]??""} onChange={e=>setAckRefs(old=>({...old,[b.id]:e.target.value}))} placeholder={w.external} className="min-w-0 flex-1 rounded border p-2"/><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"accepted")} className="rounded border px-3 py-2">{w.accepted}</button><button type="button" disabled={busy} onClick={()=>void acknowledge(b,"rejected")} className="rounded border px-3 py-2">{w.rejected}</button></>:null}
    </div>
   </article>)}
  </div>
  {loading?<p className="text-xs text-slate-500">Loading…</p>:null}
 </section>;
}
