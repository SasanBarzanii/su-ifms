"use client";

import WorkforceEmployeePicker from "@/components/workforce-employee-picker";

type Language = "EN" | "KU" | "AR";
type Props = {
  language: Language; page: number; employee: string; pending: boolean; hasMore: boolean;
  onPage: (page:number)=>void; onEmployee:(employee:string)=>void; onPending?:(pending:boolean)=>void; showEmployee?:boolean;
};
const copy = {
  EN:["Filter history by employee","Pending decisions only","Previous","Next","Page","Clear filter"],
  KU:["پاڵاوتنی مێژوو بە کارمەند","تەنها بڕیارە چاوەڕوانەکان","پێشوو","دواتر","پەڕە","پاککردنەوەی پاڵاوتە"],
  AR:["تصفية السجل حسب الموظف","القرارات المعلقة فقط","السابق","التالي","الصفحة","مسح التصفية"],
};
export function hrHistoryQuery(page:number,employee:string,pending:boolean) {
  const params=new URLSearchParams({page:String(page),pending:pending?"1":"0"});
  if(employee)params.set("employee",employee);
  return "?"+params;
}
export default function HrHistoryControls({language,page,employee,pending,hasMore,onPage,onEmployee,onPending,showEmployee=true}:Props) {
  const [filter,pendingLabel,previous,next,pageLabel,clear]=copy[language];
  return <div className="grid gap-2 rounded-lg border border-slate-200 p-3 text-sm">
    {showEmployee&&<div className="font-medium">{filter}</div>}
    {showEmployee&&<WorkforceEmployeePicker language={language} value={employee} onChange={onEmployee} includeArchived />}
    {showEmployee&&employee&&<button type="button" onClick={()=>onEmployee("")} className="rounded border px-3 py-1">{clear}</button>}
    {onPending&&<label className="flex items-center gap-2"><input type="checkbox" checked={pending} onChange={e=>onPending(e.target.checked)}/>{pendingLabel}</label>}
    <div className="flex flex-wrap items-center justify-between gap-2">
      <button type="button" disabled={page<=1} className="rounded border px-3 py-1 disabled:opacity-50" onClick={()=>onPage(page-1)}>{previous}</button>
      <span>{pageLabel} {page}</span>
      <button type="button" disabled={!hasMore} className="rounded border px-3 py-1 disabled:opacity-50" onClick={()=>onPage(page+1)}>{next}</button>
    </div>
  </div>;
}
