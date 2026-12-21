"use client";
import {useCallback,useEffect,useState,type FormEvent,type ReactNode} from "react";
type Scope="employee"|"group"|"department"|"employee_rank"|"employee_category"|"university";
type Target={id:string;name:string;employee_number?:string};
type Policy={id:string;scope_type:Scope;employee_id:string|null;group_id:string|null;organisational_unit_id:string|null;selector_value:string|null;event_type:string;calculation_method:string|null;fixed_amount:string|null;percentage:string|null;base_amount:string|null;rate_amount:string|null;rate_unit:string|null;formula:unknown;currency_code:string|null;rounding_scale:number|null;rounding_method:string|null;effective_from:string;effective_to:string|null;policy_note:string|null;status:string;decision?:{decision:string;approval_reference:string|null;decision_note:string|null}|null};
const eventTypes=["full_day_absence","partial_absence","late_arrival","early_departure"];
const methods=["fixed_amount","percentage","rate_based","formula_based"];
export default function AttendanceFinancialPoliciesPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN",canView=permissions.includes("attendance.view")&&permissions.includes("hr.view");
 const canManage=permissions.includes("attendance.manage_financial_policies")&&canView;
 const canApprove=permissions.includes("attendance.approve_financial_policies");
 const [policies,setPolicies]=useState<Policy[]>([]),[employees,setEmployees]=useState<Target[]>([]),[groups,setGroups]=useState<Target[]>([]),[departments,setDepartments]=useState<Target[]>([]);
 const [scope,setScope]=useState<Scope>("university"),[target,setTarget]=useState(""),[selector,setSelector]=useState("");
 const [eventType,setEventType]=useState(""),[method,setMethod]=useState("");
 const [fixed,setFixed]=useState(""),[percentage,setPercentage]=useState(""),[base,setBase]=useState(""),[rate,setRate]=useState(""),[rateUnit,setRateUnit]=useState("");
 const [formula,setFormula]=useState(""),[currency,setCurrency]=useState(""),[scale,setScale]=useState(""),[rounding,setRounding]=useState("");
 const [from,setFrom]=useState(""),[to,setTo]=useState(""),[note,setNote]=useState("");
 const [approvalRefs,setApprovalRefs]=useState<Record<string,string>>({});
 const [busy,setBusy]=useState(false),[loading,setLoading]=useState(true),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const w=language==="KU"?{
  title:"سیاسەتە داراییەکانی ئامادەبوون",intro:"بڕ، ڕێژە، نرخ، فۆرمۆلا، دراو و ڕێگای گردکردن بەتاڵ دەمێنن تا دەسەڵاتدارانی دیاریکراوی ئەنجومەنی زانکۆ ڕێکیان بخەن و پەسەندیان بکەن.",
  scope:"مەودای سیاسەت",employee:"کارمەندی دیاریکراو",group:"گروپی دیاریکراو",department:"بەش",rank:"پلە / ناونیشانی پیشەیی",category:"پۆلی کارمەند / جۆری دابەشکردنی HR",university:"ئاستی زانکۆ",target:"ئامانج",selector:"بەهای وردی HR",
  event:"جۆری ڕووداو",full_day_absence:"نەبوونی تەواوی ڕۆژ",partial_absence:"نەبوونی بەشێک",late_arrival:"دواکەوتنی هاتن",early_departure:"زوو چوونەدەرەوە",
  method:"شێوازی ژمێریاری",fixed_amount:"بڕی جێگیر",percentage:"ڕێژەی سەدی",rate_based:"بەپێی نرخ",formula_based:"بەپێی فۆرمۆلا",fixed:"بڕی جێگیر",percent:"ڕێژەی سەدی",base:"بڕی بنەڕەت",rate:"نرخی یەکە",unit:"یەکەی نرخ",minute:"خولەک",hour:"کاتژمێر",session:"دانیشتن",day:"ڕۆژ",
  formula:"فۆرمۆلا (JSON)",currency:"کۆدی دراو (ISO 4217)",scale:"پلەی وردی گردکردن",rounding:"شێوازی گردکردن",half_up:"نزیکترین",truncate:"بڕین",ceiling:"بەرەو سەرەوە",floor:"بەرەو خوارەوە",from:"کاریگەر لە",to:"کاریگەر تا (ئارەزوومەندانە)",note:"تێبینی سیاسەت",save:"پاشەکەوتکردنی ڕەشنووس",
  policies:"سیاسەتەکان",pending:"چاوەڕوان",approved:"پەسەندکراو",rejected:"ڕەتکراوەتەوە",approve:"پەسەندکردن",reject:"ڕەتکردنەوە",approvalRef:"ژمارە / سەرچاوەی بڕیاری ئەنجومەن",noPolicies:"هێشتا سیاسەتی دارایی نییە.",scopeHint:"پلە و پۆل بە ناونیشانی پیشەیی و جۆری دابەشکردنی کاریگەری HR دەناسێنرێن. هەمان ناونیشان بە تەنها مەودای سیاسەت نییە.",formulaHint:"فۆرمۆلا بە ASTی سنووردارە؛ variable: event_minutes, event_count, base_amount, rate_amount, percentage, fixed_amount. operation: add, subtract, multiply, divide, min, max.",
  failed:"کردارەکە سەرکەوتوو نەبوو.",saved:"ڕەشنووسی سیاسەت پاشەکەوت کرا.",approvedNotice:"بڕیاری سیاسەت تۆمارکرا.",required:"بەرواری کاریگەر، جۆری ڕووداو و شێوازی ژمێریاری پێویستن.",blank:"ڕێکخستن هێشتا دیاری نەکراوە.",policy:"سیاسەت",date:"ماوە",amounts:"ڕێکخستنە داراییەکان"
 } : language==="AR"?{
  title:"سياسات الأثر المالي للحضور",intro:"تظل المبالغ والنسب والأسعار والصيغ والعملة والتقريب فارغة حتى يضبطها ويعتمدها المسؤولون الذين تحددهم الجامعة.",
  scope:"نطاق السياسة",employee:"موظف محدد",group:"مجموعة محددة",department:"قسم",rank:"رتبة الموظف / المسمى الوظيفي",category:"فئة الموظف / نوع تكليف الموارد البشرية",university:"على مستوى الجامعة",target:"الهدف",selector:"قيمة الموارد البشرية المطابقة",
  event:"نوع الحدث",full_day_absence:"غياب يوم كامل",partial_absence:"غياب جزئي",late_arrival:"تأخر الحضور",early_departure:"مغادرة مبكرة",
  method:"طريقة الحساب",fixed_amount:"مبلغ ثابت",percentage:"نسبة مئوية",rate_based:"حسب المعدل",formula_based:"حسب الصيغة",fixed:"المبلغ الثابت",percent:"النسبة المئوية",base:"المبلغ الأساسي",rate:"معدل الوحدة",unit:"وحدة المعدل",minute:"دقيقة",hour:"ساعة",session:"جلسة",day:"يوم",
  formula:"الصيغة (JSON)",currency:"رمز العملة (ISO 4217)",scale:"مقياس التقريب",rounding:"طريقة التقريب",half_up:"الأقرب",truncate:"اقتطاع",ceiling:"للأعلى",floor:"للأسفل",from:"ساري من",to:"ساري حتى (اختياري)",note:"ملاحظة السياسة",save:"حفظ مسودة",
  policies:"السياسات",pending:"قيد الانتظار",approved:"معتمد",rejected:"مرفوض",approve:"موافقة",reject:"رفض",approvalRef:"مرجع قرار الجامعة",noPolicies:"لا توجد سياسات مالية بعد.",scopeHint:"تُطابق الرتبة والفئة مع المسمى الوظيفي ونوع التكليف الفعلي في الموارد البشرية. المسمى وحده لا يحدد نطاق السياسة.",formulaHint:"الصيغة تستخدم بنية AST محدودة؛ المتغيرات: event_minutes, event_count, base_amount, rate_amount, percentage, fixed_amount. العمليات: add, subtract, multiply, divide, min, max.",
  failed:"تعذر إكمال العملية.",saved:"تم حفظ مسودة السياسة.",approvedNotice:"تم تسجيل قرار السياسة.",required:"تاريخ السريان ونوع الحدث وطريقة الحساب مطلوبة.",blank:"لم يتم ضبط القيمة بعد.",policy:"السياسة",date:"الفترة",amounts:"الإعدادات المالية"
 }:{
  title:"Attendance Financial Policies",intro:"Amounts, percentages, rates, formulas, currency and rounding remain blank until authorized University Board-designated roles configure and approve them.",
  scope:"Policy scope",employee:"Individual employee",group:"Selected group",department:"Department",rank:"Employee rank / position title",category:"Employee category / HR assignment type",university:"University-wide",target:"Target",selector:"Exact HR value",
  event:"Event type",full_day_absence:"Full-day absence",partial_absence:"Partial absence / missed sessions",late_arrival:"Late arrival",early_departure:"Early departure",
  method:"Calculation method",fixed_amount:"Fixed amount",percentage:"Percentage",rate_based:"Rate-based",formula_based:"Formula-based",fixed:"Fixed amount",percent:"Percentage",base:"Base amount",rate:"Rate amount",unit:"Rate unit",minute:"Minute",hour:"Hour",session:"Session",day:"Day",
  formula:"Formula (JSON)",currency:"Currency code (ISO 4217)",scale:"Rounding scale",rounding:"Rounding method",half_up:"Half up",truncate:"Truncate",ceiling:"Ceiling",floor:"Floor",from:"Effective from",to:"Effective to (optional)",note:"Policy note",save:"Save policy draft",
  policies:"Policies",pending:"Pending",approved:"Approved",rejected:"Rejected",approve:"Approve",reject:"Reject",approvalRef:"University Board approval reference",noPolicies:"No financial policies yet.",scopeHint:"Rank and category match the effective HR position title and assignment type. A shared title alone does not determine policy scope.",formulaHint:"Formula uses a bounded AST. Variables: event_minutes, event_count, base_amount, rate_amount, percentage, fixed_amount. Operations: add, subtract, multiply, divide, min, max.",
  failed:"The operation could not be completed.",saved:"Policy draft saved.",approvedNotice:"Policy decision recorded.",required:"Effective dates, event type and calculation method are required.",blank:"Not configured yet.",policy:"Policy",date:"Period",amounts:"Financial settings"
 };
 const load=useCallback(async()=>{
  setLoading(true);setError("");
  try{
   const r=await fetch("/api/attendance/financial-policies",{cache:"no-store"}),j=await r.json();
   if(!r.ok)throw new Error(j.error||w.failed);setPolicies(j.policies??[]);
   if(canManage){const o=await fetch("/api/attendance/financial-policy-options",{cache:"no-store"}),oj=await o.json();if(!o.ok)throw new Error(oj.error||w.failed);setEmployees(oj.employees??[]);setGroups(oj.groups??[]);setDepartments(oj.departments??[]);}
  }catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setLoading(false);}
 },[canManage,w.failed]);
 useEffect(()=>{void load();},[load]);
 const scopes:[Scope,string][]=[["employee",w.employee],["group",w.group],["department",w.department],["employee_rank",w.rank],["employee_category",w.category],["university",w.university]];
 const post=async(url:string,body:Record<string,unknown>,success:string)=>{
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch(url,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),j=await r.json();if(!r.ok)throw new Error(j.error||w.failed);setNotice(success);await load();}
  catch(e){setError(e instanceof Error?e.message:w.failed);}finally{setBusy(false);}
 };
 function save(e:FormEvent){
  e.preventDefault();
  if(!eventType||!method||!from||(to&&to<from)||(["employee","group","department"].includes(scope)&&!target)||
   (["employee_rank","employee_category"].includes(scope)&&!selector.trim())){setError(w.required);return;}
  let parsedFormula:unknown=null;
  if(method==="formula_based"){try{parsedFormula=JSON.parse(formula);}catch{setError("Formula must be valid JSON.");return;}}
  void post("/api/attendance/financial-policies",{
   scope_type:scope,employee_id:scope==="employee"?target:null,group_id:scope==="group"?target:null,
   organisational_unit_id:scope==="department"?target:null,selector_value:["employee_rank","employee_category"].includes(scope)?selector.trim():null,
   event_type:eventType,calculation_method:method,fixed_amount:fixed===""?null:Number(fixed),
   percentage:percentage===""?null:Number(percentage),base_amount:base===""?null:Number(base),
   rate_amount:rate===""?null:Number(rate),rate_unit:rateUnit||null,formula:parsedFormula,
   currency_code:currency.trim()?currency.trim().toUpperCase():null,rounding_scale:scale===""?null:Number(scale),
   rounding_method:rounding||null,effective_from:from,effective_to:to||null,policy_note:note||null
  },w.saved);
 }
 const decide=(id:string,decision:"approved"|"rejected")=>{
  const approval_reference=approvalRefs[id]??"";
  if(decision==="approved"&&!approval_reference.trim()){setError(w.approvalRef);return;}
  void post("/api/attendance/financial-policy-decisions",{policy_id:id,decision,approval_reference:approval_reference||null},w.approvedNotice);
 };
 const targets=scope==="employee"?employees:scope==="group"?groups:departments;
 const labelScope=(v:string)=>scopes.find(x=>x[0]===v)?.[1]??v;
 const labelEvent=(v:string)=>(w as Record<string,string>)[v]??v;
 const labelMethod=(v:string|null)=>v?((w as Record<string,string>)[v]??v):w.blank;
 if(!canView)return null;
 return <section dir={rtl?"rtl":"ltr"} className="space-y-5 rounded-2xl border bg-white p-4 sm:p-6">
  <header><h3 className="text-xl font-bold text-[#10294b]">{w.title}</h3><p className="mt-1 text-sm text-slate-600">{w.intro}</p></header>
  {error?<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</p>:null}
  {notice?<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{notice}</p>:null}
  {canManage?<div className="space-y-4 rounded-xl border p-4">
   <h4 className="font-semibold text-[#10294b]">{w.save}</h4>
   <form onSubmit={save} className="space-y-3">
    <div className="grid gap-3 sm:grid-cols-2">
     <Field label={w.scope}><select value={scope} onChange={e=>{setScope(e.target.value as Scope);setTarget("");setSelector("");}} className="w-full rounded-lg border p-2">{scopes.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></Field>
     {["employee","group","department"].includes(scope)?<Field label={w.target}><select required value={target} onChange={e=>setTarget(e.target.value)} className="w-full rounded-lg border p-2"><option value="">—</option>{targets.map(x=><option key={x.id} value={x.id}>{x.employee_number?x.employee_number+" · ":""}{x.name}</option>)}</select></Field>:null}
     {["employee_rank","employee_category"].includes(scope)?<Field label={w.selector}><input required value={selector} onChange={e=>setSelector(e.target.value)} maxLength={200} className="w-full rounded-lg border p-2"/></Field>:null}
     <Field label={w.event}><select required value={eventType} onChange={e=>setEventType(e.target.value)} className="w-full rounded-lg border p-2"><option value="">—</option>{eventTypes.map(x=><option key={x} value={x}>{labelEvent(x)}</option>)}</select></Field>
     <Field label={w.method}><select required value={method} onChange={e=>setMethod(e.target.value)} className="w-full rounded-lg border p-2"><option value="">—</option>{methods.map(x=><option key={x} value={x}>{labelMethod(x)}</option>)}</select></Field>
    </div>
    {method==="fixed_amount"?<Field label={w.fixed}><input type="number" min="0" step="any" value={fixed} onChange={e=>setFixed(e.target.value)} className="w-full rounded-lg border p-2"/></Field>:null}
    {method==="percentage"?<div className="grid gap-3 sm:grid-cols-2"><Field label={w.percent}><input type="number" min="0" step="any" value={percentage} onChange={e=>setPercentage(e.target.value)} className="w-full rounded-lg border p-2"/></Field><Field label={w.base}><input type="number" min="0" step="any" value={base} onChange={e=>setBase(e.target.value)} className="w-full rounded-lg border p-2"/></Field></div>:null}
    {method==="rate_based"?<div className="grid gap-3 sm:grid-cols-2"><Field label={w.rate}><input type="number" min="0" step="any" value={rate} onChange={e=>setRate(e.target.value)} className="w-full rounded-lg border p-2"/></Field><Field label={w.unit}><select value={rateUnit} onChange={e=>setRateUnit(e.target.value)} className="w-full rounded-lg border p-2"><option value="">—</option>{["minute","hour","session","day"].map(x=><option key={x} value={x}>{labelEvent(x)}</option>)}</select></Field></div>:null}
    {method==="formula_based"?<Field label={w.formula}><textarea rows={4} value={formula} onChange={e=>setFormula(e.target.value)} placeholder='{"type":"operation","operator":"multiply","args":[{"type":"variable","name":"event_minutes"},{"type":"variable","name":"rate_amount"}]}' className="w-full rounded-lg border p-2 font-mono text-xs"/><p className="mt-1 text-xs text-slate-500">{w.formulaHint}</p></Field>:null}
    <div className="grid gap-3 sm:grid-cols-2">
     <Field label={w.currency}><input maxLength={3} value={currency} onChange={e=>setCurrency(e.target.value.toUpperCase())} placeholder=" " className="w-full rounded-lg border p-2"/></Field>
     <Field label={w.scale}><input type="number" min="0" max="8" step="1" value={scale} onChange={e=>setScale(e.target.value)} className="w-full rounded-lg border p-2"/></Field>
     <Field label={w.rounding}><select value={rounding} onChange={e=>setRounding(e.target.value)} className="w-full rounded-lg border p-2"><option value="">—</option>{["half_up","truncate","ceiling","floor"].map(x=><option key={x} value={x}>{labelEvent(x)}</option>)}</select></Field>
     <Field label={w.from}><input type="date" required value={from} onChange={e=>setFrom(e.target.value)} className="w-full rounded-lg border p-2"/></Field>
     <Field label={w.to}><input type="date" min={from||undefined} value={to} onChange={e=>setTo(e.target.value)} className="w-full rounded-lg border p-2"/></Field>
    </div>
    <Field label={w.note}><input value={note} onChange={e=>setNote(e.target.value)} maxLength={2000} className="w-full rounded-lg border p-2"/></Field>
    <p className="text-xs text-slate-500">{w.scopeHint}</p>
    <button disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{w.save}</button>
   </form>
  </div>:null}
  <div className="space-y-3"><h4 className="font-semibold text-[#10294b]">{w.policies}</h4>
   {policies.length?policies.map(p=><article key={p.id} className="space-y-2 rounded-xl border p-3 text-sm">
    <div className="flex flex-wrap items-center justify-between gap-2"><strong>{labelScope(p.scope_type)} · {p.selector_value??p.employee_id??p.group_id??p.organisational_unit_id??w.university} · {labelEvent(p.event_type)}</strong><span className="rounded-full bg-slate-100 px-2 py-1 text-xs">{p.status==="pending"?w.pending:p.status==="approved"?w.approved:w.rejected}</span></div>
    <p className="text-xs text-slate-500">{p.effective_from} — {p.effective_to??"∞"} · {labelMethod(p.calculation_method)}</p>
    <div className="grid gap-2 rounded-lg bg-slate-50 p-2 text-xs sm:grid-cols-2">
     <p>{w.fixed}: {p.fixed_amount??"—"}</p><p>{w.percent}: {p.percentage??"—"} · {w.base}: {p.base_amount??"—"}</p>
     <p>{w.rate}: {p.rate_amount??"—"} · {w.unit}: {p.rate_unit??"—"}</p><p>{w.currency}: {p.currency_code??"—"}</p>
     <p>{w.rounding}: {p.rounding_method??"—"} · {w.scale}: {p.rounding_scale??"—"}</p>
    </div>
    {p.formula?<pre className="overflow-x-auto rounded bg-slate-50 p-2 text-xs">{JSON.stringify(p.formula,null,2)}</pre>:null}
    {p.decision?<p className="text-xs text-slate-500">{p.decision.decision} · {p.decision.approval_reference??""}</p>:null}
    {p.status==="pending"&&canApprove?<div className="flex flex-col gap-2 sm:flex-row"><input value={approvalRefs[p.id]??""} onChange={e=>setApprovalRefs(old=>({...old,[p.id]:e.target.value}))} placeholder={w.approvalRef} className="min-w-0 flex-1 rounded border p-2 text-xs"/><button disabled={busy} onClick={()=>decide(p.id,"approved")} className="rounded border px-3 py-2">{w.approve}</button><button disabled={busy} onClick={()=>decide(p.id,"rejected")} className="rounded border px-3 py-2">{w.reject}</button></div>:null}
   </article>):<p className="text-sm text-slate-500">{w.noPolicies}</p>}
  </div>
  {loading?<p className="text-xs text-slate-500">Loading…</p>:null}
 </section>;
}
function Field({label,children}:{label:string;children:ReactNode}){return <label className="block space-y-1 text-sm"><span>{label}</span>{children}</label>}
