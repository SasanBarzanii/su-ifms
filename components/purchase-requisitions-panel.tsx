"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";

type Line = { description:string; unit:string; quantity:string };
type Option = { value:string; label_en?:string; label_ku?:string; label_ar?:string };
type Requisition = { id:string; reference:string; category:string; currency:string; needed_on:string; justification:string; evidence:string|null;
  lines:Line[]; decision:"approved"|"rejected"|null; decision_reference:string|null; mine:boolean; unit_name:string|null; po_number:string|null;
  purchase_order_id:string|null; policy_version:number };

const words={
  EN:{
    title:"Purchase requisitions", reference:"Reference", needed:"Needed by", department:"Organizational unit", category:"Category", currency:"Currency",
    justification:"Justification", evidence:"Supporting reference", description:"Item description", unit:"Unit", quantity:"Quantity", add:"Add line",
    remove:"Remove line", submit:"Submit requisition", previous:"Previous", next:"Next", loading:"Loading requisitions…", empty:"No requisitions found.",
    status:{approved:"Approved",rejected:"Rejected",pending:"Awaiting review"}, approve:"Approve",reject:"Reject",decision:"Decision reference",
    order:"Draft purchase order ID", link:"Link order", policy:"Policy version",
    errors:{requisition_invalid:"Check the requisition date, fields and approved options.",requisition_forbidden:"You do not have permission for this operation.",
      requisition_missing:"The requisition is unavailable.",requisition_independent:"A different person must decide this requisition.",
      requisition_conflict:"This reference, order link or decision is already in use.",requisition_incompatible:"Use your own draft order with the matching category and currency.",
      requisition_policy_required:"Approved requisition and Procurement policies are required.",requisition_failure:"The requisition could not be processed."},
  },
  KU:{
    title:"داواکارییەکانی کڕین", reference:"ژمارەی بەڵگە", needed:"بەرواری پێویستبوون", department:"یەکەی ڕێکخراوەیی", category:"پۆل", currency:"دراو",
    justification:"پاساو", evidence:"بەڵگەی پشتگیری", description:"وەسفی بابەت", unit:"یەکە", quantity:"بڕ", add:"زیادکردنی هێڵ",
    remove:"لابردنی هێڵ", submit:"پێشکەشکردنی داواکاری", previous:"پێشوو", next:"دواتر", loading:"بارکردنی داواکارییەکان…", empty:"هیچ داواکارییەک نەدۆزرایەوە.",
    status:{approved:"پەسەندکراو",rejected:"ڕەتکراوە",pending:"چاوەڕێی پێداچوونەوە"}, approve:"پەسەندکردن",reject:"ڕەتکردنەوە",decision:"بەڵگەی بڕیار",
    order:"ناسنامەی ڕەشنووسی فەرمانی کڕین", link:"بەستنەوەی فەرمان", policy:"وەشانی سیاسەت",
    errors:{requisition_invalid:"بەروار و خانەکان و هەڵبژاردە پەسەندکراوەکان بپشکنە.",requisition_forbidden:"مۆڵەتی ئەم کردارەت نییە.",
      requisition_missing:"داواکاری بەردەست نییە.",requisition_independent:"کەسێکی جیاواز دەبێت بڕیار بدات.",
      requisition_conflict:"بەڵگە، بەستنەوەی فەرمان یان بڕیار پێشتر بەکارهاتووە.",requisition_incompatible:"ڕەشنووسی فەرمانی خۆت بە هەمان پۆل و دراو بەکاربهێنە.",
      requisition_policy_required:"سیاسەتە پەسەندکراوەکانی داواکاری و کڕین پێویستن.",requisition_failure:"کاری داواکاری تەواو نەبوو."},
  },
  AR:{
    title:"طلبات الشراء الداخلية", reference:"المرجع", needed:"مطلوب بحلول", department:"الوحدة التنظيمية", category:"الفئة", currency:"العملة",
    justification:"المبرر", evidence:"المرجع الداعم", description:"وصف الصنف", unit:"الوحدة", quantity:"الكمية", add:"إضافة بند",
    remove:"إزالة بند", submit:"تقديم طلب الشراء", previous:"السابق", next:"التالي", loading:"جارٍ تحميل الطلبات…", empty:"لم تُعثر على طلبات.",
    status:{approved:"معتمد",rejected:"مرفوض",pending:"بانتظار المراجعة"}, approve:"اعتماد",reject:"رفض",decision:"مرجع القرار",
    order:"معرّف مسودة أمر الشراء", link:"ربط الأمر", policy:"إصدار السياسة",
    errors:{requisition_invalid:"تحقق من التاريخ والحقول والخيارات المعتمدة.",requisition_forbidden:"ليست لديك صلاحية لهذه العملية.",
      requisition_missing:"الطلب غير متاح.",requisition_independent:"يجب أن يقرر مستخدم آخر بشأن الطلب.",
      requisition_conflict:"المرجع أو ربط الأمر أو القرار مستخدم مسبقاً.",requisition_incompatible:"استخدم مسودة أمر أنشأتها بنفسك بالفئة والعملة المطابقتين.",
      requisition_policy_required:"تلزم سياسات معتمدة لطلبات الشراء والمشتريات.",requisition_failure:"تعذر إتمام طلب الشراء."},
  },
} as const;
const field="mt-1 block w-full rounded border border-slate-300 p-2 text-sm";
const button="rounded border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";

export default function PurchaseRequisitionsPanel({language,permissions}:{language:string;permissions:string[]}) {
  const t=words[language as keyof typeof words]??words.EN;
  const [page,setPage]=useState(1);
  const [rows,setRows]=useState<Requisition[]>([]);
  const [options,setOptions]=useState<{categories:Option[];currencies:Option[];units:{id:string;name:string}[]}>();
  const [lines,setLines]=useState([{key:"first",description:"",unit:"",quantity:""}]);
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState("");
  const [read,setRead]=useState<{page:number;status:"ready"|"failed"}>();
  const ready=read?.page===page&&read.status==="ready";
  const readFailed=read?.page===page&&read.status==="failed";
  const retry=useRef<{fingerprint:string;id:string}|null>(null);

  useEffect(()=>{
    const controller=new AbortController();
    fetch(`/api/procurement/requisitions?page=${page}`,{cache:"no-store",signal:controller.signal})
      .then(async response=>{const data=await response.json();if(!response.ok)throw new Error(data.error);
        if(controller.signal.aborted)return;setRows(data.rows);setOptions(data.options);setRead({page,status:"ready"});setError("");})
      .catch(reason=>{if(!controller.signal.aborted){setRead({page,status:"failed"});setRows([]);setError(reason.message);}});
    return ()=>controller.abort();
  },[page]);

  async function write(data:Record<string,unknown>) {
    const response=await fetch("/api/procurement/requisitions",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(data)});
    if(!response.ok)throw new Error((await response.json()).error);
    const updated=await fetch(`/api/procurement/requisitions?page=${page}`,{cache:"no-store"});
    const result=await updated.json();
    if(!updated.ok)throw new Error(result.error);
    setRows(result.rows);setRead({page,status:"ready"});
  }

  async function run(operation:()=>Promise<void>) {
    setBusy(true);setError("");
    try{await operation();}
    catch(reason){setError(reason instanceof Error?reason.message:"requisition_failure");}
    finally{setBusy(false);}
  }

  function request(event:FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form=event.currentTarget, fields=Object.fromEntries(new FormData(form));
    const data={...fields,action:"create",unit_id:fields.unit_id||null,lines:lines.map(({description,unit,quantity})=>({description,unit,quantity}))};
    const fingerprint=JSON.stringify(data);
    if(retry.current?.fingerprint!==fingerprint)retry.current={fingerprint,id:crypto.randomUUID()};
    const id=retry.current.id;
    void run(async()=>{await write({...data,request_id:id});retry.current=null;form.reset();setLines([{key:"first",description:"",unit:"",quantity:""}]);});
  }

  function act(event:FormEvent<HTMLFormElement>,id:string,link=false) {
    event.preventDefault();
    const {submitter}=event.nativeEvent as SubmitEvent;
    if(!(submitter instanceof HTMLButtonElement))return;
    const data=Object.fromEntries(new FormData(event.currentTarget));
    void run(()=>write({...data,id,action:link?"link":submitter.value}));
  }

  const keys={description:t.description,unit:t.unit,quantity:t.quantity};
  const reviewer=permissions.includes("purchase_requisitions.review");

  return <section dir={language==="EN"?"ltr":"rtl"} className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
    <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
    {error&&<p role="alert" className="text-sm text-red-700">{t.errors[error as keyof typeof t.errors]??t.errors.requisition_failure}</p>}
    {ready&&options&&permissions.includes("purchase_requisitions.create")&&permissions.includes("purchase_requisitions.view_own")&&<form onSubmit={request} className="space-y-3">
      <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
        <label>{t.reference}<input name="reference" required maxLength={120} className={field}/></label>
        <label>{t.needed}<input name="needed_on" required type="date" className={field}/></label>
        <label>{t.department}<select name="unit_id" className={field}><option value=""/>{options.units.map(unit=><option key={unit.id} value={unit.id}>{unit.name}</option>)}</select></label>
        <label>{t.category}<select name="category" required className={field}><option value=""/>{options.categories.map(option=>
          <option key={option.value} value={option.value}>{(language==="KU"?option.label_ku:language==="AR"?option.label_ar:option.label_en)??option.value}</option>)}</select></label>
        <label>{t.currency}<select name="currency" required className={field}><option value=""/>{options.currencies.map(option=><option key={option.value}>{option.value}</option>)}</select></label>
        <label>{t.evidence}<input name="evidence" maxLength={500} className={field}/></label>
      </div>
      <label className="block">{t.justification}<textarea name="justification" required maxLength={1000} className={field}/></label>
      {lines.map(line=><div key={line.key} className="grid items-end gap-2 rounded border p-2 sm:grid-cols-2 lg:grid-cols-4">
        {(Object.keys(keys) as (keyof Line)[]).map(key=><label key={key}>{keys[key]}<input required className={field}
          maxLength={key==="description"?300:key==="unit"?60:22} inputMode={key==="quantity"?"decimal":undefined} value={line[key]}
          onChange={event=>setLines(lines.map(item=>item.key===line.key?{...item,[key]:event.target.value}:item))}/></label>)}
        <button type="button" disabled={lines.length===1} className={button} onClick={()=>setLines(lines.filter(item=>item.key!==line.key))}>{t.remove}</button>
      </div>)}
      <div className="flex gap-2"><button type="button" className={button} disabled={lines.length>=100}
        onClick={()=>setLines([...lines,{key:crypto.randomUUID(),description:"",unit:"",quantity:""}])}>{t.add}</button>
        <button disabled={busy||!options.categories.length||!options.currencies.length} className={button}>{t.submit}</button></div>
    </form>}
    {!ready&&!readFailed?<p role="status" className="text-sm">{t.loading}</p>:ready&&rows.length===0&&<p className="text-sm">{t.empty}</p>}
    {ready&&rows.slice(0,50).map(row=><article key={row.id} className="space-y-1 rounded border p-3 text-sm">
      <h4 className="font-semibold"><bdi>{row.reference}</bdi> · {t.status[row.decision??"pending"]}</h4>
      <p><bdi>{row.needed_on} · {row.category} · {row.currency} {row.unit_name}</bdi> · {t.policy} {row.policy_version}</p>
      <p>{row.justification}</p>
      {row.evidence&&<p>{t.evidence} <bdi>{row.evidence}</bdi></p>}
      <ul>{row.lines.map((line,index)=><li key={index}><bdi>{line.description} · {line.quantity} {line.unit}</bdi></li>)}</ul>
      {row.decision_reference&&<p>{t.decision} <bdi>{row.decision_reference}</bdi></p>}
      {row.po_number&&<p>{t.order} <bdi>{row.po_number}</bdi></p>}
      {!row.decision&&!row.mine&&reviewer&&<form onSubmit={event=>act(event,row.id)} className="flex flex-wrap items-end gap-2">
        <label>{t.decision}<input name="reference" required maxLength={160} className={field}/></label>
        <button value="approved" disabled={busy} className={button}>{t.approve}</button>
        <button value="rejected" disabled={busy} className={button}>{t.reject}</button>
      </form>}
      {row.decision==="approved"&&!row.purchase_order_id&&reviewer&&permissions.includes("procurement.create")&&<form onSubmit={event=>act(event,row.id,true)} className="flex flex-wrap items-end gap-2">
        <label>{t.order}<input name="order_id" required dir="ltr" className={field}/></label>
        <button disabled={busy} className={button}>{t.link}</button>
      </form>}
    </article>)}
    <div className="flex gap-2">
      <button className={button} disabled={busy||!ready||page===1} onClick={()=>setPage(page-1)}>{t.previous}</button>
      <button className={button} disabled={busy||!ready||rows.length<=50||page>=2001} onClick={()=>setPage(page+1)}>{t.next}</button>
    </div>
  </section>;
}
