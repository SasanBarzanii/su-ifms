import type { createClient } from "@/src/lib/supabase-server";
import type { AiModuleId } from "./catalog";
import { containsObviousSensitiveText,type AiQuestion } from "./contract";

type Db=Awaited<ReturnType<typeof createClient>>;
export type DemoRecordEvidence={reference:string;kind:string;state:"found"|"not_visible"|"ambiguous"|"unavailable";fields?:Record<string,string|boolean|null>};
type Definition={table:string;referenceColumn:string;kind:string;permission:string;fields:readonly string[];select:string};
const definitions:Partial<Record<AiModuleId,Definition>>={
 students:{table:"students",referenceColumn:"student_number",kind:"Student register record",permission:"student_finance.view",fields:["admission_date","archived_at"],select:"admission_date,archived_at"},
 hr:{table:"hr_employees",referenceColumn:"employee_number",kind:"Employee register record",permission:"hr.view",fields:["employment_type","employment_status","appointment_date","separation_date","archived_at"],select:"employment_type,employment_status,appointment_date,separation_date,archived_at"},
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
/** User explicitly provides a synthetic reference; never browse free-form names,
 * IDs, private notes, salary records or unbounded institutional data. The user's
 * authenticated client and existing RLS remain the authority. */
export async function getDemoRecordEvidence(db:Db,module:AiModuleId,q:AiQuestion,permissions:readonly string[]):Promise<DemoRecordEvidence[]>{
 const definition=definitions[module];const current=demoReferences(q.question);
 const refs=current.length?current:demoReferences(q.history.filter(t=>t.role==="user").slice(-1).map(t=>t.text).join(" "));
 if(!definition||!permissions.includes(definition.permission)||!refs.length)return [];
 return Promise.all(refs.map(async reference=>{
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
}
