"use client";

import { useRef, useState, type FormEvent } from "react";
import ExecutiveDashboardOverview, { type DashboardTarget } from "@/components/executive-dashboard-overview";
import { tReport,reportFields } from "@/src/lib/reporting-workspace";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";

const labels={
 title:["Posted financial activity","جوڵەی داراییی تۆمارکراو","الحركة المالية المرحلة"],
 unavailable:["Accounting access is required to see financial figures.","بۆ بینینی ژمارە داراییەکان دەسەڵاتی ژمێریاری پێویستە.","يلزم إذن المحاسبة لعرض الأرقام المالية."],
 note:["Select the date range to see confirmed ledger movements. No currency is assumed for historical entries.","مەودای بەروار هەڵبژێرە بۆ بینینی جوڵەی پشتڕاستکراوی دەفتەر. دراوی تۆمارە مێژووییەکان مەزەندە ناکرێت.","اختر النطاق الزمني لعرض حركة الدفتر المؤكدة. لا تُفترض عملة للقيود التاريخية."],
 load:["Show activity","پیشاندانی جوڵە","عرض الحركة"], loading:["Loading…","بارکردن…","جارٍ التحميل…"],
 invalid:["Choose a date range of up to 366 days.","مەودایەکی تا ٣٦٦ ڕۆژ هەڵبژێرە.","اختر نطاقاً زمنياً لا يتجاوز 366 يوماً."],
 failed:["The accounting dashboard is currently unavailable.","داشبۆردی ژمێریاری لە ئێستادا بەردەست نییە.","لوحة المحاسبة غير متاحة حالياً."],
 empty:["No posted journals in this range.","هیچ ڕۆژنامەیەکی گوازراو لەم ماوەیەدا نییە.","لا توجد قيود مرحلة في هذا النطاق."],
 revenue:["Posted revenue","داهاتی تۆمارکراو","الإيرادات المرحلة"],
 expenses:["Posted expenses","خەرجیی تۆمارکراو","المصروفات المرحلة"],
 posted_journals:["Posted journals","ڕۆژنامە گوازراوەکان","القيود المرحلة"],
 submitted_journals:["Submitted journals","ڕۆژنامە نێردراوەکان","القيود المقدمة"],
 month:["Month","مانگ","الشهر"],
 ledgerLink:["Open General Ledger","کردنەوەی دەفتەری گشتی","فتح دفتر الأستاذ العام"],
} as const;
type Summary={revenue:string;expenses:string;debit:string;credit:string;posted_journals:number;submitted_journals:number;months:{month:string;revenue:string;expenses:string}[]};
const cards=["revenue","expenses","posted_journals","submitted_journals"] as const;

export default function ExecutiveDashboardPanel({language,permissions,onNavigate}:{
 language:string; permissions:readonly string[]; onNavigate?:(target:DashboardTarget)=>void;
}) {
 const canViewAccounting=permissions.includes("accounting.view");
 const t=(k:keyof typeof labels)=>tReport(labels[k],language);
 const [start,setStart]=useState(""),[end,setEnd]=useState("");
 const [data,setData]=useState<Summary|null>(null);
 const [error,setError]=useState<"invalid"|"failed"|null>(null);
 const [busy,setBusy]=useState(false);
 const sequence=useRef(0);
 function reset(){sequence.current++;setData(null);setError(null);setBusy(false);}
 async function fetchSummary(e:FormEvent<HTMLFormElement>){
  e.preventDefault();const id=++sequence.current;setBusy(true);setData(null);setError(null);
  try{
   const search=new URLSearchParams({start_date:start,end_date:end});
   const resp=await fetch("/api/dashboard/summary?"+search,{cache:"no-store"});
   if(!resp.ok){if(id===sequence.current)setError(resp.status===400?"invalid":"failed");return;}
   const {summary}=await resp.json() as {summary?:Summary};
   if(id===sequence.current){if(summary&&Array.isArray(summary.months))setData(summary);else setError("failed");}
  }catch{if(id===sequence.current)setError("failed");}finally{if(id===sequence.current)setBusy(false);}
 }
 return <div {...workspaceLanguage(language)} className="min-w-0 space-y-5">
  <ExecutiveDashboardOverview language={language} permissions={permissions} onNavigate={onNavigate} />
  <section className="min-w-0 rounded-xl border border-slate-200 bg-white p-4 sm:p-6" aria-label={t("title")}>
  <h3 className="text-lg font-bold text-[#10294b]">{t("title")}</h3>
  {!canViewAccounting?<p className="mt-3 text-sm text-slate-600">{t("unavailable")}</p>:<>
   <p className="mt-2 text-sm text-slate-600">{t("note")}</p>
   <form onSubmit={fetchSummary} className="mt-4 grid gap-3 md:grid-cols-3">
    <label className="min-w-0 text-sm">{tReport(reportFields.start_date,language)}<input className="w-full rounded-lg border border-slate-300 bg-white px-3 py-2" type="date" value={start} max={end||undefined} onChange={e=>{reset();setStart(e.target.value);}} required /></label>
    <label className="min-w-0 text-sm">{tReport(reportFields.end_date,language)}<input className="w-full rounded-lg border border-slate-300 bg-white px-3 py-2" type="date" value={end} min={start||undefined} onChange={e=>{reset();setEnd(e.target.value);}} required /></label>
    <button className="self-end rounded-lg bg-[#10294b] px-3 py-2 font-semibold text-white disabled:opacity-50" disabled={busy}>{busy?t("loading"):t("load")}</button>
   </form>
   {error&&<p role="alert" className="mt-3 text-sm text-red-800">{t(error)}</p>}
   {data&&<div className="mt-5">
    <dl className="grid grid-cols-2 gap-3 xl:grid-cols-4">{cards.map(k=><div key={k} className="min-w-0 rounded-lg bg-slate-50 p-3"><dt className="text-sm text-slate-600">{t(k)}</dt><dd className="break-all font-bold"><bdi>{data[k]}</bdi></dd></div>)}</dl>
    {data.posted_journals===0?<p className="mt-3 text-sm">{t("empty")}</p>:<div className="mt-4 max-w-full overflow-x-auto">
      <table className="min-w-full whitespace-nowrap text-sm"><thead><tr>{(["month","revenue","expenses"] as const).map(k=><th className="px-3 py-2 text-start" key={k} scope="col">{t(k)}</th>)}</tr></thead><tbody>
       {data.months.map(m=><tr className="border-t border-slate-200" key={m.month}>{(["month","revenue","expenses"] as const).map(k=><td className="px-3 py-2" key={k}><bdi>{m[k]}</bdi></td>)}</tr>)}
      </tbody></table>
     </div>}
   </div>}
   {onNavigate && <button type="button" onClick={() => onNavigate("General Ledger")} className="mt-4 block min-h-10 w-fit rounded-md px-1 py-2 text-start text-sm font-semibold text-[#193b66] underline underline-offset-4">{t("ledgerLink")}</button>}
  </>}
 </section></div>;
}
