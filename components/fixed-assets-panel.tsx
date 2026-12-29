"use client";

import { opsDirection, opsError, opsLocale, opsPolicyLabel, opsStatus, opsText } from "@/src/lib/operations-copy";

import AssetLifecyclePanel from "@/components/asset-lifecycle-panel";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import { createAssetRegisterLoader, initialAssetRegister, type Asset, type AssetRegisterQuery } from "@/src/lib/fixed-asset-register";
import { localCalendarDate } from "@/src/lib/calendar-date";

type AssetPolicyOption = { value:string; label?:string; label_en?:string; label_ku?:string; label_ar?:string };
type AssetPolicy = { categories:AssetPolicyOption[]; currencies:AssetPolicyOption[]; useful_life_months:number[]; residual_value_max_percent?:number|null; require_supporting_document?:boolean|null };


function normalizeAssetPolicy(value:unknown):AssetPolicy {
  const source=value&&typeof value==="object"?value as Partial<AssetPolicy>:{};
  return {
    categories:Array.isArray(source.categories)?source.categories:[],
    currencies:Array.isArray(source.currencies)?source.currencies:[],
    useful_life_months:Array.isArray(source.useful_life_months)?source.useful_life_months.filter((n):n is number=>Number.isInteger(n)&&n>=1&&n<=1200):[],
    residual_value_max_percent:source.residual_value_max_percent??null,
    require_supporting_document:source.require_supporting_document??null,
  };
}

const today = localCalendarDate;
const emptyForm = () => ({
  asset_tag: "", asset_name: "", category: "", description: "", serial_number: "",
  acquisition_date: today(), depreciation_start_date: today(), acquisition_cost: "",
  residual_value: "", useful_life_months: "", currency_code: "", supporting_document_reference: "",
  location: "", custodian_name: "",
});

export default function FixedAssetsPanel({
  canView, canCreate, canEdit, canDispose, canViewAudit, canRequestLifecycle=false, canApproveLifecycle=false, language="EN",
}: {
  canView: boolean; canCreate: boolean; canEdit: boolean; canDispose: boolean; canViewAudit: boolean; canRequestLifecycle?:boolean; canApproveLifecycle?:boolean; language?:string;
}) {
  const [register, setRegister] = useState(() => initialAssetRegister({date:today(), search:"", page:1}, canView));
  const [registerLoader] = useState(() => createAssetRegisterLoader(register.query, setRegister));
  const {assets, query, pagination, loading, error:registerError} = register;
  const [search, setSearch] = useState("");
  const registerCopy = language === "KU" ? {search:"گەڕان بۆ موڵک بە تاگ یان ناو",empty:"هیچ موڵکێکی جێگیر لەگەڵ ئەم گەڕانەدا ناگونجێت.",asOf:"بەهای هەژمارکراو لە بەرواری",location:"شوێن دیاری نەکراوە",custodian:"بەرپرس دیاری نەکراوە"}
    : language === "AR" ? {search:"البحث عن أصل بالرقم أو الاسم",empty:"لا توجد أصول ثابتة تطابق البحث.",asOf:"التقديرات كما في",location:"لم يحدد الموقع",custodian:"لم يحدد أمين العهدة"}
    : {search:"Search assets by tag or name",empty:"No fixed assets match this search.",asOf:"Estimates as of",location:"No location",custodian:"Unassigned"};
  const [audit,setAudit]=useState<{id:string;status:"loading"|"error"|"ready";rows:{action:string;description:string;created_at:string}[]}|null>(null);
  const auditRequest=useRef<AbortController|undefined>(undefined);
  const auditCopy=language==="KU"?{loading:"مێژووی وردبینی بار دەکرێت…",empty:"هیچ تۆمارێکی وردبینی نییە.",policyError:"نەتوانرا سیاسەتی پەسەندکراوی موڵک بار بکرێت."}:language==="AR"?{loading:"جارٍ تحميل سجل التدقيق…",empty:"لا توجد سجلات تدقيق.",policyError:"تعذر تحميل سياسة الأصول المعتمدة."}:{loading:"Loading audit history…",empty:"No audit history is available.",policyError:"Unable to load approved asset policy."};
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [form, setForm] = useState(emptyForm());
  const [policyOptions,setPolicyOptions]=useState<AssetPolicy>({categories:[],currencies:[],useful_life_months:[]});
  const [policyLoadedFor,setPolicyLoadedFor]=useState("");
  const [policyFailed,setPolicyFailed]=useState(false);
  const [policyRetry,retryPolicy]=useState(0);
  const policyGeneration=useRef(0);
  function invalidatePolicy(){
    policyGeneration.current++;setPolicyLoadedFor("");setPolicyFailed(false);
    setPolicyOptions({categories:[],currencies:[],useful_life_months:[]});
  }
  const editPolicyRequest=useRef<AbortController | undefined>(undefined);
  const editSelection=useRef<string|null>(null);
  const [editPolicyOptions,setEditPolicyOptions]=useState<AssetPolicy>({categories:[],currencies:[],useful_life_months:[]});
  const [editPolicyStatus,setEditPolicyStatus]=useState<"loading"|"error"|"ready">("loading");
  const policyLoading=policyLoadedFor!==form.acquisition_date;
  const policyCopy=language==="KU"?{category:"هاوپۆل",selectCategory:"هاوپۆلی پەسەندکراو هەڵبژێرە",usefulLife:"ماوەی بەسوود (مانگ)",selectLife:"ماوەی بەسوودی پەسەندکراو هەڵبژێرە",currency:"دراو",selectCurrency:"دراوی پەسەندکراو هەڵبژێرە",document:"ژمارەی بەڵگەی پشتگیریکەر",loading:"بارکردنی سیاسەتی پەسەندکراوی موڵک…",missing:"سیاسەتی پەسەندکراوی موڵک بۆ ئەم بەرواری کڕینە ڕێکنەخراوە. پێش تۆمارکردنی موڵکی نوێ، هاوپۆل و دراو و ماوەی بەسوود لە ڕێکخستنی دامەزراوەیی دیاری و پەسەند بکە."}:language==="AR"?{category:"الفئة",selectCategory:"اختر فئة معتمدة",usefulLife:"العمر الإنتاجي (بالأشهر)",selectLife:"اختر عمراً إنتاجياً معتمداً",currency:"العملة",selectCurrency:"اختر عملة معتمدة",document:"مرجع المستند الداعم",loading:"جارٍ تحميل سياسة الأصول المعتمدة…",missing:"لا توجد سياسة أصول معتمدة لهذا التاريخ. اعتمد فئات الأصول والعملات ومدد العمر الإنتاجي في الإعدادات المؤسسية قبل تسجيل أصول جديدة."}:{category:"Category",selectCategory:"Select an approved category",usefulLife:"Useful life (months)",selectLife:"Select an approved useful life",currency:"Currency",selectCurrency:"Select an approved currency",document:"Supporting document reference",loading:"Loading approved asset policy…",missing:"An approved asset policy is not configured for this acquisition date. Configure and approve asset categories, currencies and useful-life options in Settings & Users → Institutional Configuration before registering new assets."};
  const optionLabel=(option:AssetPolicyOption)=>opsPolicyLabel(language, option);
  const [editing, setEditing] = useState<Asset | null>(null);
  const [editForm, setEditForm] = useState({ asset_name: "", category: "", description: "", serial_number: "", location: "", custodian_name: "" });

  const closeAudit=useCallback(()=>{
    auditRequest.current?.abort();auditRequest.current=undefined;setAudit(null);
  },[]);
  const load = useCallback(async (next?: AssetRegisterQuery) => {
    if (canView) {closeAudit();editPolicyRequest.current?.abort();editSelection.current=null;setEditing(null);await registerLoader.load(next);}
  }, [registerLoader, canView,closeAudit]);

  useEffect(() => {
    const date=form.acquisition_date;
    const generation=++policyGeneration.current;
    const controller=new AbortController();
    const fresh=()=>!controller.signal.aborted&&generation===policyGeneration.current;
    const timeoutId=window.setTimeout(()=>{void (async()=>{
      if(!canView||!canCreate)return;
      try{
        const response=await fetch("/api/assets/policy-options?date="+encodeURIComponent(date),{cache:"no-store",signal:controller.signal});
        const data=await response.json();
        if(!response.ok)throw new Error(data.error||"Unable to load approved asset policy.");
        if(fresh()){setPolicyOptions(normalizeAssetPolicy(data.policyOptions));setPolicyFailed(false);}
      }catch{
        if(fresh()){setPolicyOptions({categories:[],currencies:[],useful_life_months:[]});setPolicyFailed(true);}
      }finally{if(fresh())setPolicyLoadedFor(date);}
    })();},0);
    return()=>{window.clearTimeout(timeoutId);controller.abort();};
  },[form.acquisition_date,canView,canCreate,policyRetry]);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => { void load(); }, 0);
    return () => { window.clearTimeout(timeoutId); registerLoader.invalidate();auditRequest.current?.abort(); };
  }, [load, registerLoader]);

  async function create(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if(saving||policyLoading||policyFailed||!policyOptions.categories.some(option=>option.value===form.category)||!policyOptions.currencies.some(option=>option.value===form.currency_code)||!policyOptions.useful_life_months.includes(Number(form.useful_life_months)))return;
    setSaving(true); setError(""); setNotice("");
    try {
      const response = await fetch("/api/assets", {
        method: "POST", headers: { "content-type": "application/json" },
        body: JSON.stringify({ ...form, useful_life_months: Number(form.useful_life_months), supporting_document_reference:form.supporting_document_reference.trim()||null }),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to create asset.");
      setNotice("Fixed asset record created.");
      setForm(emptyForm());
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to create fixed asset.");
    } finally { setSaving(false); }
  }

  async function beginEdit(asset:Asset) {
    if(loading||registerError||saving||!assets.some(item=>item.id===asset.id))return;
    editSelection.current=asset.id;
    setEditing(asset);
    setEditForm({asset_name:asset.asset_name,category:asset.category,description:asset.description??"",serial_number:asset.serial_number??"",location:asset.location??"",custodian_name:asset.custodian_name??""});
    await loadEditPolicy(asset);
  }
  async function loadEditPolicy(asset:Asset){
    if(editSelection.current!==asset.id)return;
    editPolicyRequest.current?.abort();
    const controller=new AbortController();
    editPolicyRequest.current=controller;
    setEditPolicyOptions({categories:[],currencies:[],useful_life_months:[]});
    setEditPolicyStatus("loading");
    try{
      const response=await fetch("/api/assets/policy-options?date="+encodeURIComponent(asset.acquisition_date),{cache:"no-store",signal:controller.signal});
      const data=await response.json();
      if(!response.ok)throw new Error(data.error||"Unable to load asset policy options.");
      if(!controller.signal.aborted){setEditPolicyOptions(normalizeAssetPolicy(data.policyOptions));setEditPolicyStatus("ready");}
    }catch{if(!controller.signal.aborted)setEditPolicyStatus("error");}
  }

  async function saveEdit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!editing || saving || loading || registerError || editSelection.current!==editing.id) return;
    if(editForm.category!==editing.category&&(editPolicyStatus!=="ready"||!editPolicyOptions.categories.some(option=>option.value===editForm.category)))return;
    setSaving(true); setError(""); setNotice("");
    try {
      const response = await fetch("/api/assets", {
        method: "PATCH", headers: { "content-type": "application/json" },
        body: JSON.stringify({ id: editing.id, ...editForm }),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to update asset.");
      setNotice("Fixed asset details updated.");
      setEditing(null);
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to update asset.");
    } finally { setSaving(false); }
  }

  async function loadAudit(id:string) {
    if(!canViewAudit||loading||registerError||!assets.some(asset=>asset.id===id))return;
    auditRequest.current?.abort();
    const controller=new AbortController();
    auditRequest.current=controller;
    setAudit({id,status:"loading",rows:[]});
    const fresh=()=>auditRequest.current===controller&&!controller.signal.aborted;
    try {
      const response=await fetch("/api/assets/"+id+"/audit-history",{cache:"no-store",signal:controller.signal});
      const data=await response.json();
      if(!response.ok||!Array.isArray(data.audit_history))throw new Error();
      if(fresh())setAudit({id,status:"ready",rows:data.audit_history});
    }catch{if(fresh())setAudit({id,status:"error",rows:[]});}
  }
  function toggleAudit(id:string) {
    if(audit?.id===id){closeAudit();return;}
    void loadAudit(id);
  }

  if (!canView) {
    return <section dir={opsDirection(language)} lang={opsLocale(language)} className="rounded-xl border border-slate-200 bg-white p-6">
      <h3 className="font-bold text-[#10294b]">{opsText(language, "Fixed Asset Register")}</h3>
      <p className="mt-2 text-sm text-slate-600">{opsText(language, "Your account does not have assets.view permission.")}</p>
    </section>;
  }

  return <section dir={opsDirection(language)} lang={opsLocale(language)} className="space-y-5">
    <header className="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h3 className="text-xl font-bold text-[#10294b]">{opsText(language, "Fixed Asset Register")}</h3>
        <p className="mt-1 max-w-3xl text-sm text-slate-600">
          {opsText(language, "Asset custody and cost register with straight-line depreciation estimates. Estimates use the entered depreciation start date and are not posted to the General Ledger. Accounting treatment and disposal gains/losses require a separately approved policy and journal workflow.")}
        </p>
      </div>
      <div className="flex items-end gap-2">
        <label className="text-xs text-slate-500">{opsText(language, "Depreciation as of")}
          <input type="date" value={query.date} onChange={(event) => void load({...query,date:event.target.value,page:1})}
            className="mt-1 block rounded-md border border-slate-300 px-2 py-1.5 text-sm text-slate-700" />
        </label>
        <button type="button" onClick={() => void load()} disabled={loading}
          className="rounded-md border px-3 py-2 text-xs font-semibold disabled:opacity-50">{opsText(language, "Refresh")}</button>
      </div>
    </header>

    {registerError && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{opsError(language, registerError, "Unable to retrieve fixed assets.")}</p>}
    {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{opsError(language, error, "Unable to complete action.")}</p>}
    {notice && <p role="status" aria-live="polite" className="rounded-lg border border-green-200 bg-green-50 p-3 text-sm text-green-800">{notice === "Fixed asset record created." ? opsText(language, "Fixed asset record created.") : opsText(language, "Fixed asset details updated.")}</p>}

    {canCreate && <form onSubmit={create} className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <div><h4 className="font-bold text-[#10294b]">{opsText(language, "Register a fixed asset")}</h4>
        <p className="mt-1 text-xs text-slate-500">{opsText(language, "Enter the acquisition currency and depreciation start date. The system does not infer currency conversions.")}</p></div>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <label className="text-sm">{opsText(language, "Asset tag")}<input required maxLength={50} value={form.asset_tag} onChange={e=>setForm({...form,asset_tag:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Asset name")}<input required maxLength={200} value={form.asset_name} onChange={e=>setForm({...form,asset_name:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{policyCopy.category}<select required disabled={policyLoading||policyFailed} value={form.category} onChange={e=>setForm({...form,category:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectCategory}</option>{policyOptions.categories.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">{opsText(language, "Serial number")}<input maxLength={100} value={form.serial_number} onChange={e=>setForm({...form,serial_number:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Acquisition date")}<input required type="date" value={form.acquisition_date} onChange={e=>{invalidatePolicy();setForm({...form,acquisition_date:e.target.value,category:"",currency_code:"",useful_life_months:""});}} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Depreciation start date")}<input required type="date" value={form.depreciation_start_date} onChange={e=>setForm({...form,depreciation_start_date:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Acquisition cost")}<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={form.acquisition_cost} onChange={e=>setForm({...form,acquisition_cost:e.target.value})} className="mt-1 w-full rounded-md border p-2 font-mono"/></label>
        <label className="text-sm">{opsText(language, "Residual value")}<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={form.residual_value} onChange={e=>setForm({...form,residual_value:e.target.value})} className="mt-1 w-full rounded-md border p-2 font-mono"/></label>
        <label className="text-sm">{policyCopy.usefulLife}<select required disabled={policyLoading||policyFailed} value={form.useful_life_months} onChange={e=>setForm({...form,useful_life_months:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectLife}</option>{policyOptions.useful_life_months.map(x=><option key={x} value={String(x)}>{x}</option>)}</select></label>
        <label className="text-sm">{policyCopy.currency}<select required disabled={policyLoading||policyFailed} value={form.currency_code} onChange={e=>setForm({...form,currency_code:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectCurrency}</option>{policyOptions.currencies.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">{policyCopy.document}{policyOptions.require_supporting_document===true&&<span className="text-red-600"> *</span>}<input required={policyOptions.require_supporting_document===true} maxLength={500} value={form.supporting_document_reference} onChange={e=>setForm({...form,supporting_document_reference:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Physical location")}<input maxLength={500} value={form.location} onChange={e=>setForm({...form,location:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{opsText(language, "Custodian")}<input maxLength={200} value={form.custodian_name} onChange={e=>setForm({...form,custodian_name:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm sm:col-span-2 lg:col-span-3">{opsText(language, "Description")}<textarea maxLength={5000} rows={2} value={form.description} onChange={e=>setForm({...form,description:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
      </div>
      {policyLoading&&<p role="status" className="text-xs text-slate-500">{policyCopy.loading}</p>}
      {!policyLoading&&policyFailed&&<p role="alert" className="rounded border border-red-200 bg-red-50 p-3 text-xs text-red-800">{auditCopy.policyError} <button type="button" onClick={()=>{invalidatePolicy();retryPolicy(n=>n+1);}} className="underline">{opsText(language,"Refresh")}</button></p>}
      {!policyLoading&&!policyFailed&&(policyOptions.categories.length===0||policyOptions.currencies.length===0||policyOptions.useful_life_months.length===0)&&<p role="status" className="rounded-md border border-amber-200 bg-amber-50 p-3 text-xs text-amber-900">{policyCopy.missing}</p>}
      <button type="submit" disabled={saving||policyLoading||policyFailed||policyOptions.categories.length===0||policyOptions.currencies.length===0||policyOptions.useful_life_months.length===0} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{saving?opsText(language, "Saving…"):opsText(language, "Register asset")}</button>
    </form>}

    {editing && !loading && !registerError && <form onSubmit={saveEdit} className="space-y-3 rounded-xl border border-slate-200 bg-white p-5">
      <h4 className="font-bold text-[#10294b]">{opsText(language, "Edit")} {editing.asset_tag}</h4>
      <div className="grid gap-3 sm:grid-cols-2">
        <label className="text-sm">{opsText(language, "Asset name")}<input required maxLength={200} value={editForm.asset_name} onChange={e=>setEditForm({...editForm,asset_name:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">{opsText(language, "Category")}<select required disabled={editPolicyStatus!=="ready"} value={editForm.category} onChange={e=>setEditForm({...editForm,category:e.target.value})} className="mt-1 w-full rounded border p-2"><option value={editForm.category}>{optionLabel(editPolicyOptions.categories.find(option => option.value === editForm.category) ?? { value: editForm.category })} {opsText(language, "(current)")}</option>{editPolicyOptions.categories.filter(x=>x.value!==editForm.category).map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">{opsText(language, "Serial number")}<input maxLength={100} value={editForm.serial_number} onChange={e=>setEditForm({...editForm,serial_number:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">{opsText(language, "Location")}<input maxLength={500} value={editForm.location} onChange={e=>setEditForm({...editForm,location:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">{opsText(language, "Custodian")}<input maxLength={200} value={editForm.custodian_name} onChange={e=>setEditForm({...editForm,custodian_name:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm sm:col-span-2">{opsText(language, "Description")}<textarea maxLength={5000} rows={2} value={editForm.description} onChange={e=>setEditForm({...editForm,description:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
      </div>
      {editPolicyStatus==="loading"&&<p role="status" className="text-xs text-slate-500">{policyCopy.loading}</p>}
      {editPolicyStatus==="error"&&<p role="alert" className="text-xs text-red-700">{auditCopy.policyError} <button type="button" className="underline" onClick={()=>void loadEditPolicy(editing)}>{opsText(language,"Refresh")}</button></p>}
      {editPolicyStatus==="ready"&&editPolicyOptions.categories.length===0&&<p role="status" className="text-xs text-amber-900">{policyCopy.missing}</p>}
      <div className="flex gap-2"><button disabled={saving||(editForm.category!==editing.category&&(editPolicyStatus!=="ready"||!editPolicyOptions.categories.some(option=>option.value===editForm.category)))} className="rounded bg-[#10294b] px-4 py-2 text-sm text-white">{opsText(language, "Save details")}</button><button type="button" onClick={()=>{editPolicyRequest.current?.abort();editSelection.current=null;setEditing(null);}} className="rounded border px-4 py-2 text-sm">{opsText(language, "Cancel")}</button></div>
    </form>}



    <form onSubmit={event=>{event.preventDefault();void load({...query,search:search.trim(),page:1});}} className="flex flex-wrap items-end gap-2">
      <label className="text-sm text-slate-600">{registerCopy.search}<input type="search" value={search} maxLength={200} onChange={event=>setSearch(event.target.value)} className="mt-1 block max-w-full rounded-md border p-2"/></label>
      <button type="submit" className="rounded-md border px-3 py-2 text-sm">{opsText(language,"Search")}</button>
    </form>
    {!loading&&!registerError&&pagination&&<p role="status" className="text-xs text-slate-600">{registerCopy.asOf} <bdi>{query.date}</bdi></p>}
    <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      {loading?<p className="p-5 text-sm text-slate-500">{opsText(language, "Loading fixed asset register…")}</p>:registerError?null:assets.length===0?<p className="p-8 text-center text-sm text-slate-500">{query.search?registerCopy.empty:opsText(language, "No fixed assets have been registered.")}</p>:<table className="w-full min-w-[1100px] text-start text-sm">
        <thead><tr className="border-b bg-slate-50 text-slate-500"><th className="p-3">{opsText(language, "Asset")}</th><th className="p-3">{opsText(language, "Acquired")}</th><th className="p-3 text-right">{opsText(language, "Cost")}</th><th className="p-3 text-right">{opsText(language, "Monthly estimate")}</th><th className="p-3 text-right">{opsText(language, "Accumulated estimate")}</th><th className="p-3 text-right">{opsText(language, "Net book value")}</th><th className="p-3">{opsText(language, "Status")}</th><th className="p-3">{opsText(language, "Actions")}</th></tr></thead>
        <tbody>{assets.map(asset=><tr key={asset.id} className="border-b last:border-0 align-top">
          <td className="p-3"><p className="font-semibold text-[#10294b]">{asset.asset_tag} · {asset.asset_name}</p><p className="text-xs text-slate-500"><bdi>{asset.category}</bdi> · {asset.location||registerCopy.location}</p><p className="text-xs text-slate-500">{opsText(language, "Custodian:")} {asset.custodian_name||registerCopy.custodian}</p></td>
          <td className="p-3">{asset.acquisition_date}</td>
          <td className="p-3 text-end font-mono">{asset.currency_code} {asset.acquisition_cost}</td>
          <td className="p-3 text-end font-mono">{asset.currency_code} {asset.monthly_depreciation}</td>
          <td className="p-3 text-end font-mono">{asset.currency_code} {asset.accumulated_depreciation}</td>
          <td className="p-3 text-end font-mono">{asset.currency_code} {asset.net_book_value}</td>
          <td className="p-3"><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{opsStatus(language, asset.status)}</span></td>
          <td className="p-3"><div className="flex flex-col items-start gap-2">
            {canEdit&&asset.status==="active"&&<button type="button" onClick={()=>void beginEdit(asset)} className="text-xs font-semibold text-[#10294b] underline">{opsText(language, "Edit details")}</button>}
            {canViewAudit&&<button type="button" onClick={()=>void toggleAudit(asset.id)} className="text-xs font-semibold text-[#10294b] underline">{opsText(language, audit?.id === asset.id ? "Hide audit history" : "View audit history")}</button>}
          </div>{canViewAudit&&audit?.id===asset.id&&<div className="mt-2 max-w-64 space-y-1 text-xs text-slate-500">
            {audit.status==="loading"?<p role="status">{auditCopy.loading}</p>:audit.status==="error"?<p role="alert" className="text-red-700">{opsText(language,"Unable to load audit history.")} <button type="button" className="underline" onClick={()=>void loadAudit(asset.id)}>{opsText(language,"Refresh")}</button></p>:audit.rows.length===0?<p role="status">{auditCopy.empty}</p>:<ul>{audit.rows.map((item,index)=><li key={index}>{new Date(item.created_at).toLocaleString(opsLocale(language))} · {item.action} · {item.description}</li>)}</ul>}
          </div>}</td>
        </tr>)}</tbody>
      </table>}
    </div>
    <OperationalRegistryPager meta={pagination} language={language} loading={loading} onPage={page=>void load({...query,page})}/>
    {!registerError&&<AssetLifecyclePanel key={JSON.stringify(query)} assets={assets} language={language} canRequest={canRequestLifecycle} canDispose={canDispose}
      canApprove={canApproveLifecycle} onChange={load} />}
  </section>;
}
