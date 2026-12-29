"use client";

import { useEffect,useMemo,useRef,useState,type FormEvent } from "react";
import StatementGuidedInputs from "./statement-guided-inputs";
import {createClient} from "@/src/lib/supabase-client";
import {reportFields,reportRegisters,registerCell,tReport} from "@/src/lib/reporting-workspace";
import {statementError,statementNumbers,statementSetups,statementUsesAsOf,parseStatementCsv,type StatementNumber} from "@/src/lib/reports/statement-setup";

const copy={
 title:["Financial report setup","ڕێکخستنی ڕاپۆرتە داراییەکان","إعداد التقارير المالية"],
 introduction:["Enter or import the University's own inputs here. No values are supplied. A different authorized person must review and approve each dated version before it can run under Financial Reports.","زانیارییەکانی زانکۆ لێرە بنووسە یان هاوردە بکە. هیچ بەهایەک دانەنراوە. کەسێکی تری ڕێگەپێدراو هەر وەشانێکی بەرواردار پشکنین و پەسەند دەکات پێش بەکارهێنان لە ڕاپۆرتە داراییەکان.","أدخل مدخلات الجامعة أو استوردها هنا. لا توجد قيم مسبقة. يراجع شخص مخوّل آخر كل إصدار مؤرخ ويعتمده قبل تشغيله في التقارير المالية."],
 report:["Report","ڕاپۆرت","التقرير"], asOf:["As of","تا بەرواری","كما في"], source:["Source or reconciliation reference","ئاماژەی سەرچاوە یان یەکلاکەرەوە","مرجع المصدر أو المطابقة"],
 template:["Blank form","قاڵبی بەتاڵ","نموذج فارغ"], csv:["Blank CSV columns","ستوونە بەتاڵەکانی CSV","أعمدة CSV فارغة"], load:["Import JSON or CSV","هاوردەکردنی JSON یان CSV","استيراد JSON أو CSV"],
 advanced:["Advanced JSON editor","دەستکاریکەری پێشکەوتووی JSON","محرر JSON المتقدم"],
 edit:["Inputs (JSON)","زانیارییەکان (JSON)","المدخلات (JSON)"], certify:["I have verified the scope, currency where applicable, and completeness of the source data for these dates.","چوارچێوە، دراو ئەگەر پێویست بێت و تەواوی داتاکانی سەرچاوە بۆ ئەم بەروارانەم پشتڕاست کردووەتەوە.","تحققت من نطاق بيانات المصدر وعملتها عند الاقتضاء واكتمالها لهذه التواريخ."],
 save:["Validate and save draft","پشکنین و پاشەکەوتی ڕەشنووس","تحقق واحفظ المسودة"], saved:["Draft validated and saved.","ڕەشنووس پشکنرا و پاشەکەوت کرا.","تم التحقق من المسودة وحفظها."],
 history:["Dated drafts and approved versions","ڕەشنووس و وەشانە بەرواردارە پەسەندکراوەکان","المسودات والإصدارات المؤرخة المعتمدة"],
 details:["Review inputs and calculated output","پشکنینی زانیاری و ئەنجامی هەژمارکراو","راجع المدخلات والنتائج المحسوبة"],
 reference:["Decision reference","ئاماژەی بڕیار","مرجع القرار"], approve:["Approve","پەسەندکردن","اعتماد"], reject:["Reject","ڕەتکردنەوە","رفض"],
 draft:["Draft","ڕەشنووس","مسودة"], approved:["Approved","پەسەندکراو","معتمد"], rejected:["Rejected","ڕەتکراوە","مرفوض"],
 noRows:["No versions yet.","هێشتا هیچ وەشانێک نییە.","لا توجد إصدارات بعد."], previous:["Return to newest","گەڕانەوە بۆ نوێترین","العودة إلى الأحدث"],
 more:["Older versions","وەشانە کۆنترەکان","إصدارات أقدم"], done:["Decision recorded.","بڕیار تۆمار کرا.","تم تسجيل القرار."], invalid:["Check the input file or enter an object using the blank form.","فایلی زانیارییەکان بپشکنە یان قاڵبی بەتاڵ پڕ بکەرەوە.","تحقق من ملف المدخلات أو أدخل كائناً باستخدام النموذج الفارغ."],
 failure:["The report setup could not be saved or loaded.","ڕێکخستنی ڕاپۆرت پاشەکەوت یان بار نەکرا.","تعذر حفظ إعداد التقرير أو تحميله."],
 fileLarge:["Choose a file smaller than 4 MB.","فایلێک هەڵبژێرە کە لە ٤ مێگابایت بچووکتر بێت.","اختر ملفاً أصغر من 4 ميغابايت."],
 references:["Find account codes or organizational versions","دۆزینەوەی کۆدی هەژمار یان وەشانی یەکەکان","اعثر على رموز الحسابات أو إصدارات الوحدات"],
 search:["Search references","گەڕان بەدوای سەرچاوە","ابحث عن المراجع"], noReferences:["No matching references.","هیچ سەرچاوەیەکی هاوتا نییە.","لا توجد مراجع مطابقة."],
 columns:["Machine fields and choices","خانە و هەڵبژاردەکانی سیستەم","حقول النظام وخياراته"],
 choices:["Use the section identifiers assets, liabilities, net_assets or unclosed_result. The supported opening basis is external_closing_snapshot, not a posting.","ناسێنەری بەش assets، liabilities، net_assets یان unclosed_result بەکاربهێنە. بنەمای سەرەتا external_closing_snapshot ـە، نەک تۆمارکردن.","استخدم معرّفات الأقسام assets أو liabilities أو net_assets أو unclosed_result. أساس الافتتاح المدعوم هو external_closing_snapshot وليس قيد ترحيل."],
 direct:["Use direct or indirect in method. For indirect, list the operating activity labels and document each operating adjustment with line, amount and evidence.","لە خانەی method دا direct یان indirect بنووسە. بۆ شێوازی ناڕاستەوخۆ ناوی چالاکییەکانی کارپێکردن و هێڵ، بڕ و بەڵگەی هەر ڕێکخستنێک دابنێ.","استخدم direct أو indirect في method. لغير المباشرة حدّد مسميات الأنشطة التشغيلية ووثّق بند ومبلغ ودليل كل تسوية."],
 comparison:["Comparisons: gt (greater), ge (at least), lt (less), le (at most), eq (equal).","بەراورد: gt (زیاتر)، ge (کەمترین)، lt (کەمتر)، le (زۆرترین)، eq (یەکسان).","المقارنات: gt (أكبر)، ge (على الأقل)، lt (أقل)، le (على الأكثر)، eq (مساوٍ)."],
} as const;
const input="w-full min-w-0 rounded-md border p-2 text-sm";
const button="rounded-md border px-3 py-2 text-sm font-semibold disabled:opacity-50";
type History={id:string;period_start:string;period_end:string;version:number;source_reference:string;status:"draft"|"approved"|"rejected";created_at:string;decision_reference:string|null;own:boolean};
type Reference={code:string|null;name:string;type:string;version_id?:string};
type Detail={payload:Record<string,unknown>;result_rows:Record<string,unknown>[]|null};
const raw=(s:unknown)=>s instanceof Error?s.message:typeof s==="object"&&s!==null&&"message" in s?String(s.message):"";

export default function FinancialStatementSettings({language,permissions}:{language:string;permissions:string[]}){
 const t=(k:keyof typeof copy)=>tReport(copy[k],language);
 const supabase=useMemo(()=>createClient(),[]);
 const allowed=["reports.view","reports.view_accounting","accounting.view"].every(p=>permissions.includes(p));
 const canManage=permissions.includes("policy_settings.manage"),canApprove=permissions.includes("policy_settings.approve");
 const [n,setNumber]=useState<StatementNumber>(2);
 const setup=statementSetups[n], report=reportRegisters.find(r=>r.n===n);
 const [text,setText]=useState(()=>JSON.stringify(statementSetups[2].template,null,2));
 const [start,setStart]=useState(""),[end,setEnd]=useState(""),[source,setSource]=useState(""),[certified,setCertified]=useState(false);
 const importRevision=useRef(0);
 const [importPending,setImportPending]=useState(false);
 const invalidateCertification=()=>{importRevision.current++;setImportPending(false);setCertified(false);};
 const [busy,setBusy]=useState(false),[message,setMessage]=useState(""),[error,setError]=useState("");
 const [items,setItems]=useState<History[]>([]),[reload,setReload]=useState(0);
 const [lookup,setLookup]=useState(""),[found,setFound]=useState<Reference[]|null>(null);
 const [cursor,setCursor]=useState<{id:string;created_at:string}|null>(null);
 const [detail,setDetail]=useState<{id:string;value:Detail}|null>(null),[reference,setReference]=useState("");
 const templateRow=(setup.template as Record<string,unknown>)[setup.csvKey] as Record<string,unknown>[];
 const headers=Object.keys(templateRow[0]);
 useEffect(()=>{
  if(!allowed)return;
  let stopped=false;
  void supabase.rpc("financial_statement_list",{n,p_before:cursor?.created_at??null,p_before_id:cursor?.id??null}).then(({data,error})=>{
   if(stopped)return;
   if(error)setError(error.message);
   else setItems((data??[]) as History[]);
  });
  return ()=>{stopped=true;};
 },[allowed,cursor,n,reload,supabase]);
 if(!allowed)return null;
 function setReport(value:StatementNumber){invalidateCertification();setNumber(value);setText(JSON.stringify(statementSetups[value].template,null,2));setItems([]);setCursor(null);setDetail(null);setReference("");setMessage("");setError("");setCertified(false);setLookup("");setFound(null);}
 async function findReferences(){
  setBusy(true);setError("");
  try{const {data,error}=await supabase.rpc("financial_statement_reference_options",{p_kind:n===60?"unit":"account",p_query:lookup});if(error)throw error;setFound((data??[]) as Reference[]);}
  catch(e){setError(raw(e));}finally{setBusy(false);}
 }
 function parsed(){
  let data:unknown;
  try{data=JSON.parse(text);}catch{throw Error("local_invalid");}
  if(!data||typeof data!=="object"||Array.isArray(data))throw Error("local_invalid");
  return data as Record<string,unknown>;
 }
 async function save(e:FormEvent<HTMLFormElement>){
  e.preventDefault();if(!certified||busy||importPending)return;setError("");setMessage("");setBusy(true);
  try{
   const p_payload={...parsed(),certified_complete:certified};
   const {error}=await supabase.rpc("financial_statement_create",{n,p_from:statementUsesAsOf(n)?end:start,p_to:end,p_reference:source,p_payload});
   if(error)throw error;
   setMessage("saved");setCertified(false);setCursor(null);setReload(x=>x+1);
  }catch(e){setError(raw(e));}finally{setBusy(false);}
 }
 async function open(id:string){
  setError("");setReference("");setDetail(null);setBusy(true);
  try{const {data,error}=await supabase.rpc("financial_statement_detail",{p_id:id});if(error||!data)throw error??Error("failure");
   setDetail({id,value:data as Detail});
  }catch(e){setError(raw(e));}finally{setBusy(false);}
 }
 async function decide(id:string,yes:boolean){
  setError("");setMessage("");setBusy(true);
  try{const {error}=await supabase.rpc("financial_statement_decide",{p_id:id,p_approve:yes,p_reference:reference});if(error)throw error;
   setMessage("done");setDetail(null);setReference("");setReload(x=>x+1);
  }catch(e){setError(raw(e));}finally{setBusy(false);}
 }
 async function importFile(file:File){
  const revision=++importRevision.current;setCertified(false);setError("");setMessage("");
  if(file.size>4_000_000){setImportPending(false);setError("fileLarge");return;}
  setImportPending(true);
  try{
   const content=await file.text();
   if(revision!==importRevision.current)return;
   if(file.name.toLowerCase().endsWith(".csv"))setText(JSON.stringify({...parsed(),[setup.csvKey]:parseStatementCsv(content,headers)},null,2));
   else{
    const input:unknown=JSON.parse(content);
    if(!input||typeof input!=="object"||Array.isArray(input))throw Error("local_invalid");
    // Keep imported source text intact; in particular, do not round invalid JSON number amounts.
    setText(content);
   }
   setCertified(false);
  }catch(e){if(revision!==importRevision.current)return;setError(raw(e)==="statement_invalid_csv"?"statement_invalid_csv":"local_invalid");}
  finally{if(revision===importRevision.current)setImportPending(false);}
 }
 const failure=error in statementError?tReport(statementError[error as keyof typeof statementError],language):error==="local_invalid"?t("invalid"):error==="fileLarge"?t("fileLarge"):t("failure");
 return <section className="min-w-0 space-y-4 rounded-xl border bg-white p-4 sm:p-6" aria-labelledby="statement-setup-title">
  <div><h4 id="statement-setup-title" className="text-lg font-bold">{t("title")}</h4><p className="mt-1 text-sm text-slate-600">{t("introduction")}</p></div>
  <label className="block max-w-lg text-sm">{t("report")}<select className={input} disabled={busy} value={n} onChange={e=>setReport(Number(e.target.value) as StatementNumber)}>{statementNumbers.map(x=><option key={x} value={x}>{tReport(statementSetups[x].title,language)}</option>)}</select></label>
  {error&&<p role="alert" className="rounded border border-red-300 p-2 text-sm text-red-800">{failure}</p>}
  {message&&<p role="status" className="text-sm text-green-800">{t(message==="saved"?"saved":"done")}</p>}
  {canManage&&<form className="space-y-3" onSubmit={save}>
   <p className="text-sm text-slate-700">{tReport(setup.help,language)}</p>
   <div className="grid gap-2 sm:grid-cols-2">
    {!statementUsesAsOf(n)&&<label className="text-sm">{tReport(reportFields.start_date,language)}<input required type="date" className={input} value={start} onChange={e=>{invalidateCertification();setStart(e.target.value);}}/></label>}
    <label className="text-sm">{statementUsesAsOf(n)?t("asOf"):tReport(reportFields.end_date,language)}<input required type="date" className={input} value={end} onChange={e=>{invalidateCertification();setEnd(e.target.value);}}/></label>
    <label className="text-sm">{t("source")}<input required maxLength={300} className={input} value={source} onChange={e=>{invalidateCertification();setSource(e.target.value);}}/></label>
   </div>
   <details><summary className="cursor-pointer text-sm">{t("columns")}</summary>
    <p className="my-1 text-sm">{n===2?t("choices"):n===3?t("direct"):n===63?t("comparison"):tReport(setup.help,language)}</p>
    <div className="max-w-full overflow-x-auto"><code dir="ltr">{headers.join(",")}</code></div>
   </details>
   <div className="flex flex-wrap items-end gap-2">
    <button className={button} type="button" onClick={()=>{invalidateCertification();setText(JSON.stringify(setup.template,null,2));}}>{t("template")}</button>
    <a className={button} href={"data:text/csv;charset=utf-8,"+encodeURIComponent(headers.join(",")+"\n")} download={`su-ifms-${n}-blank.csv`}>{t("csv")}</a>
    <label className="block max-w-full text-sm">{t("load")}<input className="block max-w-full" type="file" accept=".json,.csv,application/json,text/csv" onChange={e=>{const f=e.currentTarget.files?.[0];if(f)void importFile(f);e.currentTarget.value="";}}/></label>
   </div>
   {(n===2||n===3||n===60)&&<details className="rounded border p-2">
    <summary className="cursor-pointer text-sm">{t("references")}</summary>
    <div className="mt-2 flex flex-wrap items-end gap-2">
     <label className="text-sm">{t("search")}<input className={input} value={lookup} maxLength={100} onChange={e=>setLookup(e.target.value)}/></label>
     <button type="button" className={button} disabled={busy} onClick={()=>void findReferences()}>{t("search")}</button>
    </div>
    {found&&<ul className="mt-2 max-h-52 overflow-auto text-sm">{found.length===0?<li>{t("noReferences")}</li>:found.map((item,i)=>
      <li key={i} className="break-words border-b p-1"><bdi>{item.code??""} · {item.name} · {item.type}{item.version_id?" · "+item.version_id:""}</bdi></li>)}</ul>}
   </details>}
   <StatementGuidedInputs key={n} number={n} source={text} language={language} onChange={value=>{invalidateCertification();setText(value);}}/>
   <details className="rounded border p-2"><summary className="cursor-pointer text-sm">{t("advanced")}</summary>
    <label className="block text-sm">{t("edit")}<textarea dir="ltr" spellCheck={false} className={input+" block font-mono"} rows={12} value={text} onChange={e=>{invalidateCertification();setText(e.target.value);}}/></label>
   </details>
   <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-1" required disabled={importPending||busy} checked={certified} onChange={e=>setCertified(e.target.checked)}/><span>{t("certify")}</span></label>
   <button disabled={busy||importPending||!certified} className={button+" bg-[#10294b] text-white"}>{t("save")}</button>
  </form>}
  <div className="space-y-3 border-t pt-4">
   <h5 className="font-semibold">{t("history")}</h5>
   {!items.length&&<p className="text-sm">{t("noRows")}</p>}
   {items.slice(0,25).map(item=><article key={item.id} className="min-w-0 rounded-lg border p-3 text-sm">
    <div className="flex flex-wrap gap-2"><strong><bdi>{item.period_start===item.period_end?item.period_end:item.period_start+" / "+item.period_end}</bdi></strong><span>{tReport(reportFields.statement_version,language)} <bdi>{item.version}</bdi></span><span>{t(item.status)}</span></div>
    <p className="mt-1 break-words">{t("source")}: <bdi>{item.source_reference}</bdi></p>
    {item.decision_reference&&<p className="break-words">{t("reference")}: <bdi>{item.decision_reference}</bdi></p>}
    <button type="button" className={button+" mt-2"} disabled={busy} onClick={()=>void open(item.id)}>{t("details")}</button>
    {detail?.id===item.id&&<>
     {report&&detail.value.result_rows&&<div className="mt-2 max-h-80 overflow-auto">
      <table className="w-full text-start"><thead><tr>{report.columns.filter(c=>c!=="statement_version").map(c=><th key={c} className="p-2 text-start" scope="col">{tReport(reportFields[c],language)}</th>)}</tr></thead>
       <tbody>{detail.value.result_rows.map((row,i)=><tr key={i}>{report.columns.filter(c=>c!=="statement_version").map(c=><td key={c} className="p-2"><bdi>{registerCell(row,c,language)||"—"}</bdi></td>)}</tr>)}</tbody>
      </table></div>}
     <details className="my-2"><summary className="cursor-pointer">{t("edit")}</summary><pre className="max-h-60 max-w-full overflow-auto rounded bg-slate-50 p-2" dir="ltr">{JSON.stringify(detail.value.payload,null,2)}</pre></details>
     {canApprove&&!item.own&&item.status==="draft"&&<form className="mt-2 flex flex-wrap items-end gap-2" onSubmit={e=>{e.preventDefault();const action=(e.nativeEvent as SubmitEvent).submitter?.getAttribute("value");if(action==="approve"||action==="reject")void decide(item.id,action==="approve");}}>
      <label>{t("reference")}<input required className={input} maxLength={300} value={reference} onChange={e=>setReference(e.target.value)}/></label>
      <button type="submit" value="approve" className={button} disabled={busy}>{t("approve")}</button>
      <button type="submit" value="reject" className={button} disabled={busy}>{t("reject")}</button>
     </form>}
    </>}
   </article>)}
   <div className="flex flex-wrap gap-2">
    {cursor&&<button className={button} type="button" onClick={()=>setCursor(null)}>{t("previous")}</button>}
    {items.length>25&&<button className={button} type="button" onClick={()=>setCursor(items[24])}>{t("more")}</button>}
   </div>
  </div>
 </section>;
}
