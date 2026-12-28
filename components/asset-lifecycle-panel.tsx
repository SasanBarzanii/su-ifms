"use client";

import Link from "next/link";
import { useRef, useState, type FormEvent } from "react";

type Action = "capitalize" | "transfer" | "depreciate" | "dispose";
type LifecycleRequest = { id:string; action:Action; event_date:string; decision:"approved"|"rejected"|null; decision_reference:string|null;
  policy_version:number; mine:boolean; asset_maker:boolean; payload:{ evidence?:string; location?:string; custodian?:string; clear_location?:boolean; clear_custodian?:boolean; proceeds?:string; reason?:string } };
type AssetLifecycle = { id:string; tag:string; currency:string; status:string; capitalized:boolean; acquisition_date:string;
  depreciate_from:string|null; acquisition_cost:string; accumulated:string; requests:LifecycleRequest[];
  depreciation:{ id:string; month:string; event_date:string; amount:string; accumulated:string; journal_id:string|null; journal_status:"draft"|"submitted"|"posted"|null }[] };

const words = {
  EN: {
    title:"Fixed asset lifecycle", asset:"Fixed asset", open:"Open asset", working:"Working…", date:"Effective date", operation:"Operation",
    evidence:"Supporting evidence reference", reference:"Decision reference", location:"New location", custodian:"New custodian",
    keepCustody:"Leave a field blank to keep its current value.", clearLocation:"Clear the location", clearCustodian:"Clear the custodian",
    reason:"Disposal reason", proceeds:"Disposal proceeds", request:"Submit request", start:"Depreciation starts",
    accrued:"Approved depreciation", depreciation:"Depreciation history", capitalized:"Capitalized", pending:"Pending decision",
    registered:"Registered", disposed:"Disposed", requests:"Lifecycle requests", approved:"Approved", rejected:"Rejected", approve:"Approve", reject:"Reject",
    journal:"Journal", posting:{draft:"Draft",submitted:"Submitted",posted:"Posted"}, policy:"Policy version",
    ops:{capitalize:"Capitalize",transfer:"Transfer custody",depreciate:"Record monthly depreciation",dispose:"Dispose"},
    errors:{asset_forbidden:"You do not have permission for this action.",asset_missing:"The asset or request is unavailable.",
      asset_invalid:"Check the asset request fields.",asset_policy_required:"An approved effective asset lifecycle policy is required.",
      asset_independent:"An independent reviewer must decide this request.",asset_financial_terms_locked:"Capitalized financial terms are locked.",
      asset_request_conflict:"A pending request exists or the asset changed. Reload the asset.",
      asset_transition:"The requested action is unavailable for the asset's status or date.",
      asset_capitalization_limit:"Check the acquisition date and capitalization threshold.",
      asset_evidence_required:"Enter the required supporting evidence reference.",
      asset_depreciation_period:"Record eligible months in order. Use the month-end date for a depreciation request.",
      asset_failure:"Could not complete the asset operation."},
  },
  KU: {
    title:"خولی ژیانی سامانی جێگیر", asset:"سامانی جێگیر", open:"کردنەوەی سامان", working:"چاوەڕوان بە…", date:"بەرواری کاریگەری", operation:"کردار",
    evidence:"ژمارەی بەڵگەی پشتگیری", reference:"بەڵگەی بڕیار", location:"شوێنی نوێ", custodian:"بەرپرسی نوێ",
    keepCustody:"خانەکە بە بەتاڵی بهێڵەوە بۆ پاراستنی زانیارییەکەی ئێستا.", clearLocation:"لابردنی شوێن", clearCustodian:"لابردنی بەرپرس",
    reason:"هۆکاری دەرهێنان", proceeds:"داهاتی دەرهێنان", request:"پێشکەشکردنی داواکاری", start:"دەستپێکی دابەزینی بەها",
    accrued:"دابەزینی بەهای پەسەندکراو", depreciation:"مێژووی دابەزینی بەها", capitalized:"وەک سامان تۆمارکراو", pending:"چاوەڕێی بڕیار",
    registered:"تۆمارکراو", disposed:"دەرهێنراو", requests:"داواکارییەکانی خولی ژیان", approved:"پەسەندکراو", rejected:"ڕەتکراوە", approve:"پەسەندکردن", reject:"ڕەتکردنەوە",
    journal:"تۆماری ژمێریاری", posting:{draft:"ڕەشنووس",submitted:"پێشکەشکراو",posted:"تۆمارکراو"}, policy:"وەشانی سیاسەت",
    ops:{capitalize:"تۆمارکردن وەک سامان",transfer:"گواستنەوەی بەرپرسیاری",depreciate:"تۆمارکردنی دابەزینی بەهای مانگانە",dispose:"دەرهێنان"},
    errors:{asset_forbidden:"مۆڵەتی ئەم کردارەت نییە.",asset_missing:"سامان یان داواکاری بەردەست نییە.",
      asset_invalid:"خانەکانی داواکاری بپشکنە.",asset_policy_required:"سیاسەتی پەسەندکراو و کاریگەری خولی ژیانی سامان پێویستە.",
      asset_independent:"پشکنەرێکی سەربەخۆ دەبێت بڕیار بدات.",asset_financial_terms_locked:"مەرجە داراییەکانی سامانی تۆمارکراو قوفڵ کراون.",
      asset_request_conflict:"داواکارییەک چاوەڕێیە یان سامان گۆڕاوە. تۆمارەکە نوێ بکەوە.",
      asset_transition:"کردارەکە بۆ دۆخ یان بەرواری سامان بەردەست نییە.",
      asset_capitalization_limit:"بەرواری بەدەستهێنان و سنووری تۆمارکردنی سامان بپشکنە.",
      asset_evidence_required:"ژمارەی بەڵگەی پێویست بنووسە.",
      asset_depreciation_period:"مانگە گونجاوەکان بە ڕیز تۆمار بکە و بەرواری کۆتایی مانگ بەکاربهێنە.",
      asset_failure:"کرداری سامان تەواو نەبوو."},
  },
  AR: {
    title:"دورة حياة الأصول الثابتة", asset:"الأصل الثابت", open:"فتح الأصل", working:"جارٍ التنفيذ…", date:"تاريخ السريان", operation:"العملية",
    evidence:"مرجع المستند الداعم", reference:"مرجع القرار", location:"الموقع الجديد", custodian:"أمين العهدة الجديد",
    keepCustody:"اترك الحقل فارغًا للإبقاء على قيمته الحالية.", clearLocation:"إزالة الموقع", clearCustodian:"إزالة أمين العهدة",
    reason:"سبب الاستبعاد", proceeds:"متحصلات الاستبعاد", request:"تقديم الطلب", start:"بداية الإهلاك",
    accrued:"الإهلاك المعتمد", depreciation:"سجل الإهلاك", capitalized:"مرسمل", pending:"بانتظار القرار",
    registered:"مسجل", disposed:"مستبعد", requests:"طلبات دورة الحياة", approved:"معتمد", rejected:"مرفوض", approve:"اعتماد", reject:"رفض",
    journal:"القيد", posting:{draft:"مسودة",submitted:"مقدّم",posted:"مرحّل"}, policy:"إصدار السياسة",
    ops:{capitalize:"رسملة",transfer:"نقل العهدة",depreciate:"تسجيل الإهلاك الشهري",dispose:"استبعاد"},
    errors:{asset_forbidden:"ليست لديك صلاحية لهذه العملية.",asset_missing:"الأصل أو الطلب غير متاح.",
      asset_invalid:"تحقق من حقول الطلب.",asset_policy_required:"تلزم سياسة معتمدة وسارية لدورة حياة الأصل.",
      asset_independent:"يجب أن يقرر مراجع مستقل بشأن هذا الطلب.",asset_financial_terms_locked:"الشروط المالية للأصل المرسمل مقفلة.",
      asset_request_conflict:"يوجد طلب معلق أو تغير الأصل. أعد تحميل الأصل.",
      asset_transition:"لا يمكن تنفيذ العملية لحالة الأصل أو تاريخه.",
      asset_capitalization_limit:"تحقق من تاريخ الاقتناء وحد الرسملة.",
      asset_evidence_required:"أدخل مرجع المستند الداعم المطلوب.",
      asset_depreciation_period:"سجّل الأشهر المؤهلة بالتسلسل واستخدم تاريخ نهاية الشهر عند طلب الإهلاك.",
      asset_failure:"تعذر إتمام عملية الأصل."},
  },
} as const;
const input = "mt-1 block w-full rounded border border-slate-300 p-2 text-sm";
const button = "rounded border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";

export default function AssetLifecyclePanel({ assets, language, canRequest, canDispose, canApprove, onChange }:{
  assets:{ id:string; asset_tag:string; asset_name:string }[];language:string;canRequest:boolean;canDispose:boolean;canApprove:boolean;onChange:()=>Promise<void>;
}) {
  const t=words[language as keyof typeof words]??words.EN;
  const [selected,setSelected]=useState<{id:string;asset_tag:string;asset_name:string}|null>(null);
  const choices=selected&&!assets.some(item=>item.id===selected.id)?[selected,...assets]:assets;
  const [asset,setAsset]=useState<AssetLifecycle>();
  const [action,setAction]=useState<Action|"">("");
  const [error,setError]=useState("");
  const [busy,setBusy]=useState(false);
  const key=useRef<{fingerprint:string;id:string}|null>(null);

  async function read(id:string) {
    setAsset(undefined);setAction("");
    const response=await fetch(`/api/assets/${id}/lifecycle`,{cache:"no-store"});
    const payload=await response.json();
    if(!response.ok)throw new Error(payload.error);
    setAsset(payload);
    setAction("");
  }

  async function run(task:()=>Promise<void>) {
    setBusy(true);setError("");
    try{await task();}
    catch(reason){setError(reason instanceof Error?reason.message:"asset_failure");}
    finally{setBusy(false);}
  }

  async function write(id:string,body:Record<string,unknown>) {
    const response=await fetch(`/api/assets/${id}/lifecycle`,{
      method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body),
    });
    if(!response.ok)throw new Error((await response.json()).error);
    await read(id);
    await onChange();
  }

  function request(event:FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if(!asset||!action||busy||asset.id!==selected?.id)return;
    const form=event.currentTarget;
    const values=new FormData(form);
    const data:Record<string,unknown>={...Object.fromEntries(values),action};
    if(action==="transfer"){
      for(const field of ["location","custodian"]){
        const value=String(values.get(field)??"").trim();
        if(value)data[field]=value;
        else delete data[field];
        if(values.has(`clear_${field}`))data[`clear_${field}`]=true;
      }
    }
    const fingerprint=JSON.stringify({asset:asset.id,...data});
    if(key.current?.fingerprint!==fingerprint)key.current={fingerprint,id:crypto.randomUUID()};
    const requestId=key.current.id;
    void run(async()=>{await write(asset.id,{...data,request_id:requestId});key.current=null;form.reset();});
  }

  function decide(event:FormEvent<HTMLFormElement>,id:string) {
    event.preventDefault();
    if(!asset||busy||asset.id!==selected?.id)return;
    const {submitter}=event.nativeEvent as SubmitEvent;
    if(!(submitter instanceof HTMLButtonElement))return;
    const reference=new FormData(event.currentTarget).get("reference");
    void run(()=>write(asset.id,{action:"decide",request_id:id,decision:submitter.value,reference}));
  }

  const actions:Action[]=[];
  if(asset?.status==="active"&&!asset.requests.some(item=>!item.decision)){
    if(canRequest)actions.push(...(asset.capitalized?["transfer","depreciate"] as const:["capitalize"] as const));
    if(canDispose&&asset.capitalized)actions.push("dispose");
  }

  return <section dir={language==="EN"?"ltr":"rtl"} className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
    <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
    <form className="flex flex-wrap items-end gap-2" onSubmit={event=>{event.preventDefault();if(selected)void run(()=>read(selected.id));}}>
      <label>{t.asset}<select required className={input} value={selected?.id??""} disabled={busy} onChange={event=>{setSelected(choices.find(item=>item.id===event.target.value)??null);setAsset(undefined);setAction("");setError("");}}><option value=""/>
        {choices.map(item=><option key={item.id} value={item.id}>{item.asset_tag} · {item.asset_name}</option>)}</select></label>
      <button disabled={busy} className={button}>{busy?t.working:t.open}</button>
    </form>
    {error&&<p role="alert" className="text-sm text-red-700">{t.errors[error as keyof typeof t.errors]??t.errors.asset_failure}</p>}
    {asset&&<div key={asset.id} className="space-y-4">
      <p><bdi>{asset.tag} · {asset.acquisition_cost} {asset.currency}</bdi> · {asset.status==="disposed"?t.disposed:asset.capitalized?t.capitalized:t.registered}</p>
      {asset.depreciate_from&&<p>{t.start} <bdi>{asset.depreciate_from}</bdi> · {t.accrued} <bdi>{asset.accumulated} {asset.currency}</bdi></p>}
      {actions.length>0&&<form onSubmit={request} className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
        <label>{t.operation}<select value={action} required className={input} onChange={event=>setAction(event.target.value as Action|"")}>
          <option value=""/>{actions.map(item=><option key={item} value={item}>{t.ops[item]}</option>)}</select></label>
        {action&&<>
          <label>{t.date}<input key={action} type="date" name="event_date" required defaultValue={action==="capitalize"?asset.acquisition_date:""}
            readOnly={action==="capitalize"} className={input}/></label>
          <label>{t.evidence}<input name="evidence" maxLength={500} className={input}/></label>
          {action==="transfer"&&<>
            <p>{t.keepCustody}</p>
            <label>{t.location}<input name="location" maxLength={200} className={input}/></label>
            <label className="flex items-center gap-2"><input type="checkbox" name="clear_location"/>{t.clearLocation}</label>
            <label>{t.custodian}<input name="custodian" maxLength={200} className={input}/></label>
            <label className="flex items-center gap-2"><input type="checkbox" name="clear_custodian"/>{t.clearCustodian}</label>
          </>}
          {action==="dispose"&&<><label>{t.reason}<input name="reason" required maxLength={2000} className={input}/></label>
            <label>{t.proceeds}<input name="proceeds" required inputMode="decimal" dir="ltr" className={input}/></label></>}
          <button className={`${button} self-end`} disabled={busy}>{t.request}</button>
        </>}
      </form>}
      {asset.requests.length>0&&<div className="space-y-2"><h4 className="font-medium">{t.requests}</h4>
        {asset.requests.map(item=><article key={item.id} className="rounded border p-2 text-sm">
          <p>{t.ops[item.action]} · <bdi>{item.event_date}</bdi> · {item.decision?t[item.decision]:t.pending} · {t.policy} {item.policy_version}</p>
          {item.payload.location&&<p>{t.location} <bdi>{item.payload.location}</bdi></p>}
          {item.payload.clear_location&&<p>{t.clearLocation}</p>}
          {item.payload.clear_custodian&&<p>{t.clearCustodian}</p>}
          {item.payload.custodian&&<p>{t.custodian} <bdi>{item.payload.custodian}</bdi></p>}
          {item.payload.reason&&<p>{t.reason} <bdi>{item.payload.reason}</bdi> · {t.proceeds} <bdi>{item.payload.proceeds} {asset.currency}</bdi></p>}
          {item.payload.evidence&&<p>{t.evidence} <bdi>{item.payload.evidence}</bdi></p>}
          {item.decision_reference&&<p>{t.reference} <bdi>{item.decision_reference}</bdi></p>}
          {!item.decision&&!item.mine&&!item.asset_maker&&canApprove&&<form onSubmit={event=>decide(event,item.id)} className="mt-2 flex flex-wrap items-end gap-2">
            <label>{t.reference}<input required name="reference" maxLength={200} className={input}/></label>
            <button value="approved" disabled={busy} className={button}>{t.approve}</button>
            <button value="rejected" disabled={busy} className={button}>{t.reject}</button>
          </form>}
        </article>)}
      </div>}
      {asset.depreciation.length>0&&<div className="space-y-2"><h4 className="font-medium">{t.depreciation}</h4>
        {asset.depreciation.map(item=><p key={item.id} className="text-sm"><bdi>{item.event_date} · {item.amount} {asset.currency}</bdi>
          {item.journal_id&&item.journal_status&&<> · <Link className="underline" href={`/journal-entries/${item.journal_id}`}>{t.journal} · {t.posting[item.journal_status]}</Link></>}
        </p>)}
      </div>}
    </div>}
  </section>;
}
