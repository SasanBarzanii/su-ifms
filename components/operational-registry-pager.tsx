"use client";
import type { RegistryMeta } from "@/src/lib/operational-registry";
const copy={EN:["Previous","Next","Page","Matching records"],KU:["پێشوو","دواتر","پەڕە","تۆمارە هاوتاکان"],AR:["السابق","التالي","صفحة","السجلات المطابقة"]} as const;
export default function OperationalRegistryPager({meta,onPage,loading,language="EN"}:{meta?:RegistryMeta,onPage:(page:number)=>void,loading?:boolean,language?:string}) {
 if(!meta)return null;
 const t=copy[language as keyof typeof copy]??copy.EN;
 return <div className="mt-3 flex flex-wrap items-center gap-2 text-sm text-slate-600"><span role="status">{t[3]}: {meta.total} · {t[2]} {meta.page}</span><button type="button" className="rounded border px-3 py-1 disabled:opacity-50" disabled={loading||meta.page<=1} onClick={()=>onPage(meta.page-1)}>{t[0]}</button><button type="button" className="rounded border px-3 py-1 disabled:opacity-50" disabled={loading||!meta.has_more} onClick={()=>onPage(meta.page+1)}>{t[1]}</button></div>;
}
