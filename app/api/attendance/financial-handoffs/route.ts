import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const forbidden=(e:unknown)=>!!e&&typeof e==="object"&&"code" in e&&(e as {code:string}).code==="42501";
const invalid=(e:unknown)=>!!e&&typeof e==="object"&&"code" in e&&["P0001","23514","22P02","23505"].includes((e as {code:string}).code);
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const params=new URL(request.url).searchParams;
  const detailBatch=params.get("detail_batch_id");
  if(detailBatch!==null){
   const detail=params.get("detail"),page=attendanceRegisterPage(request);
   if(!uuid(detailBatch)||!page||(detail!=="items"&&detail!=="periods"))return NextResponse.json({error:"Invalid handoff details."},{status:400});
   const columns=detail==="items"?"id,batch_id,period_id,period_start,period_end,impact_id,employee_id,employee_number,attendance_date,event_type,proposed_amount,currency_code,source_record_id,source_event_ids,source_mode,created_at":"id,period_id,period_start,period_end,period_version,period_status,total_amount,currency_code,impact_count,attendance_financial_impact_periods(employee_id)";
   const table=detail==="items"?"attendance_payroll_handoff_items":"attendance_payroll_handoff_periods";
   const {data,error}=await s.from(table).select(columns).eq("batch_id",detailBatch).order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
   if(error)throw error;
   const rows=data??[];
   return NextResponse.json({success:true,rows:rows.slice(0,attendanceRegisterPageSize),has_more:rows.length>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
  }
  const batchId=params.get("batch_id");
  if(batchId){
   if(!(await requirePermission("attendance","export_financial_impacts")))return NextResponse.json({error:"Attendance financial export permission is required to retrieve a Payroll payload."},{status:403});
   if(!uuid(batchId))return NextResponse.json({error:"Invalid handoff batch ID."},{status:400});
   const {data,error}=await s.from("attendance_payroll_handoff_payloads").select("batch_id,payload,payload_hash,created_at").eq("batch_id",batchId).maybeSingle();
   if(error)throw error;if(!data)return NextResponse.json({error:"Handoff payload not found."},{status:404});
   return NextResponse.json({success:true,batch:data},{headers:{"Cache-Control":"no-store"}});
  }
  const ePage=attendanceRegisterPage(request,"eligible_page"),bPage=attendanceRegisterPage(request,"batch_page");
  if(!ePage||!bPage)return NextResponse.json({error:"Invalid page."},{status:400});
  const [periods,batches]=await Promise.all([
   s.rpc("attendance_handoff_eligible_page",{p_offset:ePage.offset,p_limit:attendanceRegisterPageSize+1}),
   s.from("attendance_payroll_handoff_batches").select("id,batch_reference,consumer_system,contract_version,period_ids,handoff_action,supersedes_batch_ids,period_count,item_count,payload_hash,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(bPage.offset,bPage.end)
  ]);
  if(periods.error||batches.error)throw periods.error||batches.error;
  const eligiblePeriods=(periods.data??[]).slice(0,attendanceRegisterPageSize) as {employee_id:string}[];
  const batchRows=(batches.data??[]).slice(0,attendanceRegisterPageSize);
  const batchIds=batchRows.map(x=>x.id);
  const [acks,employees]=await Promise.all([
   batchIds.length?s.from("attendance_payroll_handoff_acknowledgements").select("id,batch_id,outcome,external_reference,acknowledged_by,acknowledged_at").in("batch_id",batchIds):{data:[],error:null},
   eligiblePeriods.length?s.from("hr_employees").select("id,employee_number,full_name").in("id",[...new Set(eligiblePeriods.map(p=>p.employee_id))]):{data:[],error:null}
  ]);
  const error=acks.error||employees.error;if(error)throw error;
  const ackMap=new Map((acks.data??[]).map(x=>[x.batch_id,x]));
  return NextResponse.json({
   success:true,employees:employees.data??[],eligiblePeriods,items:[],
   batches:batchRows.map(x=>({...x,payload:null,acknowledgement:ackMap.get(x.id)??null})),
   acknowledgements:acks.data??[],
   eligible_has_more:(periods.data??[]).length>attendanceRegisterPageSize,batch_has_more:(batches.data??[]).length>attendanceRegisterPageSize
  },{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance Payroll handoff lookup failed.");return NextResponse.json({error:"Unable to retrieve Attendance Payroll handoffs."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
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
