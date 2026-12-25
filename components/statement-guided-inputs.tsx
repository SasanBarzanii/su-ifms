"use client";

import { useState } from "react";
import { tReport } from "@/src/lib/reporting-workspace";
import type {StatementNumber} from "@/src/lib/reports/statement-setup";

type Label=readonly [string,string,string];
type Field={key:string;label:Label;kind?:"date"|"decimal"|"choice";choices?:readonly {value:string;label:Label}[]};
type Group={key:string;label:Label;fields:readonly Field[];scalar?:boolean;max:number;min:number;indirect?:boolean};
const field=(key:string,label:Label,kind?:Field["kind"],choices?:Field["choices"]):Field=>({key,label,kind,choices});
const text={
 add:["Add row","هێڵ زیاد بکە","إضافة صف"],remove:["Remove row","هێڵ بسڕەوە","حذف الصف"],
 empty:["No rows entered.","هیچ هێڵێک تۆمار نەکراوە.","لم تُدخل أي صفوف."],
 choose:["Choose…","هەڵبژێرە…","اختر…"],prev:["Previous rows","هێڵەکانی پێشوو","الصفوف السابقة"],next:["Next rows","هێڵەکانی دواتر","الصفوف التالية"],
 decimal:["Enter exact decimal text, with a decimal point and no thousands separator.","بڕی دەهەمی ورد بنووسە بە خاڵ و بێ جیاکەرەوەی هەزار.","أدخل القيمة العشرية الدقيقة بنقطة ودون فاصل آلاف."],
 incompatible:["This imported structure cannot be edited with the guided form. Review it in the advanced JSON editor; your data has not been changed.","ئەم پێکهاتە هاوردەکراوە لە فۆڕمی ڕێنماییکراودا ناگۆڕدرێت. لە دەستکاریکەری پێشکەوتووی JSON بیپشکنە؛ داتاکەت نەگۆڕدراوە.","لا يمكن تحرير هذه البنية المستوردة في النموذج الإرشادي. راجعها في محرر JSON المتقدم؛ لم تتغير بياناتك."],
} as const;
const currency=field("ledger_currency",["Approved ledger currency","دراوی پەسەندکراوی دەفتەر","عملة الأستاذ المعتمدة"]);
const currencyCode=field("currency",["Currency code","کۆدی دراو","رمز العملة"]);
const amount=field("amount",["Exact amount (signed)","بڕی ورد (بە نیشانە)","المبلغ الدقيق (بالإشارة)"],"decimal");
const account=field("account_code",["Posting account code","کۆدی هەژماری تۆمارکاری","رمز حساب الترحيل"]);
const journal=field("journal_number",["Journal number","ژمارەی تۆماری ڕۆژانە","رقم القيد"]);
const evidence=field("evidence",["Source evidence","بەڵگەی سەرچاوە","دليل المصدر"]);
const line=field("line",["Statement line label","ناوی هێڵی ڕاپۆرت","اسم بند القائمة"]);
const activity=field("activity",["Activity label","ناوی چالاکی","اسم النشاط"]);
const choose=(value:string,label:Label)=>({value,label});
export const guidedStatementSchema:Record<StatementNumber,{fields:readonly Field[];groups:readonly Group[]}>={
 2:{fields:[
  field("opening_date",["Opening snapshot date","بەرواری تۆماری سەرەتایی","تاريخ اللقطة الافتتاحية"],"date"),
  field("opening_basis",["Opening basis","بنەمای سەرەتا","أساس الافتتاح"],"choice",[choose("external_closing_snapshot",["External closing snapshot (not a posting)","تۆماری کۆتاییی دەرەکی (نەک تۆمارکاری)","لقطة إقفال خارجية (ليست قيداً)"])]),currency],
  groups:[{key:"mappings",label:["Account mappings and signed opening balances","بەستنەوەی هەژمار و باڵانسی سەرەتایی بە نیشانە","ربط الحسابات والأرصدة الافتتاحية بالإشارة"],max:5000,min:1,fields:[account,field("section",["Section","بەش","القسم"],"choice",[
   choose("assets",["Assets","سامانەکان","الأصول"]),choose("liabilities",["Liabilities","پابەندییەکان","الالتزامات"]),choose("net_assets",["Net assets","سامانی خاوێن","صافي الأصول"]),choose("unclosed_result",["Unclosed result","ئەنجامی دانەخراو","النتيجة غير المقفلة"])]),line,field("opening_balance",["Opening balance (debit + / credit −)","باڵانسی سەرەتا (قەرزدار + / قەرزدەر −)","الرصيد الافتتاحي (مدين + / دائن −)"],"decimal")]}]},
 3:{fields:[field("method",["Cash flow method","شێوازی جوڵەی نەقدینە","طريقة التدفق النقدي"],"choice",[choose("direct",["Direct","ڕاستەوخۆ","مباشرة"]),choose("indirect",["Indirect","ناڕاستەوخۆ","غير مباشرة"])]),currency,
  field("opening_cash",["Opening cash","نەقدینەی سەرەتا","النقد الافتتاحي"],"decimal"),field("closing_cash",["Closing cash","نەقدینەی کۆتایی","النقد الختامي"],"decimal")],
  groups:[
   {key:"cash_accounts",label:["Cash-equivalent accounts","هەژمارە هاوتاکانی نەقد","حسابات النقد وما يعادله"],fields:[account],scalar:true,max:5000,min:1},
   {key:"operating_activities",label:["Operating activity labels (indirect)","ناوی چالاکییەکانی کارپێکردن (ناڕاستەوخۆ)","مسميات الأنشطة التشغيلية (غير مباشرة)"],fields:[activity],scalar:true,max:500,min:1,indirect:true},
   {key:"operating_adjustments",label:["Evidenced operating adjustments (indirect)","ڕێکخستنە بەڵگەدارەکانی کارپێکردن (ناڕاستەوخۆ)","التسويات التشغيلية الموثقة (غير مباشرة)"],fields:[line,amount,evidence],max:2000,min:0,indirect:true},
   {key:"movements",label:["Classified cash journal movements","جوڵە پۆلێنکراوەکانی تۆماری نەقد","حركات القيود النقدية المصنفة"],fields:[journal,activity,amount,evidence],max:15000,min:0}]},
 60:{fields:[currency,field("department_type",["Approved department type code","کۆدی جۆری بەشی پەسەندکراو","رمز نوع القسم المعتمد"])],groups:[{key:"attribution",label:["Revenue / expense attribution","بەستنەوەی داهات / خەرجی","توزيع الإيرادات والمصروفات"],fields:[journal,field("line_number",["Journal line number","ژمارەی هێڵی تۆمار","رقم سطر القيد"]),field("unit_version_id",["Organizational version ID","ناسێنەری وەشانی یەکە","معرف إصدار الوحدة"]),amount],max:15000,min:0}]},
 62:{fields:[field("scope_reference",["Approved scope reference","ئاماژەی چوارچێوەی پەسەندکراو","مرجع النطاق المعتمد"])],groups:[
  {key:"obligations",label:["Open obligations","پابەندییە ماوەکان","الالتزامات المفتوحة"],fields:[field("obligation_id",["Stable obligation ID","ناسێنەری جێگیری پابەندی","معرف الالتزام الثابت"]),field("category",["Category","پۆل","الفئة"]),currencyCode,evidence,field("gross",["Gross amount","بڕی گشتی","المبلغ الإجمالي"],"decimal"),field("settled_or_released",["Settled or released amount","بڕی یەکلاکراو یان ئازادکراو","المبلغ المسدد أو المحرر"],"decimal")],max:15000,min:0},
  {key:"control_totals",label:["Reconciled currency control totals","کۆی کۆنترۆڵی دراوە یەکلاکراوەکان","إجماليات رقابية مطابقة بالعملة"],fields:[currencyCode,field("outstanding",["Outstanding total","کۆی ماوە","الإجمالي القائم"],"decimal")],max:500,min:1}]},
 63:{fields:[field("assessment_reference",["Assessment reference","ئاماژەی هەڵسەنگاندن","مرجع التقييم"])],groups:[{key:"indicators",label:["Approved indicator definitions and observations","پێناسە و تێبینییە پەسەندکراوەکانی نیشاندەر","تعريفات ومشاهدات المؤشرات المعتمدة"],max:500,min:1,fields:[
  field("code",["Indicator code","کۆدی نیشاندەر","رمز المؤشر"]),field("indicator",["Indicator name","ناوی نیشاندەر","اسم المؤشر"]),field("unit",["Measurement unit","یەکەی پێوانە","وحدة القياس"]),field("observed",["Observed value","بەهای بینراو","القيمة المرصودة"],"decimal"),
  field("comparison",["Comparison","بەراورد","المقارنة"],"choice",[choose("gt",["Greater than (>)","زیاتر لە (>)","أكبر من (>)"]),choose("ge",["At least (≥)","لانیکەم (≥)","على الأقل (≥)"]),choose("lt",["Less than (<)","کەمتر لە (<)","أقل من (<)"]),choose("le",["At most (≤)","لە زۆرترین (≤)","على الأكثر (≤)"]),choose("eq",["Equal (=)","یەکسان (=)","مساوٍ (=)"])]),
  field("threshold",["Approved threshold","سنووری پەسەندکراو","الحد المعتمد"],"decimal"),field("owner_reference",["Responsible owner reference","ئاماژەی بەرپرسیار","مرجع المسؤول"]),field("response",["Response","وەڵام","الاستجابة"]),evidence]}]}
};

const object=(v:unknown):v is Record<string,unknown>=>typeof v==="object"&&v!==null&&!Array.isArray(v);
const valueCompatible=(v:unknown)=>v==null||typeof v==="string"||typeof v==="number";
export function parseGuidedPayload(n:StatementNumber,source:string):Record<string,unknown>|null{
 try{
  const data:unknown=JSON.parse(source);
  if(!object(data))return null;
  const schema=guidedStatementSchema[n];
  const compatible=(f:Field,v:unknown)=>valueCompatible(v)&&(f.kind!=="decimal"||v==null||typeof v==="string");
  if(schema.fields.some(f=>!compatible(f,data[f.key])))return null;
  for(const g of schema.groups){
   const list=data[g.key];
   if(list===undefined)continue;
   if(!Array.isArray(list)||list.length>g.max||list.some(row=>g.scalar?!valueCompatible(row):!object(row)||g.fields.some(f=>!compatible(f,row[f.key]))))return null;
  }
  return data;
 }catch{return null;}
}
export function updateGuidedRow(payload:Record<string,unknown>,group:Group,index:number,key:string,value:string){
 const rows=[...(payload[group.key] as unknown[]??[])];
 rows[index]=group.scalar?value:{...(rows[index] as Record<string,unknown>),[key]:value};
 return {...payload,[group.key]:rows};
}
const input="w-full min-w-0 rounded-md border p-2 text-sm";
const button="rounded-md border px-3 py-2 text-sm font-semibold disabled:opacity-50";
function Entry({field:f,value,onChange,language}:{field:Field;value:unknown;onChange:(v:string)=>void;language:string}){
 const display=value==null?"":String(value);
 const t=(l:Label)=>tReport(l,language);
 return <label className="block min-w-0 text-sm">{t(f.label)}
  {f.kind==="choice"?<select className={input} value={display} onChange={e=>onChange(e.target.value)}>
   <option value="">{t(text.choose)}</option>
   {display&&!f.choices?.some(c=>c.value===display)&&<option value={display}>{display}</option>}
   {f.choices?.map(c=><option key={c.value} value={c.value}>{t(c.label)}</option>)}
  </select>:<input type={f.kind==="date"?"date":"text"} inputMode={f.kind==="decimal"?"decimal":undefined} dir={f.kind==="decimal"?"ltr":undefined} className={input} value={display} onChange={e=>onChange(e.target.value)}/>}
 </label>;
}
function Rows({group,payload,onChange,language}:{group:Group;payload:Record<string,unknown>;onChange:(v:Record<string,unknown>)=>void;language:string}){
 const t=(l:Label)=>tReport(l,language),rows=payload[group.key] as unknown[]??[];
 const pageSize=25,[page,setPage]=useState(0),active=Math.min(page,Math.max(0,Math.ceil(rows.length/pageSize)-1));
 const update=(list:unknown[])=>onChange({...payload,[group.key]:list});
 return <fieldset className="min-w-0 space-y-2 rounded border p-3">
  <legend className="px-2 text-sm font-semibold">{t(group.label)} <bdi>({rows.length})</bdi></legend>
  {!rows.length&&<p className="text-sm text-slate-600">{t(text.empty)}</p>}
  {rows.slice(active*pageSize,(active+1)*pageSize).map((row,i)=>{
   const index=active*pageSize+i;
   return <div className="space-y-2 rounded bg-slate-50 p-2" key={index}>
    <div className="flex items-center justify-between gap-2"><bdi>#{index+1}</bdi><button type="button" className={button} aria-label={t(text.remove)+" "+(index+1)} onClick={()=>update(rows.filter((_,j)=>j!==index))}>{t(text.remove)}</button></div>
    <div className="grid gap-2 sm:grid-cols-2">{group.fields.map(f=><Entry key={f.key} language={language} field={f} value={group.scalar?row:(row as Record<string,unknown>)[f.key]} onChange={value=>onChange(updateGuidedRow(payload,group,index,f.key,value))}/>)}</div>
   </div>;
  })}
  <div className="flex flex-wrap gap-2">
   <button type="button" className={button} disabled={rows.length>=group.max} onClick={()=>{update([...rows,group.scalar?"":Object.fromEntries(group.fields.map(f=>[f.key,null]))]);setPage(Math.floor(rows.length/pageSize));}}>{t(text.add)}</button>
   {active>0&&<button type="button" className={button} onClick={()=>setPage(active-1)}>{t(text.prev)}</button>}
   {(active+1)*pageSize<rows.length&&<button type="button" className={button} onClick={()=>setPage(active+1)}>{t(text.next)}</button>}
  </div>
 </fieldset>;
}
export default function StatementGuidedInputs({number,source,onChange,language}:{number:StatementNumber;source:string;onChange:(v:string)=>void;language:string}){
 const payload=parseGuidedPayload(number,source),schema=guidedStatementSchema[number];
 if(!payload)return <p className="rounded border border-amber-400 p-2 text-sm" role="alert">{tReport(text.incompatible,language)}</p>;
 const update=(value:Record<string,unknown>)=>onChange(JSON.stringify(value,null,2));
 return <div className="space-y-3">
  <p className="text-xs text-slate-600">{tReport(text.decimal,language)}</p>
  <div className="grid gap-2 sm:grid-cols-2">{schema.fields.map(f=><Entry key={f.key} field={f} language={language} value={payload[f.key]} onChange={value=>update({...payload,[f.key]:value})}/>)}</div>
  {schema.groups.filter(g=>!g.indirect||payload.method==="indirect").map(g=><Rows key={g.key} group={g} language={language} payload={payload} onChange={update}/>)}
 </div>;
}
