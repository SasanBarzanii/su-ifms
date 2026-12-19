"use client";
import { useCallback, useEffect, useMemo, useState } from "react";
import { createClient } from "@/src/lib/supabase-client";

type PolicySetting = {
 id:string; setting_key:string; category:string; label:string; description:string|null;
 value_text:string|null; value_type:"text"|"number"|"boolean"|"date"|"json";
 effective_from:string|null; effective_to:string|null; version:number; status:"draft"|"active"|"superseded"|"withdrawn";
 created_by:string; created_at:string; approved_by:string|null; approved_at:string|null; approval_reference:string|null;
};
const words = {
 EN:{title:"Institutional configuration",subtitle:"Create policy settings as drafts, then activate them through separate approval. Unconfigured values remain blank.",key:"Setting key (e.g. tuition.master.rate)",category:"Category",label:"Display name",description:"Description",type:"Value type",value:"Value (leave blank until established)",from:"Effective from",to:"Effective to",reference:"Approval reference",create:"Save draft",approve:"Approve & activate",drafts:"Drafts awaiting approval",active:"Active settings",history:"Version history",none:"No settings have been configured.",blank:"Not configured",saved:"Draft saved.",activated:"Setting activated.",error:"Unable to complete the request.",separate:"The draft creator cannot approve their own change.",studentGrantTemplateTitle:"Student Grants configuration template",studentGrantTemplateHint:"Enter institution-defined option values. Each option uses value and optional English, Kurdish and Arabic labels. Each payment frequency must define requires_period. Payer compatibility maps administration-mode|funding-source to allowed payer values.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",types:{text:"Text",number:"Number",boolean:"True / false",date:"Date",json:"JSON"}},
 KU:{title:"ڕێکخستنی دامەزراوەیی",subtitle:"ڕێکخستنەکان وەک ڕەشنووس دروست دەکرێن و پاشان بە پەسەندکردنی جیاواز چالاک دەکرێن. بەها نەڕێکخراوەکان بەتاڵ دەمێننەوە.",key:"کلیلی ڕێکخستن",category:"هاوپۆل",label:"ناوی پیشاندان",description:"وەسف",type:"جۆری بەها",value:"بەها (تا دیاریکردن بەتاڵ بهێڵەرەوە)",from:"کاریگەرە لە",to:"کاریگەرە تا",reference:"ژمارەی بەڵگەی پەسەندکردن",create:"پاشەکەوتی ڕەشنووس",approve:"پەسەندکردن و چالاککردن",drafts:"ڕەشنووسە چاوەڕوانەکان",active:"ڕێکخستنە چالاکەکان",history:"مێژووی وەشان",none:"هێشتا هیچ ڕێکخستنێک دیاری نەکراوە.",blank:"ڕێکنەخراوە",saved:"ڕەشنووس پاشەکەوت کرا.",activated:"ڕێکخستن چالاک کرا.",error:"داواکارییەکە تەواو نەکرا.",separate:"دروستکەری ڕەشنووس ناتوانێت خۆی پەسەندی بکات.",studentGrantTemplateTitle:"قالبی ڕێکخستنی بەخشینی خوێندکاران",studentGrantTemplateHint:"بەهاکانی هەڵبژاردەکان لەلایەن دامەزراوەوە دیاری بکە. هەر هەڵبژاردەیەک value و ناوی ئینگلیزی، کوردی و عەرەبیی ئارەزوومەندانەی هەیە. هەر ماوەیەکی پارەدان دەبێت requires_period ـیشی دیاری بکرێت. payer_compatibility جۆری بەڕێوەبردن و سەرچاوەی دارایی بە جۆری پارەدەرە ڕێگەپێدراوەکانەوە دەبەستێتەوە.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",types:{text:"دەق",number:"ژمارە",boolean:"بەڵێ / نەخێر",date:"بەروار",json:"JSON"}},
 AR:{title:"الإعدادات المؤسسية",subtitle:"تُنشأ الإعدادات كمسودات ثم تُفعّل بموافقة منفصلة. تبقى القيم غير المحددة فارغة.",key:"مفتاح الإعداد",category:"الفئة",label:"اسم العرض",description:"الوصف",type:"نوع القيمة",value:"القيمة (اتركها فارغة حتى يتم تحديدها)",from:"ساري من",to:"ساري حتى",reference:"مرجع الموافقة",create:"حفظ المسودة",approve:"موافقة وتفعيل",drafts:"مسودات بانتظار الموافقة",active:"الإعدادات النشطة",history:"سجل الإصدارات",none:"لم يتم إعداد أي قيم بعد.",blank:"غير محدد",saved:"تم حفظ المسودة.",activated:"تم تفعيل الإعداد.",error:"تعذر إكمال الطلب.",separate:"لا يمكن لمنشئ المسودة الموافقة على تغييره.",studentGrantTemplateTitle:"قالب إعدادات منح الطلبة",studentGrantTemplateHint:"أدخل القيم التي تعتمدها المؤسسة. يحتوي كل خيار على value وتسميات اختيارية بالإنجليزية والكردية والعربية. يجب أن يحدد كل تكرار للدفع قيمة requires_period أيضاً. تربط payer_compatibility بين نمط الإدارة ومصدر التمويل وأنواع الجهات الدافعة المسموح بها.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",types:{text:"نص",number:"رقم",boolean:"نعم / لا",date:"تاريخ",json:"JSON"}}
} as const;

export default function InstitutionalPolicySettingsPanel({permissions,language="EN"}:{permissions:string[];language?:string}) {
 const t=words[language as keyof typeof words]??words.EN;
 const canView=permissions.some(x=>["policy_settings.view","policy_settings.manage","policy_settings.approve"].includes(x));
 const canManage=permissions.includes("policy_settings.manage");
 const canApprove=permissions.includes("policy_settings.approve");
 const [rows,setRows]=useState<PolicySetting[]>([]);
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(""),[message,setMessage]=useState("");
 const [settingKey,setSettingKey]=useState(""),[category,setCategory]=useState(""),[label,setLabel]=useState(""),[description,setDescription]=useState(""),[valueType,setValueType]=useState<PolicySetting["value_type"]>("text"),[value,setValue]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState("");
 const [references,setReferences]=useState<Record<string,string>>({});
 const supabase=useMemo(()=>createClient(),[]);
 const load=useCallback(async()=>{setLoading(true);setError("");try{const {data,error:rpcError}=await supabase.rpc("policy_settings_list");if(rpcError)throw rpcError;setRows((data??[]) as PolicySetting[]);}catch(e){setError(e instanceof Error?e.message:t.error);}finally{setLoading(false);}},[supabase,t.error]);
 useEffect(()=>{const timer=window.setTimeout(()=>{void load();},0);return ()=>window.clearTimeout(timer);},[load]);
 async function createDraft(event:React.FormEvent<HTMLFormElement>){event.preventDefault();setBusy(true);setError("");setMessage("");try{const {error:rpcError}=await supabase.rpc("policy_settings_create_draft",{p_setting_key:settingKey.trim(),p_category:category.trim(),p_label:label.trim(),p_description:description.trim()||null,p_value_text:value===""?null:value,p_value_type:valueType,p_effective_from:from||null,p_effective_to:to||null});if(rpcError)throw rpcError;setSettingKey("");setCategory("");setLabel("");setDescription("");setValue("");setFrom("");setTo("");setMessage(t.saved);await load();}catch(e){setError(e instanceof Error?e.message:t.error);}finally{setBusy(false);}}
 async function approve(id:string){setBusy(true);setError("");setMessage("");try{const {error:rpcError}=await supabase.rpc("policy_settings_approve",{p_setting_id:id,p_approval_reference:references[id]??""});if(rpcError)throw rpcError;setMessage(t.activated);await load();}catch(e){setError(e instanceof Error?e.message:t.error);}finally{setBusy(false);}}
 if(!canView)return <section className="rounded-xl border bg-white p-5 text-sm text-slate-600">You do not have permission to view institutional settings.</section>;
 const drafts=rows.filter(x=>x.status==="draft"),active=rows.filter(x=>x.status==="active");
 return <section className="space-y-5">
  <header><h4 className="text-lg font-bold text-[#10294b]">{t.title}</h4><p className="mt-1 text-sm text-slate-500">{t.subtitle}</p></header>
  {message&&<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{message}</p>}
  {error&&<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</p>}
  {canManage&&<form onSubmit={createDraft} className="space-y-3 rounded-xl border bg-white p-5">
   <h5 className="font-semibold text-[#10294b]">{t.create}</h5>
   <div className="grid gap-3 md:grid-cols-2">
    <input required pattern="[a-z][a-z0-9_.-]{1,159}" value={settingKey} onChange={e=>setSettingKey(e.target.value)} placeholder={t.key} className="rounded-lg border p-2 text-sm"/>
    <input required maxLength={100} value={category} onChange={e=>setCategory(e.target.value)} placeholder={t.category} className="rounded-lg border p-2 text-sm"/>
    <input required maxLength={200} value={label} onChange={e=>setLabel(e.target.value)} placeholder={t.label} className="rounded-lg border p-2 text-sm"/>
    <select value={valueType} onChange={e=>setValueType(e.target.value as PolicySetting["value_type"])} className="rounded-lg border p-2 text-sm">{(["text","number","boolean","date","json"] as const).map(x=><option key={x} value={x}>{t.types[x]}</option>)}</select>
    <textarea value={description} onChange={e=>setDescription(e.target.value)} placeholder={t.description} className="rounded-lg border p-2 text-sm md:col-span-2" rows={2}/>
    <textarea value={value} onChange={e=>setValue(e.target.value)} placeholder={t.value} className="rounded-lg border p-2 text-sm md:col-span-2" rows={2}/>
    {settingKey.trim()==="student_grants.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.studentGrantTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.studentGrantTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.studentGrantTemplate}</pre></div>}
    <label className="text-xs text-slate-600">{t.from}<input type="date" value={from} onChange={e=>setFrom(e.target.value)} className="mt-1 block w-full rounded-lg border p-2 text-sm"/></label>
    <label className="text-xs text-slate-600">{t.to}<input type="date" value={to} onChange={e=>setTo(e.target.value)} className="mt-1 block w-full rounded-lg border p-2 text-sm"/></label>
   </div>
   <button disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.create}</button>
  </form>}
  {loading?<p className="rounded-xl border bg-white p-5 text-sm text-slate-500">Loading…</p>:<>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{t.drafts}</h5>
    {drafts.length===0?<p className="text-sm text-slate-500">{t.none}</p>:<div className="space-y-3">{drafts.map(row=><article key={row.id} className="rounded-lg border p-4">
     <div className="flex flex-wrap items-start justify-between gap-2"><div><p className="font-semibold">{row.label} <span className="text-xs text-slate-500">v{row.version}</span></p><p className="text-xs text-slate-500">{row.setting_key} · {row.category}</p></div><span className="rounded-full bg-amber-50 px-2 py-1 text-xs text-amber-800">Draft</span></div>
     <p className="mt-2 text-sm">{row.value_text??t.blank}</p><p className="mt-1 text-xs text-slate-500">{row.effective_from??"—"} – {row.effective_to??"—"}</p>
     {canApprove&&<div className="mt-3 flex flex-wrap gap-2"><input value={references[row.id]??""} onChange={e=>setReferences(v=>({...v,[row.id]:e.target.value}))} placeholder={t.reference} className="min-w-0 flex-1 rounded-lg border p-2 text-sm"/><button type="button" disabled={busy||!(references[row.id]??"").trim()} onClick={()=>void approve(row.id)} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.approve}</button></div>}
    </article>)}</div>}
   </div>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{t.active}</h5>
    {active.length===0?<p className="text-sm text-slate-500">{t.none}</p>:<div className="overflow-x-auto"><table className="w-full min-w-[680px] text-sm"><thead className="bg-slate-50 text-left text-xs text-slate-500"><tr><th className="p-2">{t.label}</th><th className="p-2">{t.value}</th><th className="p-2">{t.from}</th><th className="p-2">{t.to}</th><th className="p-2">{t.reference}</th></tr></thead><tbody className="divide-y">{active.map(row=><tr key={row.id}><td className="p-2">{row.label}<span className="block text-xs text-slate-500">{row.setting_key} · v{row.version}</span></td><td className="p-2">{row.value_text}</td><td className="p-2">{row.effective_from}</td><td className="p-2">{row.effective_to??"—"}</td><td className="p-2">{row.approval_reference}</td></tr>)}</tbody></table></div>}
   </div>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{t.history}</h5><div className="space-y-2">{rows.map(row=><div key={row.id} className="flex flex-wrap justify-between gap-2 border-b py-2 text-sm"><span>{row.setting_key} · v{row.version}</span><span className="text-slate-500">{row.status} · {row.created_at.slice(0,10)}</span></div>)}</div></div>
  </>}
 </section>;
}
