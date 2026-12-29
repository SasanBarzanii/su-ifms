import type { createClient } from "@/src/lib/supabase-server";
import type { AiModuleId } from "./catalog";
import { containsObviousSensitiveText,type AiQuestion } from "./contract";

type Db=Awaited<ReturnType<typeof createClient>>;
export type DemoRecordEvidence={reference:string;kind:string;state:"found"|"not_visible"|"ambiguous"|"unavailable";fields?:Record<string,string|boolean|null>};
type Definition={table:string;referenceColumn:string;kind:string;permission:string;fields:readonly string[];select:string};
const definitions:Partial<Record<AiModuleId,Definition>>={
 students:{table:"students",referenceColumn:"student_number",kind:"Student register record",permission:"student_finance.view",fields:["admission_date","archived_at"],select:"admission_date,archived_at"},
 hr:{table:"hr_employees",referenceColumn:"employee_number",kind:"Employee register record",permission:"hr.view",fields:["employment_type","employment_status","appointment_date","separation_date","archived_at"],select:"employment_type,employment_status,appointment_date,separation_date,archived_at"},
 tuition:{table:"tuition_payments",referenceColumn:"receipt_number",kind:"Tuition receipt (original amount, not net collections)",permission:"tuition.view",fields:["payment_date","currency","amount","payment_method"],select:"payment_date,currency,amount::text,payment_method"},
 periods:{table:"accounting_periods",referenceColumn:"period_name",kind:"Accounting period",permission:"accounting.view",fields:["start_date","end_date","status","financial_year"],select:"start_date,end_date,status,financial_year::text"},
 ledger:{table:"journal_entries",referenceColumn:"entry_number",kind:"Journal entry evidence (not a ledger monetary total)",permission:"accounting.view",fields:["entry_date","status","posted_at"],select:"entry_date,status,posted_at"},
 procurement:{table:"purchase_orders",referenceColumn:"po_number",kind:"Purchase order record",permission:"procurement.view",fields:["order_date","status","currency_code","workflow_total","procurement_method","purchasing_category"],select:"order_date,status,currency_code,workflow_total::text,procurement_method,purchasing_category"},
 expenses:{table:"expense_records",referenceColumn:"reference_number",kind:"Expense record (approval status, not settlement)",permission:"expenses.view",fields:["expense_date","due_date","status","currency_code","amount","net_amount","tax_and_fees","expense_type","category"],select:"expense_date,due_date,status,currency_code,amount::text,net_amount::text,tax_and_fees::text,expense_type,category"},
 assets:{table:"fixed_assets",referenceColumn:"asset_tag",kind:"Asset register record",permission:"assets.view",fields:["acquisition_date","status","currency_code","acquisition_cost","residual_value","disposal_date"],select:"acquisition_date,status,currency_code,acquisition_cost::text,residual_value::text,disposal_date"},
 accounts:{table:"chart_of_accounts",referenceColumn:"account_code",kind:"Chart of accounts record",permission:"accounting.view",fields:["account_type","normal_balance","is_active","is_postable"],select:"account_type,normal_balance,is_active,is_postable"},
 journals:{table:"journal_entries",referenceColumn:"reference_number",kind:"Journal record by reference",permission:"accounting.view",fields:["entry_number","entry_date","status","posted_at"],select:"entry_number,entry_date,status,posted_at"},
 grants:{table:"student_grant_awards",referenceColumn:"approval_reference",kind:"Grant award by approval reference",permission:"student_grants.view",fields:["status","start_date","end_date","currency","award_amount"],select:"status,start_date,end_date,currency,award_amount::text"},
};

export function demoReferences(text:string):string[]{
 return [...new Set((text.match(/\bDEMO-[A-Z0-9][A-Z0-9-]{1,55}\b/gi)??[]).map(x=>x.toUpperCase()))].slice(0,2);
}
/** Live identifiers come from the user's actual question, not a pre-seeded
 * DEMO prefix or generated SQL. Bounded exact lookups only. Quoted references
 * also allow institutional identifiers whose format is not known in advance. */
export function liveReferences(text:string):string[]{
 const out:string[]=[];
 const add=(x:string)=>{const v=x.trim();if(v.length>=2&&v.length<=80&&!containsObviousSensitiveText(v)&&!/^\d{4}-\d{2}-\d{2}$/.test(v)&&!out.includes(v))out.push(v);};
 for(const m of text.matchAll(/["“‘']([\p{L}\p{N}][\p{L}\p{N} ./_-]{0,79})["”’']/gu))add(m[1]);
 for(const m of text.matchAll(/(?:reference|receipt|student number|employee number|invoice number|account code|asset tag|purchase order|journal number|period name|رقم الطالب|رقم الموظف|رقم القيد|مرجع|ژمارەی خوێندکار|ژمارەی کارمەند)\s*(?:[:#=]\s*)?([\p{L}\p{N}][\p{L}\p{N}./_-]{1,79})/giu))if(/\d/.test(m[1]))add(m[1]);
 for(const m of text.matchAll(/(?:^|[^\p{L}\p{N}])([A-Z][A-Z0-9]{1,24}(?:[-_/.][A-Z0-9]{1,24})+|[A-Z]{2,12}\d{2,20})(?=$|[^\p{L}\p{N}])/giu))if(/\d/.test(m[1]))add(m[1]);
 return out.slice(0,2);
}
function project(row:unknown,fields:readonly string[]):Record<string,string|boolean|null>|null{
 if(!row||typeof row!=="object"||Array.isArray(row))return null;
 const r=row as Record<string,unknown>,result:Record<string,string|boolean|null>={};
 for(const field of fields){
  const v=r[field];
  if(v===null||typeof v==="boolean")result[field]=v;
  else if(typeof v==="string"&&v.length<=100&&!containsObviousSensitiveText(v))result[field]=v;
  // Do not convert database amounts through JavaScript floating-point.
 }
 return result;
}
/** User explicitly identifies a permitted record; never browse free-form names,
 * IDs, private notes, salary records or unbounded institutional data. The user's
 * authenticated client and existing RLS remain the authority. */
export async function getDemoRecordEvidence(db:Db,module:AiModuleId,q:AiQuestion,permissions:readonly string[],mode:"synthetic"|"live"="synthetic"):Promise<DemoRecordEvidence[]>{
 const extract=mode==="live"?liveReferences:demoReferences;
 const definition=definitions[module];const current=extract(q.question);
 const refs=current.length?current:extract(q.history.filter(t=>t.role==="user").slice(-1).map(t=>t.text).join(" "));
 if(!definition||!permissions.includes(definition.permission)||!refs.length)return [];
 const direct=Promise.all(refs.map(async reference=>{
  const base={reference,kind:definition.kind};
  try{
   const {data,error}=await db.from(definition.table).select(definition.select).eq(definition.referenceColumn,reference).limit(2);
   if(error||!Array.isArray(data))return {...base,state:"unavailable" as const};
   if(!data.length)return {...base,state:"not_visible" as const};
   if(data.length!==1)return {...base,state:"ambiguous" as const};
   const fields=project(data[0],definition.fields);
   return fields?{...base,state:"found" as const,fields}:{...base,state:"unavailable" as const};
  }catch{return {...base,state:"unavailable" as const};}
 }));
 if(mode!=="live"||module!=="tuition"||!permissions.includes("student_finance.view"))return direct;
 const balances=await Promise.all(refs.map(async reference=>{
   const base={reference,kind:"Current correction-aware tuition totals by academic year and currency"};
   try{
     const {data,error}=await db.rpc("ai_sib_live_tuition_totals",{p_reference:reference});
     if(error||!Array.isArray(data)||data.length>12)return [{...base,state:"unavailable" as const}];
     return data.map(row=>({...base,state:"found" as const,fields:project(row,["academic_year","currency","assessed","net_paid","outstanding"])??{}}));
   }catch{return [{...base,state:"unavailable" as const}];}
 }));
 return [...await direct,...balances.flat()];
}
