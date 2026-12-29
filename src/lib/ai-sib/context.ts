import { createHash } from "node:crypto";
import type { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX, validateJournalEntryBody } from "@/src/lib/journal-entry-validation";
import { aiModuleById, type AiModuleId } from "./catalog";
import { boundedText, containsObviousSensitiveText, parseJournalProposal, readPolicies, type AiQuestion, type JournalProposal, type PolicySource } from "./contract";

type Database=Awaited<ReturnType<typeof createClient>>;
type Fact={label:string;count?:number;state:"available"|"unavailable"};
export type Context={module:AiModuleId;policies:PolicySource[];policyAvailability:"available"|"unavailable";facts:Fact[]};
type Account={id:string;account_code:string;account_name:string};
export type JournalOptions={currency:string;period:{id:string;start_date:string;end_date:string};accounts:Account[]};

const factsByModule:Partial<Record<AiModuleId,readonly {table:string;label:string;permission:string}[]>>={
  ledger:[{table:"journal_entries",label:"Journal register records (all statuses; not a ledger total)",permission:"accounting.view"}],
  journals:[{table:"journal_entries",label:"Journal register records",permission:"accounting.view"}],
  periods:[{table:"accounting_periods",label:"Accounting period records",permission:"accounting.view"}],
  accounts:[{table:"chart_of_accounts",label:"Chart of accounts records",permission:"accounting.view"}],
  currencies:[{table:"exchange_rates",label:"Exchange rate records",permission:"accounting.view"}],
  students:[{table:"students",label:"Accessible student register records",permission:"student_finance.view"},{table:"student_enrollments",label:"Accessible enrollment records",permission:"student_finance.view"}],
  tuition:[{table:"student_tuition_accounts",label:"Accessible tuition accounts",permission:"tuition.view"},{table:"tuition_payments",label:"Recorded receipt records (not net collections)",permission:"tuition.view"}],
  grants:[{table:"student_grant_awards",label:"Accessible grant award records",permission:"student_grants.view"},{table:"student_grant_disbursements",label:"Disbursement records",permission:"student_grants.view"}],
  hr:[{table:"hr_employees",label:"Accessible employee register records",permission:"hr.view"},{table:"hr_employment_contracts",label:"Employment contract records",permission:"hr.view"}],
  attendance:[{table:"attendance_daily_records",label:"Accessible daily attendance records (all statuses)",permission:"attendance.view"}],
  payroll:[{table:"payroll_runs",label:"Payroll run records visible within current authorization",permission:"payroll.view"}],
  procurement:[{table:"purchase_orders",label:"Accessible purchase order records",permission:"procurement.view"},{table:"suppliers",label:"Accessible supplier records",permission:"procurement.view"}],
  expenses:[{table:"expense_records",label:"Accessible expense records",permission:"expenses.view"}],
  assets:[{table:"fixed_assets",label:"Accessible fixed asset records",permission:"assets.view"}],
};

/** The authenticated user's own client applies all existing RLS. No names, IDs,
 * salaries, student balances or unrestricted table rows are returned to the model. */
export async function getContext(db:Database,question:AiQuestion,permissions:readonly string[]):Promise<Context[]> {
  return Promise.all(question.modules.map(async module=>{
    const [policies,facts]=await Promise.all([
      db.rpc("ai_sib_policy_context",{p_module:module,p_on_date:question.effectiveDate}),
      Promise.all((factsByModule[module]??[]).filter(f=>permissions.includes(f.permission)).map(async f=>{
        try{
          const {count,error}=await db.from(f.table).select("id",{head:true,count:"exact"});
          return !error&&typeof count==="number"&&Number.isSafeInteger(count)&&count>=0
            ?{label:f.label,count,state:"available" as const}:{label:f.label,state:"unavailable" as const};
        }catch{return {label:f.label,state:"unavailable" as const};}
      }))
    ]);
    const rows=policies.error?null:readPolicies(policies.data);
    return {module,policies:rows??[],policyAvailability:rows?"available":"unavailable",facts};
  }));
}

export async function getJournalOptions(db:Database,question:AiQuestion,contexts:Context[],permissions:readonly string[]):Promise<JournalOptions|null>{
  if(!question.modules.includes("journals")||!permissions.includes("accounting.create")||!permissions.includes("accounting.view"))return null;
  const currency=contexts.find(c=>c.module==="journals")?.policies.find(p=>p.key==="ledger.currency"&&p.state==="authoritative_ledger")?.value;
  if(typeof currency!=="string"||!(/^[A-Z]{3}$/.test(currency)))return null;
  const [accounts,periods]=await Promise.all([
    db.from("chart_of_accounts").select("id,account_code,account_name",{count:"exact"}).eq("is_active",true).eq("is_postable",true).order("account_code").limit(60),
    db.from("accounting_periods").select("id,start_date,end_date").eq("status","open").lte("start_date",question.effectiveDate).gte("end_date",question.effectiveDate).limit(2)
  ]);
  if(accounts.error||periods.error||!accounts.data||accounts.count!==accounts.data.length||!periods.data||periods.data.length!==1)return null;
  const rows=accounts.data.filter(a=>typeof a.id==="string"&&UUID_REGEX.test(a.id)&&typeof a.account_code==="string"&&a.account_code.length<=80&&typeof a.account_name==="string"&&a.account_name.length<=180&&!containsObviousSensitiveText(a.account_code+a.account_name));
  if(rows.length!==accounts.data.length||new Set(rows.map(a=>a.account_code)).size!==rows.length)return null;
  return {currency,accounts:rows,period:periods.data[0]};
}

export function makeJournalProposal(raw:unknown,question:AiQuestion,options:JournalOptions|null):JournalProposal|null{
  if(!options||!raw||typeof raw!=="object"||Array.isArray(raw))return null;
  const r=raw as Record<string,unknown>;
  if(r.entry_date!==question.effectiveDate||r.currency!==options.currency||!Array.isArray(r.lines)||r.lines.length<2||r.lines.length>12)return null;
  const description=boundedText(r.description,300), reference_number=boundedText(r.reference_number??"",100,false);
  if(!description||reference_number===null||containsObviousSensitiveText(description+reference_number))return null;
  const lines:JournalProposal["lines"]=[];
  for(const item of r.lines){
    if(!item||typeof item!=="object"||Array.isArray(item))return null;
    const line=item as Record<string,unknown>;
    const account=options.accounts.find(a=>a.account_code===line.account_code);
    const desc=boundedText(line.description??"",300,false);
    if(!account||desc===null||containsObviousSensitiveText(desc)||typeof line.debit!=="string"||typeof line.credit!=="string")return null;
    lines.push({account_id:account.id,account_code:account.account_code,account_name:account.account_name,description:desc,debit:line.debit,credit:line.credit});
  }
  const proposal=parseJournalProposal({entry_date:question.effectiveDate,description,reference_number,accounting_period_id:options.period.id,currency:options.currency,lines});
  if(!proposal||!validateJournalEntryBody(proposal).data)return null;
  return proposal;
}

export function modelContext(question:AiQuestion,contexts:Context[],options:JournalOptions|null){
  // Keep entire entries or omit them explicitly. Never truncate policy JSON into an apparent valid rule.
  let remaining=5200;
  const included=contexts.map(c=>{
    const policies=c.policies.map(p=>{
      const value=p.value;
      if(typeof value!=="string")return p;
      if(value.length<=remaining){remaining-=value.length;return p;}
      const {value:_,...meta}=p;void _;
      return {...meta,state:"too_large" as const};
    });
    return {...c,policies};
  });
  const accountList=options?.accounts.map(a=>({code:a.account_code,name:a.account_name}));
  const journal=options&&JSON.stringify(accountList).length<=2500?{currency:options.currency,period:{start:options.period.start_date,end:options.period.end_date},accounts:accountList}:null;
  return {data:{effectiveDate:question.effectiveDate,modules:included.map(c=>({...c,name:aiModuleById(c.module)?.name})),journal},included,journalAvailable:!!journal};
}

export function proposalFingerprint(context:Context[],options:JournalOptions|null):string|null {
  if(!options||context.some(c=>c.policyAvailability!=="available"))return null;
  return createHash("sha256").update(JSON.stringify({policies:context.map(c=>({module:c.module,policies:c.policies})),options})).digest("hex");
}
