"use client";

import { useState } from "react";
import { GROUPS,REPORT_CATALOG } from "@/src/lib/reports/catalog";
import { mayReadRegister,reportRegisters,tReport } from "@/src/lib/reporting-workspace";

const copy={
 title:["Original report catalogue (63)","پێڕستی سەرەتاییی ڕاپۆرتەکان (٦٣)","دليل التقارير الأصلي (63)"],
 search:["Find by name or number","بە ناو یان ژمارە بگەڕێ","ابحث بالاسم أو الرقم"],
 open:["Open current report","ڕاپۆرتی ئێستا بکەرەوە","فتح التقرير الحالي"],
 restricted:["Permission required","دەسەڵات پێویستە","تتطلب صلاحية"],
 tuition:["Open Tuition reports","ڕاپۆرتەکانی کرێی خوێندن بکەرەوە","فتح تقارير الرسوم الدراسية"],
 noSource:["Not ready for this report title","بۆ ئەم ناونیشانە ئامادە نییە","غير جاهز لهذا العنوان"],
 original:["Original requested title","ناونیشانی داواکراوی سەرەتایی","العنوان الأصلي المطلوب"],
} as const;

export default function FinancialCatalogue({language,permissions,onOpen}:{language:string;permissions:string[];onOpen:(n:number)=>void}) {
 const [query,setQuery]=useState("");
 const lang=language==="KU"?"ckb":language==="AR"?"ar":"en";
 const t=(k:keyof typeof copy)=>tReport(copy[k],language);
 const filters=query.trim().toLocaleLowerCase().split(/\s+/);
 const tuition=([15,16,17,19] as number[]);
 const tuitionView=["reports.view","reports.view_student_finance","student_finance.view","tuition.view"].every(x=>permissions.includes(x));
 const need:Record<number,readonly [string,string,string]>={
  2:["Certified opening balances, fund classifications and approved statement mapping are still required.","باڵانسی سەرەتایی و نەخشەی ڕاپۆرتی پەسەندکراو پێویستن.","يلزم اعتماد الأرصدة الافتتاحية وتصنيف الصناديق وربط القوائم."],
  3:["Approved cash and cash-equivalent mapping, activity classifications and cash reconciliation are still required.","نەخشەی نەقد و پۆلی چالاکی و یەکلاکەرەوەی نەقد پێویستن.","يلزم ربط النقد وما يعادله وتصنيفات الأنشطة وتسوية النقد المعتمدة."],
  29:["Use supplier payment records for settlement activity. A complete payable balance also requires historical invoice and correction reconciliation.","تۆمارەکانی پارەدان بۆ یەکلاکەرەوە بەکاربهێنە؛ باڵانس پێویستی بە مێژووی فاکتور و ڕاستکردنەوە هەیە.","استخدم سجلات المدفوعات للتسوية. يتطلب رصيد الذمم الكامل مطابقة الفواتير والتصحيحات التاريخية."],
  40:["Payroll records exist; a University-approved mapping from component codes to benefits and allowances is still required.","تۆماری مووچە هەیە؛ نەخشەی پەسەندکراوی سوود و پاداشت پێویستە.","توجد سجلات رواتب؛ يلزم ربط معتمد لرموز المكونات بالمزايا والبدلات."],
  42:["Payroll records exist; a University-approved overtime component mapping is still required.","تۆماری مووچە هەیە؛ نەخشەی پەسەندکراوی کاری زیادە پێویستە.","توجد سجلات رواتب؛ يلزم ربط معتمد لمكونات العمل الإضافي."],
 };
 return <details className="mt-4 rounded-lg border border-slate-200 p-3">
   <summary className="cursor-pointer font-semibold">{t("title")}</summary>
   <label className="mt-3 block text-sm">{t("search")}<input className="w-full rounded-lg border border-slate-300 p-2" value={query} onChange={e=>setQuery(e.target.value)} /></label>
   <ul className="mt-3 max-h-96 space-y-2 overflow-y-auto">
    {REPORT_CATALOG.filter(entry=>filters.every(term=>`${entry.number} ${entry.title.en} ${entry.title[lang]}`.toLocaleLowerCase().includes(term))).map(entry=>{
      const register=reportRegisters.find(r=>r.n===entry.number);
      return <li key={entry.id} className="rounded-md border border-slate-100 p-2 text-sm">
       <span className="block text-xs text-slate-600">{GROUPS[entry.group][lang]} · {t("original")}</span>
       <strong><bdi>#{String(entry.number).padStart(2,"0")}</bdi> {entry.title[lang]}</strong>
       {register
         ? mayReadRegister(register,permissions)
           ? <button type="button" className="mt-1 block text-start font-semibold text-blue-800 underline" onClick={()=>onOpen(register.n)}>{t("open")}: {tReport(register.name,language)}</button>
           : <span className="block text-xs">{t("restricted")}</span>
         : tuition.includes(entry.number)
          ? tuitionView ? <a href="#tuition-registers" className="block font-semibold text-blue-800 underline">{t("tuition")}</a> : <span className="block text-xs">{t("restricted")}</span>
          : <div className="mt-1 text-xs text-slate-700"><span className="font-semibold">{t("noSource")}: </span>
             {need[entry.number]?tReport(need[entry.number],language):entry.dependencies.map(x=>x[lang]).join(" · ")}
            </div>}
      </li>;
    })}
   </ul>
  </details>;
}
