"use client";
export default function AttendanceRegisterNav({page,more,onPage,language,busy=false}:{page:number;more:boolean;onPage:(page:number)=>void;language:"EN"|"KU"|"AR";busy?:boolean}){
 const text=language==="KU"?["پێشوو","دواتر","پەڕە"]:language==="AR"?["السابق","التالي","صفحة"]:["Previous","Next","Page"];
 if(page===1&&!more)return null;
 return <nav className="flex items-center gap-2 py-2 text-xs">
  <button type="button" disabled={busy||page===1} onClick={()=>onPage(page-1)} className="rounded border px-2 py-1 disabled:opacity-50">{text[0]}</button>
  <span>{text[2]} {page}</span>
  <button type="button" disabled={busy||!more} onClick={()=>onPage(page+1)} className="rounded border px-2 py-1 disabled:opacity-50">{text[1]}</button>
 </nav>;
}
