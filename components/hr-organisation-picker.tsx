"use client";
import {useEffect,useState} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";
export type UnitLabel={id:string;unit_code:string;name:string;name_ku?:string|null;name_ar?:string|null};
type Language="EN"|"KU"|"AR";
export const organisationCopy={
 EN:["Search organisational units","Previous","Next","Page","Unable to load organisational units"],
 KU:["گەڕان بە یەکە ڕێکخراوەییەکان","پێشوو","دواتر","پەڕە","نەتوانرا یەکە ڕێکخراوەییەکان بار بکرێن"],
 AR:["البحث في الوحدات التنظيمية","السابق","التالي","الصفحة","تعذر تحميل الوحدات التنظيمية"],
};
export default function HrOrganisationPicker({language,value,onChange,required,className}:{language:Language;value:string;onChange:(id:string)=>void;required?:boolean;className?:string}) {
 const [query,setQuery]=useState(""),[page,setPage]=useState(1),[rows,setRows]=useState<UnitLabel[]>([]),[selected,setSelected]=useState<UnitLabel|null>(null),[more,setMore]=useState(false),[error,setError]=useState(false);
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const [loaded,setLoaded]=useState("");
 const key=JSON.stringify([query,page,value,revision]);
 const ready=loaded===key&&!error;
 const visible=ready?rows:[];
 const [search,previous,next,pageLabel,failed]=organisationCopy[language];
 const label=(x:UnitLabel)=>x.unit_code+" · "+((language==="KU"?x.name_ku:language==="AR"?x.name_ar:x.name)||x.name);
 useEffect(()=>{
  const controller=new AbortController();
  const timer=window.setTimeout(async()=>{
   try{
    const p=new URLSearchParams({page:String(page),q:query,active:"1"});if(value)p.set("selected",value);
    const res=await fetch("/api/hr/organisational-units?"+p,{signal:controller.signal,cache:"no-store"});
    if(!res.ok)throw Error();
    const d=await res.json();if(controller.signal.aborted||!isCurrent(revision))return;
    setRows(d.units??[]);setSelected(d.selected??null);setMore(d.has_more===true);setError(false);setLoaded(key);
   }catch{if(!controller.signal.aborted&&isCurrent(revision)){setError(true);setMore(false);setLoaded(key);setRows([]);}}
  },query?180:0);
  return()=>{controller.abort();window.clearTimeout(timer);};
 },[query,page,value,key,revision,isCurrent]);
 return <div className="grid gap-2">
  <input className={className} aria-label={search} placeholder={search} maxLength={200} value={query} onChange={e=>{invalidate();setQuery(e.target.value);setPage(1);}}/>
  <select className={className} required={required} value={value} disabled={!ready} onChange={e=>{if(ready&&isCurrent(revision)){invalidate();onChange(e.target.value);}}}>
   <option value="">—</option>
   {value&&!visible.some(r=>r.id===value)&&<option value={value}>{selected?.id===value?label(selected):value}</option>}
   {visible.map(r=><option key={r.id} value={r.id}>{label(r)}</option>)}
  </select>
  {loaded===key&&error&&<span role="alert">{failed}</span>}
  {(page>1||more)&&<div className="flex justify-between gap-2">
   <button type="button" disabled={!ready||page===1} onClick={()=>{invalidate();setPage(p=>p-1);}}>{previous}</button><span>{pageLabel} {page}</span><button type="button" disabled={!ready||!more} onClick={()=>{invalidate();setPage(p=>p+1);}}>{next}</button>
  </div>}
 </div>;
}
