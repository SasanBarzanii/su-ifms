import { getDemoRecordEvidence,type DemoRecordEvidence } from "./records";
import { createHash } from "node:crypto";
import type { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX, validateJournalEntryBody } from "@/src/lib/journal-entry-validation";
import { aiModuleById, authorizedAiModules, canPrepareJournalProposal, type AiModuleId } from "./catalog";
import { boundedText, containsObviousSensitiveText, parseJournalProposal, readPolicies, type AiQuestion, type JournalProposal, type PolicySource } from "./contract";

type Database=Awaited<ReturnType<typeof createClient>>;
type Fact={label:string;count?:number;state:"available"|"unavailable"};
export type Context={module:AiModuleId;policies:PolicySource[];policyAvailability:"available"|"unavailable";facts:Fact[];records?:DemoRecordEvidence[]};
type Account={id:string;account_code:string;account_name:string};
export type JournalOptions={currency:string;period:{id:string;start_date:string;end_date:string};accounts:Account[]};

type CountDefinition={table:string;label:string;permission:string;filter?:{column:string;value:string|boolean|null|"selected-date"}};
const countFact=(table:string,label:string,permission:string,filter?:CountDefinition["filter"]):CountDefinition=>({table,label,permission,filter});
const factsByModule:Partial<Record<AiModuleId,readonly CountDefinition[]>>={
  dashboard:[countFact("journal_entries","Posted journal records (not a monetary total)","accounting.view",{column:"status",value:"posted"}),countFact("expense_records","Submitted expense records","expenses.view",{column:"status",value:"submitted"}),countFact("payroll_runs","Reconciled payroll runs","payroll.view",{column:"status",value:"reconciled"})],
  ledger:[countFact("journal_entries","Journal records on the selected date (all statuses)","accounting.view",{column:"entry_date",value:"selected-date"}),countFact("journal_entries","All posted journal records (not a monetary total)","accounting.view",{column:"status",value:"posted"})],
  journals:[countFact("journal_entries","Journal register records","accounting.view"),countFact("journal_entries","Submitted journals awaiting review","accounting.view",{column:"status",value:"submitted"}),countFact("journal_entries","Journal drafts","accounting.view",{column:"status",value:"draft"})],
  periods:[countFact("accounting_periods","Accounting period records","accounting.view"),countFact("accounting_periods","Open accounting periods","accounting.view",{column:"status",value:"open"})],
  accounts:[countFact("chart_of_accounts","Chart of accounts records","accounting.view"),countFact("chart_of_accounts","Active chart of accounts records","accounting.view",{column:"is_active",value:true})],
  currencies:[countFact("exchange_rates","Exchange rate records","accounting.view")],
  students:[countFact("students","Accessible student register records","student_finance.view"),countFact("students","Non-archived student records","student_finance.view",{column:"archived_at",value:null}),countFact("student_enrollments","Accessible enrollment records","student_finance.view")],
  tuition:[countFact("student_tuition_accounts","Accessible tuition accounts","tuition.view"),countFact("student_tuition_accounts","Active tuition accounts","tuition.view",{column:"status",value:"active"}),countFact("tuition_payments","Recorded receipt records (not net collections)","tuition.view")],
  grants:[countFact("student_grant_awards","Accessible grant award records","student_grants.view"),countFact("student_grant_awards","Approved award records","student_grants.view",{column:"status",value:"approved"}),countFact("student_grant_disbursements","Disbursement records","student_grants.view")],
  hr:[countFact("hr_employees","Accessible employee register records","hr.view"),countFact("hr_employees","Non-archived employee records","hr.view",{column:"archived_at",value:null}),countFact("hr_employment_contracts","Employment contract records","hr.view"),countFact("hr_leave_requests","Accessible leave request records","hr.view_leave_requests")],
  attendance:[countFact("attendance_daily_records","Accessible daily attendance records including versions","attendance.view"),countFact("attendance_daily_records","Attendance records on the selected date including versions","attendance.view",{column:"attendance_date",value:"selected-date"}),countFact("attendance_financial_impact_periods","Attendance financial-impact period records","attendance.view")],
  payroll:[countFact("payroll_runs","Payroll run records visible within current authorization","payroll.view"),countFact("payroll_runs","Submitted Payroll runs awaiting review","payroll.view",{column:"status",value:"submitted"}),countFact("payroll_runs","Reconciled Payroll runs","payroll.view",{column:"status",value:"reconciled"})],
  procurement:[countFact("purchase_orders","Accessible purchase order records","procurement.view"),countFact("purchase_orders","Submitted purchase orders","procurement.view",{column:"status",value:"submitted"}),countFact("purchase_orders","Completed purchase orders","procurement.view",{column:"status",value:"completed"}),countFact("suppliers","Accessible supplier records","procurement.view")],
  expenses:[countFact("expense_records","Accessible expense records","expenses.view"),countFact("expense_records","Submitted expense records","expenses.view",{column:"status",value:"submitted"}),countFact("expense_records","Approved expense records (not necessarily settled)","expenses.view",{column:"status",value:"approved"})],
  assets:[countFact("fixed_assets","Accessible fixed asset records","assets.view"),countFact("fixed_assets","Active fixed assets","assets.view",{column:"status",value:"active"}),countFact("fixed_assets","Disposed fixed assets","assets.view",{column:"status",value:"disposed"})],
  reports:[countFact("journal_entries","Posted journal source records (not a report total)","accounting.view",{column:"status",value:"posted"})],
  audit:[countFact("audit_logs","Audit events visible within current authorization","audit.view")],
  settings:[countFact("roles","Role records visible within current authorization","roles.view")],
};

/** Bounded projections of existing, already-authorized private-register RPCs.
 * Do not send raw rows, actors, line items, reasons, references, or IDs. A
 * truncated page is not a complete population or financial total. */
async function privateRegisterFacts(db:Database,module:AiModuleId,question:AiQuestion,permissions:readonly string[]):Promise<Fact[]>{
  const unavailable=(label:string):Fact=>({label,state:"unavailable"});
  const available=(label:string,count:number):Fact=>({label,state:"available",count});
  try{
    if(module==="budget"&&permissions.includes("budget.view")){
      const year=Number(question.effectiveDate.slice(0,4));
      const response=await db.rpc("read_budget_workflow",{p_year:year,p_offset:0});
      const allocations=response.data?.allocations;
      if(response.error||!Array.isArray(allocations))return [unavailable("Authorized budget allocation page")];
      if(allocations.length>50)return [available("First-page budget allocations (at least; use full register)",50)];
      if(!allocations.every(a=>a&&typeof a.closed==="boolean"))return [unavailable("Authorized budget allocation classifications")];
      return [available("Budget allocations in selected calendar-number fiscal year",allocations.length),
        available("Open budget allocations in selected calendar-number fiscal year",allocations.filter(a=>!a.closed).length)];
    }
    if(module==="procurement"&&permissions.some(p=>["purchase_requisitions.view_own","purchase_requisitions.review"].includes(p))){
      const response=await db.rpc("read_purchase_requisitions",{p_offset:0});const rows=response.data;
      if(response.error||!Array.isArray(rows))return [unavailable("Authorized requisition register")];
      if(rows.length>50)return [available("First-page authorized requisitions (at least; use full register)",50)];
      return [available("Authorized requisition records",rows.length),available("Authorized requisitions with no recorded decision",rows.filter(r=>r&&r.decision===null).length)];
    }
  }catch{return [unavailable("Authorized register summary")];}
  return [];
}

/** The authenticated user's own client applies all existing RLS. No names, IDs,
 * salaries, student balances or unrestricted table rows are returned to the model. */
export async function getContext(db:Database,question:AiQuestion,permissions:readonly string[],mode:"synthetic"|"live"="synthetic"):Promise<Context[]> {
  // No context lookup may start unless the actor has both assistant and module rights.
  const allowed=new Set(authorizedAiModules(permissions).map(m=>m.id));
  if(!permissions.includes("ai_sib.use")||question.modules.some(m=>!allowed.has(m)))throw Error("AI context not authorized");
  return Promise.all(question.modules.map(async module=>{
    const [policies,facts,privateFacts,records]=await Promise.all([
      db.rpc(mode==="live"?"ai_sib_live_policy_context":"ai_sib_policy_context",{p_module:module,p_on_date:question.effectiveDate}),
      Promise.all((factsByModule[module]??[]).filter(f=>permissions.includes(f.permission)).map(async f=>{
        try{
          let query=db.from(f.table).select("id",{head:true,count:"exact"});
          if(f.filter)query=f.filter.value===null?query.is(f.filter.column,null):query.eq(f.filter.column,f.filter.value==="selected-date"?question.effectiveDate:f.filter.value);
          const {count,error}=await query;
          return !error&&typeof count==="number"&&Number.isSafeInteger(count)&&count>=0
            ?{label:f.label,count,state:"available" as const}:{label:f.label,state:"unavailable" as const};
        }catch{return {label:f.label,state:"unavailable" as const};}
      })),
      privateRegisterFacts(db,module,question,permissions),
      getDemoRecordEvidence(db,module,question,permissions,mode)
    ]);
    const rows=policies.error?null:readPolicies(policies.data);
    return {module,policies:rows??[],policyAvailability:rows?"available":"unavailable",facts:[...facts,...privateFacts],...(records.length?{records}:{})};
  }));
}

export async function getJournalOptions(db:Database,question:AiQuestion,contexts:Context[],permissions:readonly string[]):Promise<JournalOptions|null>{
  if(!question.allowJournalProposal||!question.modules.includes("journals")||!canPrepareJournalProposal(permissions))return null;
  const journalContext=contexts.find(c=>c.module==="journals");
  // An existing exact reference is a source/correction investigation, not a new manual proposal.
  if(journalContext?.records?.some(r=>r.state==="found"||r.state==="ambiguous"))return null;
  const currency=journalContext?.policies.find(p=>p.key==="ledger.currency"&&p.state==="authoritative_ledger")?.value;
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
  if(!question.allowJournalProposal||!options||!raw||typeof raw!=="object"||Array.isArray(raw))return null;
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

/** Scoped compensation and attendance rules are not institution-wide. A
 * general question gets scope/version metadata, not a specific rate. Share
 * the value only when an exact authorized scope identifier was referenced. */
function scopedPolicyRequested(question:AiQuestion,policy:PolicySource):boolean{
  if(!policy.scope)return true;
  const parts=policy.scope.split("/").map(x=>x.trim()).filter(Boolean);
  const terms=policy.key==="attendance.scoped_financial_rules"?parts.slice(1):policy.key==="payroll.scoped_configuration"?parts.slice(0,1):[policy.scope];
  const text=[question.question,...question.history.filter(t=>t.role==="user").slice(-1).map(t=>t.text)].join(" ").toLocaleLowerCase("en");
  return terms.some(term=>{
    const value=term.toLocaleLowerCase("en");
    if(value.length<2)return false;
    let start=text.indexOf(value);
    while(start!==-1){
      const end=start+value.length;
      if((start===0||!/[\p{L}\p{N}_-]/u.test(text[start-1]))&&(end===text.length||!/[\p{L}\p{N}_-]/u.test(text[end])))return true;
      start=text.indexOf(value,start+1);
    }
    return false;
  });
}

export function modelContext(question:AiQuestion,contexts:Context[],options:JournalOptions|null){
  // Keep entire entries or omit them explicitly. Never truncate policy JSON into an apparent valid rule.
  let remaining=5200;
  const included=contexts.map(c=>{
    const policies=c.policies.map(p=>{
      const value=p.value;
      if(typeof value!=="string")return p;
      if(p.scope&&!scopedPolicyRequested(question,p)){
        const {value:_,...meta}=p;void _;
        return {...meta,state:"withheld" as const};
      }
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
