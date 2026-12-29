import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { aiModuleById, type AiLanguage, type AiModuleId } from "./catalog";

export const MAX_AI_REQUEST_BYTES=16_000;
export const MAX_QUESTION_CHARS=2500;
export const MAX_ANSWER_CHARS=6000;
export type AiTurn={role:"user"|"assistant";text:string};
export type AiQuestion={question:string;modules:AiModuleId[];effectiveDate:string;language:AiLanguage;history:AiTurn[];allowJournalProposal:boolean;syntheticAcknowledgement?:true;dataAcknowledgement?:true};
export type AiAutoQuestion=Omit<AiQuestion,"modules"|"allowJournalProposal">;
/** The UI never chooses modules or a model. The server resolves the permitted
 * context after reserving a question; caller-supplied module scope is ignored. */
export function parseAutoQuestion(raw:unknown,mode:"synthetic"|"live"="synthetic"):AiAutoQuestion|null{
  const body=object(raw);if(!body||body.autoRoute!==true)return null;
  const parsed=parseQuestion({...body,modules:["dashboard"],allowJournalProposal:false},mode);
  if(!parsed)return null;
  const {modules:_,allowJournalProposal:__,...question}=parsed;void _;void __;return question;
}
export type PolicySource={key:string;scope?:string;state:"approved_effective"|"not_configured"|"too_large"|"authoritative_ledger"|"withheld";version?:number;effective_from?:string;effective_to?:string|null;value_type?:string;value?:string|null};
export type AiCapacity={profile:"free-cloud"|"university-hosted";user_requests_hour:number;shared_requests_day:number;user_spacing_seconds:number;shared_requests_minute:number};
export function readCapacity(raw:unknown):AiCapacity|null {
  const item=object(raw);if(!item||(item.profile!=="free-cloud"&&item.profile!=="university-hosted"))return null;
  const fields=["user_requests_hour","shared_requests_day","user_spacing_seconds","shared_requests_minute"] as const;
  if(fields.some(key=>typeof item[key]!=="number"||!Number.isSafeInteger(item[key])||Number(item[key])<1))return null;
  return {profile:item.profile,user_requests_hour:Number(item.user_requests_hour),shared_requests_day:Number(item.shared_requests_day),user_spacing_seconds:Number(item.user_spacing_seconds),shared_requests_minute:Number(item.shared_requests_minute)};
}
export type JournalProposal={entry_date:string;description:string;reference_number:string;
  accounting_period_id:string;currency:string;lines:{account_id:string;account_code:string;account_name:string;description:string;debit:string;credit:string}[]};

function object(raw:unknown):Record<string,unknown>|null {
  return raw!==null&&typeof raw==="object"&&!Array.isArray(raw)?raw as Record<string,unknown>:null;
}
export function boundedText(raw:unknown,max:number,required=true):string|null {
  if(typeof raw!=="string"||raw.length>max||raw.includes("\0"))return null;
  const text=raw.trim();
  return (required&&!text)?null:text;
}
/** A defense-in-depth screen, not a guarantee of identifying all personal data. */
export function containsObviousSensitiveText(value:string):boolean {
  return /[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}|\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b|\b(?:sk|gsk|sb_secret)_[A-Za-z0-9_-]{12,}\b|(?:password|api.?key|access.?token)\s*[:=]\s*\S+/i.test(value)
    || /(?:\d[ -]?){13,19}/.test(value);
}

export function parseQuestion(raw:unknown,mode:"synthetic"|"live"="synthetic"):AiQuestion|null {
  const body=object(raw);if(!body)return null;
  const question=boundedText(body.question,MAX_QUESTION_CHARS);
  if(!question||(mode==="live"?body.dataAcknowledgement!==true:body.syntheticAcknowledgement!==true)||containsObviousSensitiveText(question))return null;
  if(!Array.isArray(body.modules)||body.modules.length<1||body.modules.length>3||
    new Set(body.modules).size!==body.modules.length||!body.modules.every(m=>aiModuleById(m)))return null;
  if(typeof body.effectiveDate!=="string"||!isIsoDate(body.effectiveDate))return null;
  if(body.language!=="EN"&&body.language!=="KU"&&body.language!=="AR")return null;
  const manualJournal=body.allowJournalProposal===true;
  const accountingModules=["journals","ledger","periods","accounts","currencies"];
  if(body.allowJournalProposal!==undefined&&typeof body.allowJournalProposal!=="boolean")return null;
  if(manualJournal&&(!body.modules.includes("journals")||!body.modules.every(m=>typeof m==="string"&&accountingModules.includes(m))))return null;
  const supplied=body.history??[];
  if(!Array.isArray(supplied)||supplied.length>4)return null;
  const history:AiTurn[]=[];
  for(const item of supplied){
    const turn=object(item);
    if(!turn||(turn.role!=="user"&&turn.role!=="assistant"))return null;
    const text=boundedText(turn.text,1200);
    if(!text||containsObviousSensitiveText(text))return null;
    // Never resend previous generated operational evidence to the provider.
    if(turn.role==="user")history.push({role:"user",text});
  }
  return {question,modules:body.modules as AiModuleId[],effectiveDate:body.effectiveDate,language:body.language,history:history.slice(-2),allowJournalProposal:manualJournal,...(mode==="live"?{dataAcknowledgement:true as const}:{syntheticAcknowledgement:true as const})};
}

export async function readBoundedJson(request:Request):Promise<unknown> {
  if(!request.body||!request.headers.get("content-type")?.toLowerCase().startsWith("application/json")||Number(request.headers.get("content-length"))>MAX_AI_REQUEST_BYTES)return null;
  const reader=request.body.getReader();let bytes=0,text="";const decoder=new TextDecoder("utf-8",{fatal:true});
  try{
    for(;;){const chunk=await reader.read();if(chunk.done)break;bytes+=chunk.value.byteLength;if(bytes>MAX_AI_REQUEST_BYTES){await reader.cancel();return null;}text+=decoder.decode(chunk.value,{stream:true});}
    return JSON.parse(text+decoder.decode()) as unknown;
  }catch{return null;}finally{reader.releaseLock();}
}

export function readPolicies(raw:unknown):PolicySource[]|null {
  if(!Array.isArray(raw)||raw.length>50)return null;
  const result:PolicySource[]=[];
  for(const item of raw){
    const row=object(item);if(!row||typeof row.key!=="string"||!/^\w+(?:\.[\w-]+)+$/.test(row.key))return null;
    if(!["approved_effective","not_configured","too_large","authoritative_ledger","withheld"].includes(String(row.state)))return null;
    const source:PolicySource={key:row.key,state:row.state as PolicySource["state"]};
    if(typeof row.scope==="string"&&row.scope.length<=160&&!containsObviousSensitiveText(row.scope))source.scope=row.scope;
    if(typeof row.version==="number"&&Number.isSafeInteger(row.version)&&row.version>0)source.version=row.version;
    if(typeof row.effective_from==="string"&&isIsoDate(row.effective_from))source.effective_from=row.effective_from;
    if(row.effective_to===null||typeof row.effective_to==="string"&&isIsoDate(row.effective_to))source.effective_to=row.effective_to;
    if(typeof row.value_type==="string")source.value_type=row.value_type.slice(0,30);
    if(typeof row.value==="string"){
      if(/(?:^|[._-])(?:password|secret|token|credential|api[_-]?key|private[_-]?key|device[_-]?key|biometric[_-]?template)(?:$|[._-])/i.test(row.key)||row.value.length>5000||containsObviousSensitiveText(row.value)||/"(?:password|secret|api.?key|access.?token|device.?credential)"\s*:/i.test(row.value)){
        source.state="withheld";
      }else{source.value=row.value;}
    }else if(row.value===null)source.value=null;
    if(source.state==="approved_effective"&&(!source.version||!source.effective_from||source.value===undefined))source.state="withheld";
    result.push(source);
  }
  return result;
}

export function parseJournalProposal(raw:unknown):JournalProposal|null {
  const p=object(raw);if(!p||typeof p.entry_date!=="string"||!isIsoDate(p.entry_date)||typeof p.accounting_period_id!=="string"||!UUID_REGEX.test(p.accounting_period_id)||
   typeof p.currency!=="string"||!/^\p{Lu}{3}$/u.test(p.currency)||!Array.isArray(p.lines)||p.lines.length<2||p.lines.length>12)return null;
  const description=boundedText(p.description,300), reference_number=boundedText(p.reference_number,100,false);if(!description||reference_number===null)return null;
  const lines:JournalProposal["lines"]=[];
  for(const item of p.lines){
    const l=object(item);if(!l||typeof l.account_id!=="string"||!UUID_REGEX.test(l.account_id))return null;
    const account_code=boundedText(l.account_code,80),account_name=boundedText(l.account_name,180),desc=boundedText(l.description,300,false);
    if(!account_code||!account_name||desc===null||typeof l.debit!=="string"||typeof l.credit!=="string"||
      !/^(0|[1-9]\d{0,12})(\.\d{1,2})?$/.test(l.debit)||!/^(0|[1-9]\d{0,12})(\.\d{1,2})?$/.test(l.credit))return null;
    lines.push({account_id:l.account_id,account_code,account_name,description:desc,debit:l.debit,credit:l.credit});
  }
  return {entry_date:p.entry_date,description,reference_number,accounting_period_id:p.accounting_period_id,currency:p.currency,lines};
}
