"use client";
import {useEffect,useState} from "react";
import OperationalRegistryPager from "./operational-registry-pager";
import type {RegistryMeta} from "@/src/lib/operational-registry";
import {opsText} from "@/src/lib/operations-copy";
type Choice={id:string;label:string};
type Result={key:string;rows:Choice[];pagination?:RegistryMeta;failed:boolean};

export default function OperationalRegistrySelect({endpoint,field,kind,label,emptyLabel,value,onChange,language="EN",name,required,disabled,refreshKey=0}:{
 endpoint:string;field:"suppliers"|"purchase_orders";kind:"supplier"|"order";label:string;emptyLabel:string;value:string;onChange:(id:string)=>void;language?:string;name?:string;required?:boolean;disabled?:boolean;refreshKey?:number;
}) {
 const [search,setSearch]=useState(""),[page,setPage]=useState(1),[result,setResult]=useState<Result|null>(null),[attempt,setAttempt]=useState(0),[selected,setSelected]=useState<{scope:string;choice:Choice}|null>(null);
 const scope=JSON.stringify([endpoint,field,kind]);
 const key=JSON.stringify([scope,search,page,refreshKey,attempt,!!disabled]);
 const current=!disabled&&result?.key===key?result:null;
 const loading=!disabled&&!current,failed=current?.failed===true,rows=current?.rows??[];
 const selection=selected?.scope===scope&&selected.choice.id===value?selected.choice:null;
 // Keep a chosen value visible across pages in the *same* register, but never
 // offer a stale search result to the operator while a newer request is pending.
 const options=selection&&!rows.some(x=>x.id===selection.id)?[selection,...rows]:rows;
 useEffect(()=>{
  if(disabled)return;
  const controller=new AbortController();
  const timer=setTimeout(async()=>{
   try{
    const params=new URLSearchParams({q:search,page:String(page)});
    const response=await fetch(endpoint+(endpoint.includes("?")?"&":"?")+params,{cache:"no-store",signal:controller.signal});
    const data=await response.json();
    if(!response.ok||!Array.isArray(data[field]))throw new Error("Unable to load registry options.");
    if(!controller.signal.aborted){setResult({key,rows:data[field].map((r:{id:string;supplier_code?:string;supplier_name?:string;po_number?:string})=>({id:r.id,label:kind==="supplier"?`${r.supplier_code} · ${r.supplier_name}`:String(r.po_number)})),pagination:data.pagination,failed:false});}
   }catch{if(!controller.signal.aborted)setResult({key,rows:[],failed:true});}
  },250);
  return()=>{clearTimeout(timer);controller.abort();};
 },[endpoint,field,kind,search,page,disabled,key]);
 return <div className="space-y-1 text-sm">
  <label className="block">{label}<select required={required} disabled={disabled||loading||failed} name={name} value={value} onChange={e=>{const id=e.target.value,choice=options.find(x=>x.id===id);setSelected(choice?{scope,choice}:null);onChange(id)}} className="mt-1 w-full rounded-md border p-2"><option value="">{emptyLabel}</option>{options.map(x=><option key={x.id} value={x.id}>{x.label}</option>)}</select></label>
  <label className="block text-xs text-slate-600">{kind==="supplier"?opsText(language,"Search suppliers"):opsText(language,"Search purchase orders")}<input disabled={disabled} value={search} onChange={e=>{setSearch(e.target.value);setPage(1);setAttempt(n=>n+1)}} className="mt-1 w-full rounded-md border p-2"/></label>
  {failed&&<div role="alert" className="text-xs text-red-700"><p>{opsText(language,"Unable to load registry options.")}</p><button type="button" className="mt-1 rounded border px-2 py-1" onClick={()=>setAttempt(n=>n+1)}>{language==="KU"?"دووبارە هەوڵ بدە":language==="AR"?"إعادة المحاولة":"Retry"}</button></div>}
  {loading&&<p role="status" className="text-xs text-slate-500">{opsText(language,kind==="supplier"?"Loading suppliers…":"Loading purchase orders…")}</p>}
  {!disabled&&<OperationalRegistryPager meta={current?.pagination} language={language} loading={loading||failed} onPage={next=>{setPage(next);setAttempt(n=>n+1)}}/>}
 </div>;
}
