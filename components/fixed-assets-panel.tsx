"use client";

import { useCallback, useEffect, useState, type FormEvent } from "react";

type AssetPolicyOption = { value:string; label?:string; label_en?:string; label_ku?:string; label_ar?:string };
type AssetPolicy = { categories:AssetPolicyOption[]; currencies:AssetPolicyOption[]; useful_life_months:number[]; residual_value_max_percent?:number|null; require_supporting_document?:boolean|null };

type Asset = {
  id: string; asset_tag: string; asset_name: string; category: string;
  description: string | null; serial_number: string | null; acquisition_date: string;
  depreciation_start_date: string; acquisition_cost: string; residual_value: string;
  useful_life_months: number; currency_code: string; location: string | null;
  custodian_name: string | null; supporting_document_reference?:string|null; status: string; disposal_date: string | null;
  disposal_proceeds: string | null; disposal_reason: string | null;
  monthly_depreciation: string; accumulated_depreciation: string; net_book_value: string;
};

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

const today = () => new Date().toISOString().slice(0, 10);
const emptyForm = () => ({
  asset_tag: "", asset_name: "", category: "", description: "", serial_number: "",
  acquisition_date: today(), depreciation_start_date: today(), acquisition_cost: "",
  residual_value: "", useful_life_months: "", currency_code: "", supporting_document_reference: "",
  location: "", custodian_name: "",
});

export default function FixedAssetsPanel({
  canView, canCreate, canEdit, canDispose, canViewAudit, language="EN",
}: {
  canView: boolean; canCreate: boolean; canEdit: boolean; canDispose: boolean; canViewAudit: boolean; language?:string;
}) {
  const [assets, setAssets] = useState<Asset[]>([]);
  const [audit, setAudit] = useState<Record<string, {action:string;description:string;created_at:string}[]>>({});
  const [auditOpen, setAuditOpen] = useState("");
  const [asOfDate, setAsOfDate] = useState(today());
  const [loading, setLoading] = useState(canView);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [form, setForm] = useState(emptyForm());
  const [policyOptions,setPolicyOptions]=useState<AssetPolicy>({categories:[],currencies:[],useful_life_months:[]});
  const [policyLoadedFor,setPolicyLoadedFor]=useState("");
  const [editPolicyOptions,setEditPolicyOptions]=useState<AssetPolicy>({categories:[],currencies:[],useful_life_months:[]});
  const policyLoading=policyLoadedFor!==form.acquisition_date;
  const policyCopy=language==="KU"?{category:"هاوپۆل",selectCategory:"هاوپۆلی پەسەندکراو هەڵبژێرە",usefulLife:"ماوەی بەسوود (مانگ)",selectLife:"ماوەی بەسوودی پەسەندکراو هەڵبژێرە",currency:"دراو",selectCurrency:"دراوی پەسەندکراو هەڵبژێرە",document:"ژمارەی بەڵگەی پشتگیریکەر",loading:"بارکردنی سیاسەتی پەسەندکراوی موڵک…",missing:"سیاسەتی پەسەندکراوی موڵک بۆ ئەم بەرواری کڕینە ڕێکنەخراوە. پێش تۆمارکردنی موڵکی نوێ، هاوپۆل و دراو و ماوەی بەسوود لە ڕێکخستنی دامەزراوەیی دیاری و پەسەند بکە."}:language==="AR"?{category:"الفئة",selectCategory:"اختر فئة معتمدة",usefulLife:"العمر الإنتاجي (بالأشهر)",selectLife:"اختر عمراً إنتاجياً معتمداً",currency:"العملة",selectCurrency:"اختر عملة معتمدة",document:"مرجع المستند الداعم",loading:"جارٍ تحميل سياسة الأصول المعتمدة…",missing:"لا توجد سياسة أصول معتمدة لهذا التاريخ. اعتمد فئات الأصول والعملات ومدد العمر الإنتاجي في الإعدادات المؤسسية قبل تسجيل أصول جديدة."}:{category:"Category",selectCategory:"Select an approved category",usefulLife:"Useful life (months)",selectLife:"Select an approved useful life",currency:"Currency",selectCurrency:"Select an approved currency",document:"Supporting document reference",loading:"Loading approved asset policy…",missing:"An approved asset policy is not configured for this acquisition date. Configure and approve asset categories, currencies and useful-life options in Settings & Users → Institutional Configuration before registering new assets."};
  const optionLabel=(option:AssetPolicyOption)=>option[("label_"+language.toLowerCase()) as "label_en"|"label_ku"|"label_ar"]??option.label??option.label_en??option.value;
  const [editing, setEditing] = useState<Asset | null>(null);
  const [editForm, setEditForm] = useState({ asset_name: "", category: "", description: "", serial_number: "", location: "", custodian_name: "" });
  const [disposing, setDisposing] = useState<Asset | null>(null);
  const [disposal, setDisposal] = useState({ disposal_date: today(), proceeds: "", reason: "" });

  const load = useCallback(async (date = asOfDate) => {
    if (!canView) return;
    setLoading(true);
    setError("");
    try {
      const response = await fetch("/api/assets?as_of_date=" + encodeURIComponent(date), { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load fixed assets.");
      setAssets(data.assets ?? []);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to load fixed assets.");
    } finally {
      setLoading(false);
    }
  }, [asOfDate, canView]);

  useEffect(() => {
    const date=form.acquisition_date;
    const timeoutId=window.setTimeout(()=>{void (async()=>{
      try{
        const response=await fetch("/api/assets/policy-options?date="+encodeURIComponent(date),{cache:"no-store"});
        const data=await response.json();
        if(!response.ok)throw new Error(data.error||"Unable to load approved asset policy.");
        setPolicyOptions(normalizeAssetPolicy(data.policyOptions));
      }catch(cause){
        setPolicyOptions({categories:[],currencies:[],useful_life_months:[]});
        setError(cause instanceof Error?cause.message:"Unable to load approved asset policy.");
      }finally{setPolicyLoadedFor(date);}
    })();},0);
    return()=>window.clearTimeout(timeoutId);
  },[form.acquisition_date]);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => { void load(); }, 0);
    return () => window.clearTimeout(timeoutId);
  }, [load]);

  async function create(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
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
    setEditing(asset);
    setEditForm({asset_name:asset.asset_name,category:asset.category,description:asset.description??"",serial_number:asset.serial_number??"",location:asset.location??"",custodian_name:asset.custodian_name??""});
    try{
      const response=await fetch("/api/assets/policy-options?date="+encodeURIComponent(asset.acquisition_date),{cache:"no-store"});
      const data=await response.json();
      if(!response.ok)throw new Error(data.error||"Unable to load asset policy options.");
      setEditPolicyOptions(normalizeAssetPolicy(data.policyOptions));
    }catch(cause){setError(cause instanceof Error?cause.message:"Unable to load asset policy options.");}
  }

  async function saveEdit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!editing) return;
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

  async function toggleAudit(id: string) {
    if (auditOpen === id) { setAuditOpen(""); return; }
    setAuditOpen(id);
    if (audit[id]) return;
    try {
      const response = await fetch("/api/assets/" + id + "/audit-history", { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load audit history.");
      setAudit((current) => ({ ...current, [id]: data.audit_history ?? [] }));
    } catch (cause) { setError(cause instanceof Error ? cause.message : "Unable to load audit history."); }
  }

  async function dispose(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!disposing) return;
    setSaving(true); setError(""); setNotice("");
    try {
      const response = await fetch("/api/assets/" + disposing.id + "/dispose", {
        method: "POST", headers: { "content-type": "application/json" },
        body: JSON.stringify(disposal),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to record disposal.");
      setNotice("Asset disposal recorded. No general-ledger journal was created.");
      setDisposing(null);
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to record disposal.");
    } finally { setSaving(false); }
  }

  if (!canView) {
    return <section className="rounded-xl border border-slate-200 bg-white p-6">
      <h3 className="font-bold text-[#10294b]">Fixed Asset Register</h3>
      <p className="mt-2 text-sm text-slate-600">Your account does not have assets.view permission.</p>
    </section>;
  }

  return <section className="space-y-5">
    <header className="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h3 className="text-xl font-bold text-[#10294b]">Fixed Asset Register</h3>
        <p className="mt-1 max-w-3xl text-sm text-slate-600">
          Asset custody and cost register with straight-line depreciation estimates. Estimates use the
          entered depreciation start date and are not posted to the General Ledger. Accounting treatment
          and disposal gains/losses require a separately approved policy and journal workflow.
        </p>
      </div>
      <div className="flex items-end gap-2">
        <label className="text-xs text-slate-500">Depreciation as of
          <input type="date" value={asOfDate} onChange={(event) => setAsOfDate(event.target.value)}
            className="mt-1 block rounded-md border border-slate-300 px-2 py-1.5 text-sm text-slate-700" />
        </label>
        <button type="button" onClick={() => void load(asOfDate)} disabled={loading}
          className="rounded-md border px-3 py-2 text-xs font-semibold disabled:opacity-50">Refresh</button>
      </div>
    </header>

    {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{error}</p>}
    {notice && <p role="status" aria-live="polite" className="rounded-lg border border-green-200 bg-green-50 p-3 text-sm text-green-800">{notice}</p>}

    {canCreate && <form onSubmit={create} className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <div><h4 className="font-bold text-[#10294b]">Register a fixed asset</h4>
        <p className="mt-1 text-xs text-slate-500">Enter the acquisition currency and depreciation start date. The system does not infer currency conversions.</p></div>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <label className="text-sm">Asset tag<input required maxLength={50} value={form.asset_tag} onChange={e=>setForm({...form,asset_tag:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Asset name<input required maxLength={200} value={form.asset_name} onChange={e=>setForm({...form,asset_name:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">{policyCopy.category}<select required value={form.category} onChange={e=>setForm({...form,category:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectCategory}</option>{policyOptions.categories.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">Serial number<input maxLength={100} value={form.serial_number} onChange={e=>setForm({...form,serial_number:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Acquisition date<input required type="date" value={form.acquisition_date} onChange={e=>setForm({...form,acquisition_date:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Depreciation start date<input required type="date" value={form.depreciation_start_date} onChange={e=>setForm({...form,depreciation_start_date:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Acquisition cost<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={form.acquisition_cost} onChange={e=>setForm({...form,acquisition_cost:e.target.value})} className="mt-1 w-full rounded-md border p-2 font-mono"/></label>
        <label className="text-sm">Residual value<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={form.residual_value} onChange={e=>setForm({...form,residual_value:e.target.value})} className="mt-1 w-full rounded-md border p-2 font-mono"/></label>
        <label className="text-sm">{policyCopy.usefulLife}<select required value={form.useful_life_months} onChange={e=>setForm({...form,useful_life_months:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectLife}</option>{policyOptions.useful_life_months.map(x=><option key={x} value={String(x)}>{x}</option>)}</select></label>
        <label className="text-sm">{policyCopy.currency}<select required value={form.currency_code} onChange={e=>setForm({...form,currency_code:e.target.value})} className="mt-1 w-full rounded-md border p-2"><option value="">{policyCopy.selectCurrency}</option>{policyOptions.currencies.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">{policyCopy.document}{policyOptions.require_supporting_document===true&&<span className="text-red-600"> *</span>}<input required={policyOptions.require_supporting_document===true} maxLength={500} value={form.supporting_document_reference} onChange={e=>setForm({...form,supporting_document_reference:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Physical location<input maxLength={500} value={form.location} onChange={e=>setForm({...form,location:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm">Custodian<input maxLength={200} value={form.custodian_name} onChange={e=>setForm({...form,custodian_name:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
        <label className="text-sm sm:col-span-2 lg:col-span-3">Description<textarea maxLength={5000} rows={2} value={form.description} onChange={e=>setForm({...form,description:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
      </div>
      {policyLoading&&<p className="text-xs text-slate-500">{policyCopy.loading}</p>}
      {!policyLoading&&(policyOptions.categories.length===0||policyOptions.currencies.length===0||policyOptions.useful_life_months.length===0)&&<p role="status" className="rounded-md border border-amber-200 bg-amber-50 p-3 text-xs text-amber-900">{policyCopy.missing}</p>}
      <button type="submit" disabled={saving||policyLoading||policyOptions.categories.length===0||policyOptions.currencies.length===0||policyOptions.useful_life_months.length===0} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{saving?"Saving…":"Register asset"}</button>
    </form>}

    {editing && <form onSubmit={saveEdit} className="space-y-3 rounded-xl border border-slate-200 bg-white p-5">
      <h4 className="font-bold text-[#10294b]">Edit {editing.asset_tag}</h4>
      <div className="grid gap-3 sm:grid-cols-2">
        <label className="text-sm">Asset name<input required maxLength={200} value={editForm.asset_name} onChange={e=>setEditForm({...editForm,asset_name:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">Category<select required value={editForm.category} onChange={e=>setEditForm({...editForm,category:e.target.value})} className="mt-1 w-full rounded border p-2"><option value={editForm.category}>{editForm.category} (current)</option>{editPolicyOptions.categories.filter(x=>x.value!==editForm.category).map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
        <label className="text-sm">Serial number<input maxLength={100} value={editForm.serial_number} onChange={e=>setEditForm({...editForm,serial_number:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">Location<input maxLength={500} value={editForm.location} onChange={e=>setEditForm({...editForm,location:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">Custodian<input maxLength={200} value={editForm.custodian_name} onChange={e=>setEditForm({...editForm,custodian_name:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm sm:col-span-2">Description<textarea maxLength={5000} rows={2} value={editForm.description} onChange={e=>setEditForm({...editForm,description:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
      </div>
      <div className="flex gap-2"><button disabled={saving} className="rounded bg-[#10294b] px-4 py-2 text-sm text-white">Save details</button><button type="button" onClick={()=>setEditing(null)} className="rounded border px-4 py-2 text-sm">Cancel</button></div>
    </form>}

    {disposing && <form onSubmit={dispose} className="space-y-3 rounded-xl border border-amber-200 bg-white p-5">
      <h4 className="font-bold text-[#10294b]">Record disposal · {disposing.asset_tag}</h4>
      <p className="text-xs text-slate-500">This records the asset as disposed. It does not create a disposal journal or calculate a gain/loss.</p>
      <div className="grid gap-3 sm:grid-cols-3">
        <label className="text-sm">Disposal date<input required type="date" value={disposal.disposal_date} onChange={e=>setDisposal({...disposal,disposal_date:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">Proceeds ({disposing.currency_code})<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={disposal.proceeds} onChange={e=>setDisposal({...disposal,proceeds:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
        <label className="text-sm">Reason<input required maxLength={2000} value={disposal.reason} onChange={e=>setDisposal({...disposal,reason:e.target.value})} className="mt-1 w-full rounded border p-2"/></label>
      </div>
      <div className="flex gap-2"><button disabled={saving} className="rounded bg-amber-700 px-4 py-2 text-sm text-white">Confirm disposal</button><button type="button" onClick={()=>setDisposing(null)} className="rounded border px-4 py-2 text-sm">Cancel</button></div>
    </form>}

    <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      {loading?<p className="p-5 text-sm text-slate-500">Loading fixed asset register…</p>:assets.length===0?<p className="p-8 text-center text-sm text-slate-500">No fixed assets have been registered.</p>:<table className="w-full min-w-[1100px] text-left text-sm">
        <thead><tr className="border-b bg-slate-50 text-slate-500"><th className="p-3">Asset</th><th className="p-3">Acquired</th><th className="p-3 text-right">Cost</th><th className="p-3 text-right">Monthly estimate</th><th className="p-3 text-right">Accumulated estimate</th><th className="p-3 text-right">Net book value</th><th className="p-3">Status</th><th className="p-3">Actions</th></tr></thead>
        <tbody>{assets.map(asset=><tr key={asset.id} className="border-b last:border-0 align-top">
          <td className="p-3"><p className="font-semibold text-[#10294b]">{asset.asset_tag} · {asset.asset_name}</p><p className="text-xs text-slate-500">{asset.category} · {asset.location||"No location"}</p><p className="text-xs text-slate-500">Custodian: {asset.custodian_name||"Unassigned"}</p></td>
          <td className="p-3">{asset.acquisition_date}</td>
          <td className="p-3 text-right font-mono">{asset.currency_code} {asset.acquisition_cost}</td>
          <td className="p-3 text-right font-mono">{asset.currency_code} {asset.monthly_depreciation}</td>
          <td className="p-3 text-right font-mono">{asset.currency_code} {asset.accumulated_depreciation}</td>
          <td className="p-3 text-right font-mono">{asset.currency_code} {asset.net_book_value}</td>
          <td className="p-3"><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{asset.status}</span></td>
          <td className="p-3"><div className="flex flex-col items-start gap-2">
            {canEdit&&asset.status==="active"&&<button type="button" onClick={()=>void beginEdit(asset)} className="text-xs font-semibold text-[#10294b] underline">Edit details</button>}
            {canDispose&&asset.status==="active"&&<button type="button" onClick={()=>{setDisposing(asset);setDisposal({disposal_date:today(),proceeds:"",reason:""});}} className="text-xs font-semibold text-amber-800 underline">Dispose</button>}
            {canViewAudit&&<button type="button" onClick={()=>void toggleAudit(asset.id)} className="text-xs font-semibold text-[#10294b] underline">{auditOpen===asset.id?"Hide":"View"} audit</button>}
          </div>{canViewAudit&&auditOpen===asset.id&&<ul className="mt-2 max-w-64 space-y-1 text-xs text-slate-500">{(audit[asset.id]??[]).map((item,index)=><li key={index}>{new Date(item.created_at).toLocaleString()} · {item.action} · {item.description}</li>)}</ul>}</td>
        </tr>)}</tbody>
      </table>}
    </div>
    <p className="text-xs text-slate-500">Straight-line estimate convention: the entered start month counts as the first full month; estimates stop at the entered useful life and are capped at depreciable cost. Confirm the University’s depreciation policy before relying on these figures for statutory reporting or journal posting.</p>
  </section>;
}
