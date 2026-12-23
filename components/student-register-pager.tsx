"use client";
import { studentFinanceText } from "@/src/lib/student-finance-ui";
import { studentRegisterPageSize } from "@/src/lib/student-register-pagination";

export default function StudentRegisterPager({page,count,language,onPage,busy=false}:{page:number;count:number;language:string;onPage:(n:number)=>void;busy?:boolean}){
 const pageCount=Math.max(1,Math.ceil(count/studentRegisterPageSize));
 const first=count===0||page>pageCount?0:(page-1)*studentRegisterPageSize+1;
 const last=first===0?0:Math.min(page*studentRegisterPageSize,count);
 const previous=studentFinanceText(["Previous","پێشوو","السابق"],language);
 const next=studentFinanceText(["Next","دواتر","التالي"],language);
 const pages=studentFinanceText(["Page","لاپەڕە","صفحة"],language);
 return <div className="flex flex-wrap items-center justify-between gap-2 px-2 py-3 text-xs text-slate-600">
  <span role="status"><bdi>{first}–{last} / {count}</bdi> · {pages} <bdi>{page} / {pageCount}</bdi></span>
  <div className="flex gap-2">
   <button type="button" disabled={busy||page<=1} onClick={()=>onPage(Math.min(page-1,pageCount))} className="rounded border px-3 py-1 disabled:opacity-40">{previous}</button>
   <button type="button" disabled={busy||page>=pageCount} onClick={()=>onPage(page+1)} className="rounded border px-3 py-1 disabled:opacity-40">{next}</button>
  </div>
 </div>;
}
