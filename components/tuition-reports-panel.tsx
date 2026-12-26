"use client";
import {useRef,useState} from "react";
import { studentFinanceDirection, studentFinanceError, studentFinanceText } from "@/src/lib/student-finance-ui";
import { BrandMarks, KurdistanFlag } from "@/components/brand-experience";
import { brandCopy } from "@/src/lib/brand";
import { tuitionReportColumns,tuitionReportLabels,tuitionReportNames,tuitionReportTerm,tuitionReportScope } from "@/src/lib/tuition-report-display";
type Props={language:string;canView:boolean;canExport:boolean};
export default function TuitionReportsPanel({language,canView,canExport}:Props){
 const [report,setReport]=useState("15"),[start,setStart]=useState(""),[end,setEnd]=useState(""),[year,setYear]=useState(""),[data,setData]=useState<Record<string,unknown>|null>(null),[error,setError]=useState(""),[busy,setBusy]=useState<"read"|"print"|null>(null),[submitted,setSubmitted]=useState("");
 const [scopeRevision,setScopeRevision]=useState(0);
 const revision=useRef(0),operation=useRef<"read"|"print"|null>(null);
 const idx=language==="AR"?2:language==="KU"?3:1;
 const labels=tuitionReportLabels(language);
 const print=studentFinanceText(["Print / Save PDF","چاپکردن / پاشەکەوتکردن وەک PDF","طباعة / حفظ PDF"],language);
 const errorFallback=studentFinanceText(["Unable to generate report.","ڕاپۆرت دروست نەبوو. بەروارەکان بپشکنە و دووبارە هەوڵ بدە.","تعذّر إنشاء التقرير. تحقّق من التواريخ وأعد المحاولة."],language);
 const pageError=studentFinanceText(["Too many rows to print. Narrow the date range to produce a complete document.","ڕیزەکان زۆرن بۆ چاپکردن. ماوەی بەروارەکان کەم بکەرەوە بۆ دروستکردنی بەڵگەیەکی تەواو.","عدد السجلات أكبر من حد الطباعة. ضيّق نطاق التواريخ لإنتاج مستند كامل."],language);
 const reconciliationError=studentFinanceText(["A historical increase has no verified approval link. Reconcile it before exporting.","زیادکردنێکی پێشوو بەستەری پەسەندکردنی پشتڕاستکراوەی نییە. پێش هەناردەکردن یەکی بخەرەوە.","زيادة تاريخية بلا رابط اعتماد موثّق. سوِّ السجل قبل التصدير."],language);
 const reload=studentFinanceText(["Generate the report for the selected filters before printing.","پێش چاپکردن، ڕاپۆرتەکە بە پێی فلتەرە هەڵبژێردراوەکان دروست بکە.","أنشئ التقرير وفق عوامل التصفية المحددة قبل الطباعة."],language);
 const pageLabel=studentFinanceText(["Page","لاپەڕە","صفحة"],language);
 const previous=studentFinanceText(["Previous","پێشوو","السابق"],language);
 const next=studentFinanceText(["Next","دواتر","التالي"],language);
 function filters(){
  const q=new URLSearchParams({report});
  if(start)q.set("start_date",start);
  if(end)q.set("end_date",end);
  if(year)q.set("year",year);
  return q.toString();
 }
 const selectedScope=filters();
 const loaded=data&&submitted===selectedScope?data:null;
 function changeFilter(change:()=>void){
  if(operation.current==="print")return;
  revision.current+=1;setScopeRevision(revision.current);
  change();setData(null);setSubmitted("");setError("");
 }
 async function run(page=1,scope=selectedScope){
  if(!canView||operation.current||scope!==selectedScope||scopeRevision!==revision.current)return;
  operation.current="read";
  // A refresh of the same filters is a new report attempt, not a continuation
  // of the old result. Invalidate its totals, rows and any captured print/page
  // handlers before requesting fresh evidence, including on pagination.
  const requestedRevision=++revision.current;
  setScopeRevision(requestedRevision);
  setData(null);setSubmitted("");setBusy("read");setError("");
  try{
   const params=new URLSearchParams(scope);params.set("language",language);params.set("page",String(page));
   const r=await fetch("/api/financial-reports/tuition?"+params.toString(),{cache:"no-store"}),d=await r.json();
   if(!r.ok)throw new Error(d.error||errorFallback);
   if(requestedRevision===revision.current){setData(d);setSubmitted(scope);}
  }catch(e){if(requestedRevision===revision.current)setError(studentFinanceError(e,language,errorFallback));}finally{operation.current=null;setBusy(null);}
 }
 async function openPrint(){
  if(!canView||!canExport||!loaded||operation.current||scopeRevision!==revision.current)return;
  const preview=window.open("","_blank","width=1050,height=800");
  if(!preview){setError(errorFallback);return;}
  operation.current="print";setBusy("print");setError("");
  try{
   const printScope=new URLSearchParams(submitted);printScope.set("language",language);printScope.set("format","pdf");
   const response=await fetch("/api/financial-reports/tuition?"+printScope.toString(),{cache:"no-store"});
   if(!response.ok){const detail=await response.json();setError(detail.error==="tuition_report_reconciliation_required"?reconciliationError:response.status===422?pageError:errorFallback);preview.close();return;}
   const html=await response.text();
   // Same-origin authorized document; opening the browser print dialog does not change its scope.
   preview.document.open();
   preview.document.write(html);
   preview.document.close();
   preview.opener=null;
   preview.setTimeout(()=>{preview.focus();preview.print();},350);
  }catch{preview.close();setError(errorFallback);}finally{operation.current=null;setBusy(null);}
 }
 if(!canView)return <p dir={studentFinanceDirection(language)} className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">{labels.permission}</p>;
 const rows=(loaded?.rows as Record<string,string>[]|undefined)??[],totals=(loaded?.totals as {assessed?:string;collected?:string;outstanding?:string;by_currency?:{currency:string;assessed:string|null;collected:string|null;outstanding:string|null}[]}|undefined)??{},byCurrency=totals.by_currency??[],page=Number(loaded?.page??1),count=Number(loaded?.count??0);
 const columns=[...tuitionReportColumns.map(([label,key])=>[labels[label],key]),...(
  [17,18,23].includes(Number(loaded?.report_number))?[[studentFinanceText(["Status / Movement","دۆخ / جووڵە","الحالة / الحركة"],language),"receipt_status"]]:[]),
  ...(Number(loaded?.report_number)===23?[[studentFinanceText(["Refunded","گەڕێنراوە","المسترد"],language),"refunded_amount"],[studentFinanceText(["Reversed","پێچەوانەکراوە","المعكوس"],language),"reversed_amount"]]:[])];
 return <section dir={studentFinanceDirection(language)} className="print:hidden space-y-4 rounded-xl border border-slate-200 bg-white p-5"><header className="flex flex-wrap items-center justify-between gap-4 border-b-2 border-[#d6b45a] pb-4"><div className="flex flex-wrap items-center gap-3"><BrandMarks compact language={language}/><div className="min-w-0"><p className="text-xs font-bold text-[#73591e]">{brandCopy(language).institution} · SU-IFMS</p><h2 className="mt-1 text-xl font-bold text-[#10294b]">{labels.title}</h2><p className="mt-1 text-sm text-slate-500">{labels.description}</p><p className="mt-2 text-xs italic text-slate-500">{brandCopy(language).motto}</p></div></div><KurdistanFlag language={language} className="w-8"/></header>
 {error&&<p role="alert" className="rounded bg-red-50 p-3 text-sm text-red-800">{error}</p>}
 <div className="su-report-controls grid gap-3 sm:grid-cols-2 xl:grid-cols-4"><label className="text-sm">{labels.report}<select value={report} disabled={busy==="print"} onChange={e=>changeFilter(()=>setReport(e.target.value))} className="mt-1 w-full rounded border p-2">{tuitionReportNames.map(n=><option key={n[0]} value={n[0]}>{n[idx]}</option>)}</select></label><label className="text-sm">{labels.year}<input value={year} disabled={busy==="print"} onChange={e=>changeFilter(()=>setYear(e.target.value))} placeholder="2026-2027" className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">{labels.from}<input type="date" value={start} disabled={busy==="print"} onChange={e=>changeFilter(()=>setStart(e.target.value))} className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">{labels.to}<input type="date" value={end} disabled={busy==="print"} onChange={e=>changeFilter(()=>setEnd(e.target.value))} className="mt-1 w-full rounded border p-2"/></label></div>
 <div className="su-report-controls flex flex-wrap items-center gap-3"><button onClick={()=>void run()} disabled={!!busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{busy?labels.generating:labels.generate}</button>{loaded&&canExport&&<button disabled={!!busy} type="button" onClick={()=>void openPrint()} className="rounded-lg border border-[#d6b45a] px-4 py-2 text-sm font-semibold text-[#10294b]">{print}</button>}</div>
 {!loaded&&!busy&&canExport&&<p role="status" className="text-xs text-slate-500">{reload}</p>}
 {loaded&&<>{loaded.reconciliation_required===true&&<p role="alert" className="rounded bg-amber-50 p-3 text-sm text-amber-900">{reconciliationError}</p>}<p className="text-xs text-slate-500">{tuitionReportScope(Number(loaded.report_number),language)}</p><div className="grid gap-3 sm:grid-cols-3">{[{label:labels.assessed,value:totals.assessed},{label:labels.collected,value:totals.collected},{label:labels.outstanding,value:totals.outstanding}].map(item=><div key={item.label} className="rounded-lg border p-3"><p className="text-xs text-slate-500">{item.label}</p><p className="mt-1 font-bold tabular-nums text-[#10294b]">{item.value??"—"}</p></div>)}</div>{byCurrency.length>0&&<div className="flex flex-wrap gap-3">{byCurrency.map(x=><p key={x.currency} className="rounded-lg border px-3 py-2 text-sm"><b>{x.currency}</b>{x.assessed!==null&&<> · {labels.assessed}: {x.assessed}</>}{x.collected!==null&&<> · {labels.collected}: {x.collected}</>}{x.outstanding!==null&&<> · {labels.outstanding}: {x.outstanding}</>}</p>)}</div>}<p className="text-xs text-slate-500">{rows.length} / {count} {labels.rows} · {labels.currencies}</p><div className="flex items-center gap-3"><button disabled={!!busy||page<=1} onClick={()=>void run(page-1,submitted)}>{previous}</button><span>{pageLabel} {page}</span><button disabled={!!busy||page*100>=count} onClick={()=>void run(page+1,submitted)}>{next}</button></div><div className="overflow-x-auto"><table className="w-full min-w-[750px] text-sm"><thead className="bg-slate-100"><tr>{columns.map(([h,key])=><th key={key} scope="col" className="p-2 text-start text-xs">{h}</th>)}</tr></thead><tbody className="divide-y">{rows.map((r,i)=><tr key={r.row_id??i}>{columns.map(([,key])=><td key={key} className="p-2"><bdi>{(key==="receipt_status"||key==="study_mode"?tuitionReportTerm(r[key],language):r[key])??"—"}</bdi></td>)}</tr>)}</tbody></table></div></>}
 </section>;
}
