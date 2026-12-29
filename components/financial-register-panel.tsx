"use client";

import { useEffect,useRef, useState, type FormEvent } from "react";
import { mayReadRegister,mayExportRegister,reportRegisters,reportFields,registerCell,tReport,isSettlementDateReport,settlementDateBases } from "@/src/lib/reporting-workspace";

import {isStatementNumber,statementError,statementExportLimit,statementUsesAsOf} from "@/src/lib/reports/statement-setup";
import FinancialCatalogue from "@/components/financial-catalogue";
import { studentFinanceDirection } from "@/src/lib/student-finance-ui";

const labels = {
 excel:["Download Excel","داگرتنی ئێکسڵ","تنزيل Excel"],unit:["Organizational unit","یەکەی ڕێکخراوەیی","الوحدة التنظيمية"],chooseUnit:["Select an authorized unit","یەکەیەکی ڕێگەپێدراو هەڵبژێرە","اختر وحدة مخوّلة"],
 unitLoading:["Loading authorized organizational units…","یەکە ڕێکخراوەییە ڕێگەپێدراوەکان بار دەکرێن…","جارٍ تحميل الوحدات التنظيمية المخوّلة…"],
 unitFailure:["Unable to load authorized organizational units. Try again or contact your administrator.","بارکردنی یەکە ڕێکخراوەییە ڕێگەپێدراوەکان سەرکەوتوو نەبوو. دووبارە هەوڵ بدە یان پەیوەندی بە بەڕێوەبەرەوە بکە.","تعذر تحميل الوحدات التنظيمية المخوّلة. أعد المحاولة أو اتصل بالمسؤول."],
 unitEmpty:["No organizational units are authorized for your account. Contact your administrator if you need access.","هیچ یەکەیەکی ڕێکخراوەیی بۆ هەژمارەکەت ڕێگەپێنەدراوە. ئەگەر پێویستت بە دەسەڵاتە، پەیوەندی بە بەڕێوەبەرەوە بکە.","لا توجد وحدات تنظيمية مخوّلة لحسابك. اتصل بالمسؤول إذا كنت بحاجة إلى الوصول."],
 unitRetry:["Retry loading units","دووبارە هەوڵی بارکردنی یەکەکان بدە","إعادة محاولة تحميل الوحدات"],
 title:["Financial registers","تۆمارە داراییەکان","السجلات المالية"], select:["Choose a report","ڕاپۆرتێک هەڵبژێرە","اختر تقريراً"],
 run:["Run report","ڕاپۆرت دروست بکە","تشغيل التقرير"], loading:["Loading…","بارکردن…","جارٍ التحميل…"],
 none:["No records match these filters.","هیچ تۆمارێک لەگەڵ ئەم پاڵێوەرانە ناگونجێت.","لا توجد سجلات تطابق هذه المرشحات."],
 denied:["Your role does not have access to these report registers.","ڕۆڵەکەت دەسەڵاتی ئەم تۆمارانەی نییە.","لا يملك دورك صلاحية الوصول إلى هذه السجلات."],
 invalid:["Enter a valid date range of up to 366 days, or a four-digit financial year.","مەودایەکی دروست تا ٣٦٦ ڕۆژ یان ساڵێکی دارایی چوار ژمارەیی بنووسە.","أدخل نطاقاً صالحاً حتى 366 يوماً أو سنة مالية من أربعة أرقام."],
 setup:["No approved version covers these exact dates. In Settings & Users → Institutional Configuration, open Financial report setup to prepare or approve one.","هیچ وەشانێکی پەسەندکراو ئەم بەروارانە ناگرێتەوە. لە ڕێکخستنەکان و بەکارهێنەران ← ڕێکخستنی دامەزراوەیی، ڕێکخستنی ڕاپۆرتە داراییەکان بکەرەوە.","لا يوجد إصدار معتمد لهذه التواريخ بالضبط. افتح إعداد التقارير المالية ضمن الإعدادات والمستخدمين ← الإعدادات المؤسسية لإعداد إصدار أو اعتماده."],
 policy:["An approved other-income mapping is missing for this date range.","نەخشەی پەسەندکراوی داهاتی تر بۆ ئەم مەودایە نییە.","ينقص ربط الإيرادات الأخرى المعتمد لهذا النطاق."],
 failure:["The report could not be generated. Try again or contact your administrator.","ڕاپۆرت دروست نەبوو. دووبارە هەوڵ بدە یان پەیوەندی بە بەڕێوەبەرەوە بکە.","تعذّر إنشاء التقرير. أعد المحاولة أو اتصل بالمسؤول."],
 csv:["Download CSV","داگرتنی CSV","تنزيل CSV"], print:["Print / Save as PDF","چاپکردن / پاشەکەوتکردن وەک PDF","طباعة / حفظ PDF"],
 limit:["Select a date range with no more than {limit} records to export the full result.","بۆ هەناردەکردنی هەموو ئەنجامەکان، مەودایەک هەڵبژێرە کە لە {limit} تۆمار زیاتر نەبێت.","اختر نطاقاً لا يتجاوز {limit} سجل لتصدير النتيجة كاملة."],
 sourceTotals:["Net confirmed amount by transaction currency","کۆی پاکی بڕی پشتڕاستکراو بەپێی دراوی مامەڵە","صافي المبلغ المؤكد بحسب عملة المعاملة"],
 postedTotals:["Net linked posted amount by ledger currency","کۆی پاکی بڕی تۆمارکراو بەپێی دراوی دەفتەر","صافي المبلغ المرحّل المرتبط بحسب عملة الأستاذ"],
 count:["Matching records","تۆمارە گونجاوەکان","السجلات المطابقة"], page:["Page","لاپەڕە","الصفحة"],
 next:["Next","دواتر","التالي"], previous:["Previous","پێشوو","السابق"],
 movements:["These are recorded movements and registers, not certified financial statements. No currency is assumed for historical ledger amounts.","ئەمە جوڵە و تۆمارە تۆمارکراوەکانن، نەک بڕوانامەی دارایی. پارەی بڕەکانی مێژوویی مەزەندە ناکرێت.","هذه حركات وسجلات مثبتة وليست قوائم مالية معتمدة. لا تُفترض عملة لمبالغ دفتر الأستاذ التاريخية."],
 provisional:["Provisional: only stored planned amounts and matching posted expense accounts are included.","کاتییە: تەنها بڕە پلانکراوە هەڵگیراوەکان و هەژمارە خەرجییە تۆمارکراوە هاوتاکان دەگرێتەوە.","مؤقت: يشمل فقط المبالغ المخططة المخزنة وحسابات المصروفات المرحلة المطابقة."],
} as const;

type Result={version?:number;rows:Record<string,unknown>[];count:number;provisional:boolean;totals:Record<string,unknown>};
function currencyTotals(value:unknown) {
 return value&&typeof value==="object"&&!Array.isArray(value)
  ? Object.entries(value).filter((entry):entry is [string,string]=>/^[A-Z]{3}$/.test(entry[0])&&typeof entry[1]==="string"&&/^-?\d+(\.\d+)?$/.test(entry[1]))
  : [];
}
const pageSize=100;
const input="w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm";
const button="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold disabled:opacity-50";

export default function FinancialRegisterPanel({language,permissions}:{language:string;permissions:string[]}) {
 const t=(k:keyof typeof labels)=>tReport(labels[k],language);
 const reports=reportRegisters.filter(r=>mayReadRegister(r,permissions));
 const [reportNumber,setReportNumber]=useState<number|null>(null);
 const report=reports.find(r=>r.n===reportNumber)??reports[0];
 const settlementReport=!!report&&isSettlementDateReport(report.n);
 const [dateBasis,setDateBasis]=useState<keyof typeof settlementDateBases>("accounting");
 const statement=!!report&&isStatementNumber(report.n);
 const onlyEnd=!!report&&([29,45].includes(report.n)||statementUsesAsOf(report.n));
 const exportLimit=statement?statementExportLimit:100;
 const [version,setVersion]=useState("");
 const [unit,setUnit]=useState("");
 const [unitRevision,setUnitRevision]=useState(0);
 const [unitResponse,setUnitResponse]=useState<{revision:number;units:{id:string;name:string}[]|null}|null>(null);
 const currentUnits=report?.domain==="payroll"&&unitResponse?.revision===unitRevision?unitResponse:null;
 const units=currentUnits?.units??[];
 const unitsLoading=report?.domain==="payroll"&&!currentUnits;
 const unitsFailed=currentUnits?.units===null;
 const unitReady=report?.domain!=="payroll"||units.some(row=>row.id===unit);
 useEffect(()=>{
   if(report?.domain!=="payroll")return;
   const ctrl=new AbortController();
   void fetch("/api/payroll",{cache:"no-store",signal:ctrl.signal}).then(async response=>{
     if(!response.ok)throw new Error("unit lookup failed");
     const payload=await response.json();
     if(!Array.isArray(payload?.units))throw new Error("invalid unit lookup");
     if(!ctrl.signal.aborted)setUnitResponse({revision:unitRevision,units:payload.units.filter((u:Record<string,unknown>)=>u&&u.can_read===true&&typeof u.id==="string"&&typeof u.name==="string")});
   }).catch(()=>{if(!ctrl.signal.aborted)setUnitResponse({revision:unitRevision,units:null});});
   return ()=>ctrl.abort();
 },[report?.domain,unitRevision]);
 const [start,setStart]=useState(""),[end,setEnd]=useState(""),[year,setYear]=useState("");
 const [result,setResult]=useState<{query:string;page:number;data:Result}|null>(null);
 const [error,setError]=useState(""),[loading,setLoading]=useState(false);
 const generation=useRef(0);
 const param=new URLSearchParams({report:report?String(report.n):""});
 if(report?.domain==="budget")param.set("year",year);
 else{param.set("start_date",onlyEnd?end:start);param.set("end_date",end);}
 if(report?.domain==="payroll")param.set("unit",unit);
 if(settlementReport)param.set("date_basis",dateBasis);
 if(statement&&version)param.set("statement_version",version);
 const filterKey=param.toString();
 const visible=!loading&&unitReady&&result?.query===filterKey?result:null;

 async function load(page:number) {
   if(!unitReady)return;
   const id=++generation.current;
   setError("");setLoading(true);setResult(null);
   try {
    const query=new URLSearchParams(filterKey);query.set("page",String(page));
    const response=await fetch("/api/financial-reports/register?"+query,{cache:"no-store"});
    if(!response.ok){
      const fault=await response.json().catch(()=>null);
      throw new Error(response.status===400?"invalid":response.status===403?"denied":fault?.error==="report_policy_required"?"policy":fault?.error==="report_statement_setup_required"?"setup":typeof fault?.error==="string"&&Object.hasOwn(statementError,fault.error)?fault.error:"failure");
    }
    const payload=await response.json() as Result;
    if(id===generation.current)setResult({query:filterKey,page,data:payload});
   } catch(e) {
    if(id===generation.current){setResult(null);setError(e instanceof Error?e.message:"failure");}
   } finally {if(id===generation.current)setLoading(false);}
 }
 function submit(event:FormEvent<HTMLFormElement>){event.preventDefault();void load(1);}
 function reset(){generation.current++;setError("");setLoading(false);setResult(null);}
 function refreshUnits(){reset();setUnit("");setUnitRevision(old=>old+1);}
 function selectReport(n:number){
   reset();setVersion("");
   if(reports.find(r=>r.n===n)?.domain!==report?.domain)refreshUnits();
   setReportNumber(n);
 }
 const exportQuery=new URLSearchParams(filterKey);if(visible?.data.version)exportQuery.set("statement_version",String(visible.data.version));exportQuery.set("lang",language);exportQuery.set("format","csv");
 const printQuery=new URLSearchParams(exportQuery);printQuery.set("format","pdf");
 const xlsxQuery=new URLSearchParams(exportQuery);xlsxQuery.set("format","xlsx");
 const canExport=!!report&&mayExportRegister(report,permissions);
 return <section className="mb-6 min-w-0 rounded-xl border border-slate-200 bg-white p-4 sm:p-6" aria-label={t("title")} dir={studentFinanceDirection(language)}>
  <h3 className="text-lg font-bold text-[#10294b]">{t("title")}</h3>
  <p className="mt-2 text-sm text-slate-600">{t("movements")}</p>
  <FinancialCatalogue language={language} permissions={permissions} onOpen={n=>{selectReport(n);document.getElementById("financial-register-form")?.scrollIntoView({block:"nearest"});}} />
  {!report ? <p className="mt-4 text-sm">{t("denied")}</p> : <>
   <form id="financial-register-form" className="mt-4 grid gap-3 md:grid-cols-2 xl:grid-cols-4" onSubmit={submit}>
    <label className="min-w-0 text-sm">{t("select")}
      <select className={input} value={report.n} onChange={event=>selectReport(Number(event.target.value))}>
       {reports.map(x=><option key={x.n} value={x.n}>{tReport(x.name,language)}</option>)}
      </select>
    </label>
    {settlementReport&&<label className="text-sm">{tReport(reportFields.date_basis,language)}
      <select className={input} value={dateBasis} onChange={e=>{reset();setDateBasis(e.target.value as keyof typeof settlementDateBases);}}>
        {Object.entries(settlementDateBases).map(([key,title])=><option key={key} value={key}>{tReport(title,language)}</option>)}
      </select>
    </label>}
    {statement&&<label className="text-sm">{tReport(reportFields.statement_version,language)} ({tReport(["optional","ئارەزوومەندانە","اختياري"],language)})<input className={input} dir="ltr" inputMode="numeric" pattern="[1-9][0-9]{0,8}" maxLength={9} value={version} onChange={e=>{reset();setVersion(e.target.value);}}/></label>}
    {report.domain==="payroll"&&<div className="space-y-1">
      <label className="text-sm">{t("unit")}<select required disabled={unitsLoading||unitsFailed||!units.length} className={input} value={unitReady?unit:""} onChange={e=>{reset();setUnit(e.target.value);}}><option value="">{t("chooseUnit")}</option>{units.map(u=><option key={u.id} value={u.id}>{u.name}</option>)}</select></label>
      {unitsLoading?<p role="status" className="text-xs text-slate-500">{t("unitLoading")}</p>
       :unitsFailed?<><p role="alert" className="text-xs text-red-800">{t("unitFailure")}</p><button type="button" className={button} onClick={refreshUnits}>{t("unitRetry")}</button></>
       :!units.length?<><p role="status" className="text-xs text-slate-600">{t("unitEmpty")}</p><button type="button" className={button} onClick={refreshUnits}>{t("unitRetry")}</button></>:null}
     </div>}
    {report.domain==="budget"
     ? <label className="text-sm">{tReport(reportFields.financial_year,language)}<input className={input} dir="ltr" inputMode="numeric" value={year} onChange={e=>{reset();setYear(e.target.value);}} maxLength={4} pattern="[0-9]{4}" required /></label>
     : <>
       {!onlyEnd&&<label className="min-w-0 text-sm">{tReport(reportFields.start_date,language)}<input className={input} type="date" value={start} max={end||undefined} onChange={e=>{reset();setStart(e.target.value);}} required /></label>}
       <label className="min-w-0 text-sm">{tReport(reportFields.end_date,language)}<input className={input} type="date" value={end} min={onlyEnd?undefined:start||undefined} onChange={e=>{reset();setEnd(e.target.value);}} required /></label>
      </>}
     <button className={button+" self-end bg-[#10294b] text-white"} disabled={loading||!unitReady}>{loading?t("loading"):t("run")}</button>
   </form>
   {report.note&&<p className="mt-3 text-sm text-slate-600">{tReport(report.note,language)}</p>}
   {error&&<p className="mt-3 text-sm text-red-800" role="alert">{Object.hasOwn(statementError,error)?tReport(statementError[error as keyof typeof statementError],language):t(error==="invalid"||error==="denied"||error==="policy"||error==="setup"?error:"failure")}</p>}
   {visible&&<div className="mt-5">
    <div className="mb-2 flex flex-wrap items-center gap-3">
     <p className="text-sm" role="status">{t("count")}: <bdi>{visible.data.count}</bdi></p>
     {canExport&&visible.data.count>0&&visible.data.count<=exportLimit&&<a className={button} href={"/api/financial-reports/register?"+exportQuery}>{t("csv")}</a>}
     {canExport&&visible.data.count>0&&visible.data.count<=exportLimit&&<a className={button} href={"/api/financial-reports/register?"+printQuery} target="_blank" rel="noreferrer">{t("print")}</a>}
     {canExport&&visible.data.count>0&&visible.data.count<=exportLimit&&<a className={button} href={"/api/financial-reports/register?"+xlsxQuery}>{t("excel")}</a>}
     {canExport&&visible.data.count>exportLimit&&<p className="text-xs text-amber-800">{t("limit").replace("{limit}",new Intl.NumberFormat(language==="KU"?"ckb-IQ":language==="AR"?"ar-IQ":"en",{useGrouping:false}).format(exportLimit))}</p>}
    </div>
    {settlementReport&&visible.data.count>0&&<dl className="mb-3 grid gap-2 text-sm sm:grid-cols-2">
      {([["sourceTotals","source_by_currency"],["postedTotals","posted_by_currency"]] as const).map(([label,key])=><div className="rounded border p-2" key={key}>
        <dt className="font-medium">{t(label)}</dt>
        <dd>{currencyTotals(visible.data.totals?.[key]).map(([currency,total])=><bdi key={currency} className="me-3">{total} {currency}</bdi>)}</dd>
      </div>)}
    </dl>}
    {visible.data.provisional&&<p className="mb-3 text-sm text-amber-800">{t("provisional")}</p>}
    {visible.data.rows.length===0?<p className="text-sm">{t("none")}</p>:<div className="max-w-full overflow-x-auto">
     <table className="min-w-full whitespace-nowrap text-start text-sm">
      <thead><tr className="bg-slate-100">{report.columns.map(c=><th scope="col" key={c} className="px-3 py-2 text-start">{tReport(reportFields[c],language)}</th>)}</tr></thead>
      <tbody>{visible.data.rows.map((row,i)=><tr key={i} className="border-b border-slate-100">{report.columns.map(c=><td key={c} className="max-w-72 whitespace-normal break-words px-3 py-2"><bdi>{registerCell(row,c,language)||"—"}</bdi></td>)}</tr>)}</tbody>
     </table>
    </div>}
    <div className="mt-3 flex flex-wrap items-center gap-2">
     <button className={button} type="button" disabled={loading||visible.page<=1} onClick={()=>void load(visible.page-1)}>{t("previous")}</button>
     <span className="text-sm">{t("page")} <bdi>{visible.page}</bdi></span>
     <button className={button} type="button" disabled={loading||visible.page*pageSize>=visible.data.count} onClick={()=>void load(visible.page+1)}>{t("next")}</button>
    </div>
   </div>}
  </>}
 </section>;
}
