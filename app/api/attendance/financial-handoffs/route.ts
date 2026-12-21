import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const forbidden=(e:unknown)=>!!e&&typeof e==="object"&&"code" in e&&(e as {code:string}).code==="42501";
const invalid=(e:unknown)=>!!e&&typeof e==="object"&&"code" in e&&["P0001","23514","22P02","23505"].includes((e as {code:string}).code);
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const batchId=new URL(request.url).searchParams.get("batch_id");
  if(batchId){
   if(!(await requirePermission("attendance","export_financial_impacts")))return NextResponse.json({error:"Attendance financial export permission is required to retrieve a Payroll payload."},{status:403});
   if(!uuid(batchId))return NextResponse.json({error:"Invalid handoff batch ID."},{status:400});
   const {data,error}=await s.from("attendance_payroll_handoff_payloads").select("batch_id,payload,payload_hash,created_at").eq("batch_id",batchId).maybeSingle();
   if(error)throw error;if(!data)return NextResponse.json({error:"Handoff payload not found."},{status:404});
   return NextResponse.json({success:true,batch:data},{headers:{"Cache-Control":"no-store"}});
  }
  const [periods,decisions,items,batches,handoffPeriods,acks,employees]=await Promise.all([
   s.from("attendance_financial_impact_periods").select("id,employee_id,period_start,period_end,version,period_status,total_amount,currency_code,impact_ids,created_at").order("created_at",{ascending:false}).limit(2000),
   s.from("attendance_financial_impact_period_decisions").select("id,period_id,decision,decided_by,decided_at,decision_note").eq("decision","approved").limit(2000),
   s.from("attendance_payroll_handoff_items").select("id,batch_id,period_id,period_start,period_end,impact_id,employee_id,employee_number,attendance_date,event_type,proposed_amount,currency_code,source_record_id,source_event_ids,source_mode,created_at").order("created_at",{ascending:false}).order("impact_id",{ascending:true}).limit(5000),
   s.from("attendance_payroll_handoff_batches").select("id,batch_reference,consumer_system,contract_version,period_ids,handoff_action,supersedes_batch_ids,period_count,item_count,payload_hash,created_by,created_at").order("created_at",{ascending:false}).limit(10),
   s.from("attendance_payroll_handoff_periods").select("period_id,batch_id,period_version,period_start,period_end").limit(5000),
   s.from("attendance_payroll_handoff_acknowledgements").select("id,batch_id,outcome,external_reference,acknowledged_by,acknowledged_at").limit(5000),
   s.from("hr_employees").select("id,employee_number,full_name").limit(10000)
  ]);
  const error=periods.error||decisions.error||items.error||batches.error||handoffPeriods.error||acks.error||employees.error;if(error)throw error;
  const batchIds=(batches.data??[]).map(x=>x.id);
  const payloads=batchIds.length?await s.from("attendance_payroll_handoff_payloads").select("batch_id,payload").in("batch_id",batchIds):{data:[],error:null};
  if(payloads.error)throw payloads.error;
  const payloadMap=new Map((payloads.data??[]).map(x=>[x.batch_id,x.payload]));
  const approved=new Map((decisions.data??[]).map(x=>[x.period_id,x]));
  const exported=new Set((items.data??[]).map(x=>x.impact_id));
  const priorHandoffs=new Map((handoffPeriods.data??[]).map(x=>[x.period_id,x]));
  const ackMap=new Map((acks.data??[]).map(x=>[x.batch_id,x]));
  const latest=new Map<string,NonNullable<typeof periods.data>[number]>();
  for(const p of periods.data??[]){
   const key=[p.employee_id,p.period_start,p.period_end].join(":");
   const current=latest.get(key);if(!current||p.version>current.version)latest.set(key,p);
  }
  const eligiblePeriods=Array.from(latest.values()).filter(p=>{
   if(priorHandoffs.has(p.id)||!approved.has(p.id)||!Array.isArray(p.impact_ids))return false;
   const priorVersions=(periods.data??[]).filter(q=>q.employee_id===p.employee_id&&q.period_start===p.period_start&&q.period_end===p.period_end&&q.version<p.version);
   const previous=priorVersions.map(q=>priorHandoffs.get(q.id)).filter(Boolean);
   if(previous.some(h=>!ackMap.has(h!.batch_id)))return false;
   if(p.period_status==="no_impact")return previous.length>0&&p.impact_ids.length===0;
   if(p.period_status==="calculated"&&p.impact_ids.length>0){
    if(previous.length>0)return true;
    return p.impact_ids.every((id:string)=>!exported.has(id));
   }
   return false;
  }).map(p=>({...p,impact_count:p.impact_ids.length,approval:approved.get(p.id)}));
  return NextResponse.json({
   success:true,employees:employees.data??[],eligiblePeriods,items:items.data??[],
   batches:(batches.data??[]).map(x=>({...x,payload:payloadMap.get(x.id)??null,acknowledgement:(acks.data??[]).find(a=>a.batch_id===x.id)??null})),
   acknowledgements:acks.data??[]
  },{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance Payroll handoff lookup failed.");return NextResponse.json({error:"Unable to retrieve Attendance Payroll handoffs."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const s=await createClient();let result:unknown,error:unknown;
  if(b.action==="prepare"){
   if(!(await requirePermission("attendance","export_financial_impacts"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance financial export and HR view permissions are required."},{status:403});
   if(!uuid(b.idempotency_key)||!Array.isArray(b.period_ids)||b.period_ids.length<1||b.period_ids.length>100||!b.period_ids.every(uuid)||new Set(b.period_ids).size!==b.period_ids.length)return NextResponse.json({error:"Select between one and 100 unique approved Attendance pay periods."},{status:400});
   ({data:result,error}=await s.rpc("attendance_prepare_payroll_handoff",{p_period_ids:b.period_ids,p_idempotency_key:b.idempotency_key}));
  }else if(b.action==="acknowledge"){
   if(!(await requirePermission("attendance","acknowledge_financial_handoff"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance handoff acknowledgement and HR view permissions are required."},{status:403});
   if(!uuid(b.batch_id)||!["accepted","rejected"].includes(String(b.outcome))||typeof b.external_reference!=="string"||!b.external_reference.trim()||b.external_reference.length>300||(b.response_payload!==undefined&&(b.response_payload===null||typeof b.response_payload!=="object"||Array.isArray(b.response_payload)||JSON.stringify(b.response_payload).length>10000)))return NextResponse.json({error:"Enter a valid batch acknowledgement and external reference."},{status:400});
   ({data:result,error}=await s.rpc("attendance_acknowledge_payroll_handoff",{p_batch_id:b.batch_id,p_outcome:b.outcome,p_external_reference:b.external_reference.trim(),p_response_payload:b.response_payload??{}}));
  }else return NextResponse.json({error:"Unsupported Payroll handoff action."},{status:400});
  if(error){if(forbidden(error))return NextResponse.json({error:"You are not authorized to perform this Payroll handoff action."},{status:403});if(invalid(error))return NextResponse.json({error:(error as {message?:string}).message??"The Payroll handoff request is invalid."},{status:409});throw error;}
  return NextResponse.json({success:true,result},{status:201});
 }catch{console.error("Attendance Payroll handoff action failed.");return NextResponse.json({error:"Unable to complete the Attendance Payroll handoff action."},{status:500});}
}
