"use client";
import {useState} from "react";
type Props={language:string;canView:boolean};
const names=[
 ["15","Monthly tuition assessed","رسوم دراسية مستحقة شهرياً","ڕێژەی کرێی دیاریکراوی مانگانە"],
 ["16","Annual tuition assessed","الرسوم الدراسية السنوية المستحقة","ڕێژەی کرێی دیاریکراوی ساڵانە"],
 ["17","Monthly tuition collections","التحصيلات الشهرية للرسوم","کۆکردنەوەی کرێی مانگانە"],
 ["18","Annual tuition collections","التحصيلات السنوية للرسوم","کۆکردنەوەی کرێی ساڵانە"],
 ["19","Monthly outstanding balances","الأرصدة المستحقة شهرياً","باڵانسی ماوەی مانگانە"],
 ["20","Annual outstanding balances","الأرصدة المستحقة سنوياً","باڵانسی ماوەی ساڵانە"],
 ["21","Discounts and waivers","الخصومات والإعفاءات","داشکاندن و بەخشینەکان"],
 ["22","Tuition increases","زيادات الرسوم الدراسية","زیادکردنی کرێی خوێندن"],
 ["23","Installment register","سجل الأقساط والإيصالات","تۆماری قست و پسووڵەکان"]
] as const;
export default function TuitionReportsPanel({language,canView}:Props){
 const [report,setReport]=useState("15"),[start,setStart]=useState(""),[end,setEnd]=useState(""),[year,setYear]=useState(""),[data,setData]=useState<Record<string,unknown>|null>(null),[error,setError]=useState(""),[busy,setBusy]=useState(false);
 const idx=language==="AR"?2:language==="KU"?3:1;
 async function run(){setBusy(true);setError("");try{const q=new URLSearchParams({report});if(start)q.set("start_date",start);if(end)q.set("end_date",end);if(year)q.set("year",year);const r=await fetch("/api/financial-reports/tuition?"+q,{cache:"no-store"}),d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to generate report.");setData(d);}catch(e){setError(e instanceof Error?e.message:"Unable to generate report.");}finally{setBusy(false);}}
 if(!canView)return <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">Tuition report permissions are required.</p>;
 const rows=(data?.rows as Record<string,string>[]|undefined)??[],totals=(data?.totals as {assessed?:string;collected?:string;outstanding?:string;by_currency?:{currency:string;collected:string}[]}|undefined)??{},byCurrency=totals.by_currency??[];
 return <section className="space-y-4 rounded-xl border border-slate-200 bg-white p-5"><header><h2 className="text-xl font-bold text-[#10294b]">Tuition Reports</h2><p className="text-sm text-slate-500">Monthly and annual tuition assessments, collections, outstanding balances, discounts, increases and installment register.</p></header>
 {error&&<p role="alert" className="rounded bg-red-50 p-3 text-sm text-red-800">{error}</p>}
 <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4"><label className="text-sm">Report<select value={report} onChange={e=>{setReport(e.target.value);setData(null);}} className="mt-1 w-full rounded border p-2">{names.map(n=><option key={n[0]} value={n[0]}>{n[idx]}</option>)}</select></label><label className="text-sm">Academic year<input value={year} onChange={e=>setYear(e.target.value)} placeholder="2026-2027" className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">From<input type="date" value={start} onChange={e=>setStart(e.target.value)} className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">To<input type="date" value={end} onChange={e=>setEnd(e.target.value)} className="mt-1 w-full rounded border p-2"/></label></div>
 <button onClick={()=>void run()} disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{busy?"Generating…":"Generate report"}</button>
 {data&&<><div className="grid gap-3 sm:grid-cols-3">{[{label:"Assessed",value:totals.assessed},{label:"Collected",value:totals.collected},{label:"Outstanding",value:totals.outstanding}].map(item=><div key={item.label} className="rounded-lg border p-3"><p className="text-xs text-slate-500">{item.label}</p><p className="mt-1 font-bold tabular-nums text-[#10294b]">{item.value??"0"}</p></div>)}</div>{byCurrency.length>0&&<div className="flex flex-wrap gap-3">{byCurrency.map(x=><p key={x.currency} className="rounded-lg border px-3 py-2 text-sm"><b>{x.currency}</b> · {x.collected}</p>)}</div>}<p className="text-xs text-slate-500">{String(data.count??0)} rows · IQD and USD are kept separate.</p><div className="overflow-x-auto"><table className="w-full min-w-[750px] text-sm"><thead className="bg-slate-100"><tr>{["Period","Student number","Student","Department","Study mode","Installment","Amount","Paid","Outstanding","Due date"].map(h=><th key={h} className="p-2 text-left text-xs">{h}</th>)}</tr></thead><tbody className="divide-y">{rows.map((r,i)=><tr key={r.installment_id??i}>{[r.period,r.student_number,r.full_name,r.department_name,r.study_mode,r.label,r.installment_amount,r.paid_amount,r.outstanding_amount,r.due_date].map((v,j)=><td key={j} className="p-2">{v??"—"}</td>)}</tr>)}</tbody></table></div></>}
 </section>;
}