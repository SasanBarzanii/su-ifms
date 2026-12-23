"use client";
import {useEffect,useState} from "react";
import OperationalRegistryPager from "./operational-registry-pager";
import type {RegistryMeta} from "@/src/lib/operational-registry";
import {opsText,opsError} from "@/src/lib/operations-copy";
type Choice={id:string;label:string};
export default function OperationalRegistrySelect({endpoint,field,kind,label,emptyLabel,value,onChange,language="EN",name,required,disabled,refreshKey=0}:{
 endpoint:string;field:"suppliers"|"purchase_orders";kind:"supplier"|"order";label:string;emptyLabel:string;value:string;onChange:(id:string)=>void;language?:string;name?:string;required?:boolean;disabled?:boolean;refreshKey?:number;
}) {
 const [search,setSearch]=useState(""),[page,setPage]=useState(1),[rows,setRows]=useState<Choice[]>([]),[pagination,setPagination]=useState<RegistryMeta>(),[loading,setLoading]=useState(false),[error,setError]=useState(""),[selected,setSelected]=useState<Choice|null>(null);
 useEffect(()=>{
  if(disabled)return;
  const controller=new AbortController();
  const timer=setTimeout(async()=>{
   setLoading(true);setError("");
   try{
    const params=new URLSearchParams({q:search,page:String(page)});const response=await fetch(endpoint+(endpoint.includes("?")?"&":"?")+params,{cache:"no-store",signal:controller.signal});
    const data=await response.json();if(!response.ok||!Array.isArray(data[field]))throw new Error(data.error||"Unable to load registry options.");
    if(!controller.signal.aborted){setRows(data[field].map((r:{id:string;supplier_code?:string;supplier_name?:string;po_number?:string})=>({id:r.id,label:kind==="supplier"?`${r.supplier_code} · ${r.supplier_name}`:String(r.po_number)})));setPagination(data.pagination);}
   }catch(e){if(!controller.signal.aborted){setRows([]);setPagination(undefined);setError(e instanceof Error?e.message:"Unable to load registry options.");}}
   finally{if(!controller.signal.aborted)setLoading(false);}
  },250);
  return()=>{clearTimeout(timer);controller.abort();};
 },[endpoint,field,kind,search,page,disabled,refreshKey]);
 const options=selected&&selected.id===value&&!rows.some(x=>x.id===selected.id)?[selected,...rows]:rows;
 return <div className="space-y-1 text-sm">
  <label className="block">{label}<select required={required} disabled={disabled} name={name} value={value} onChange={e=>{const id=e.target.value;setSelected(options.find(x=>x.id===id)??null);onChange(id)}} className="mt-1 w-full rounded-md border p-2"><option value="">{emptyLabel}</option>{options.map(x=><option key={x.id} value={x.id}>{x.label}</option>)}</select></label>
  <label className="block text-xs text-slate-600">{kind==="supplier"?opsText(language,"Search suppliers"):opsText(language,"Search purchase orders")}<input disabled={disabled} value={search} onChange={e=>{setSearch(e.target.value);setPage(1)}} className="mt-1 w-full rounded-md border p-2"/></label>
  {error&&<p role="alert" className="text-xs text-red-700">{opsError(language,error,"Unable to load registry options.")}</p>}
  {loading&&<p role="status" className="text-xs text-slate-500">{opsText(language,kind==="supplier"?"Loading suppliers…":"Loading purchase orders…")}</p>}
  {!disabled&&<OperationalRegistryPager meta={pagination} language={language} loading={loading} onPage={setPage}/>}
 </div>;
}
