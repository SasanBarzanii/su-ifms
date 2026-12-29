import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
import {requirePermission} from "@/src/lib/authorization";
const adapters=["generic_pull","generic_push","file_import","api_connector"];
const timeZoneOk=(v:unknown)=>{if(typeof v!=="string"||!v.trim())return false;try{new Intl.DateTimeFormat("en",{timeZone:v});return true;}catch{return false;}};
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","manage_devices"))&&!(await requirePermission("attendance","approve_devices"))&&!(await requirePermission("attendance","manage_device_mappings"))&&!(await requirePermission("attendance","approve_device_mappings"))&&!(await requirePermission("attendance","import_device_events"))&&!(await requirePermission("attendance","review_device_events")))return NextResponse.json({error:"Device management, mapping or event permission is required."},{status:403});
  const page=attendanceRegisterPage(request),runPage=attendanceRegisterPage(request,"runs_page");
  if(!page||!runPage)return NextResponse.json({error:"Invalid page."},{status:400});
  const s=await createClient(),[d,runs]=await Promise.all([
   s.from("attendance_biometric_devices").select("id,device_code,display_name,vendor_name,adapter_key,connection_type,timezone_name,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end),
   s.from("attendance_biometric_sync_runs").select("id,device_id,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary").order("created_at",{ascending:false}).order("id",{ascending:false}).range(runPage.offset,runPage.end)
  ]);
  if(d.error||runs.error)throw d.error||runs.error;
  const rows=(d.data??[]).slice(0,attendanceRegisterPageSize),runRows=(runs.data??[]).slice(0,attendanceRegisterPageSize);
  const [a,labels]=await Promise.all([
   rows.length?s.from("attendance_biometric_device_decisions").select("device_id,decision,decision_note,decided_by,decided_at").in("device_id",rows.map(x=>x.id)):{data:[],error:null},
   runRows.length?s.from("attendance_biometric_devices").select("id,device_code,display_name").in("id",[...new Set(runRows.map(x=>x.device_id))]):{data:[],error:null}
  ]);
  if(a.error||labels.error)throw a.error||labels.error;
  const last=rows.length?await s.rpc("attendance_device_latest_sync",{p_device_ids:rows.map(x=>x.id)}):{data:[],error:null};
  if(last.error)throw last.error;
  const decisions=new Map((a.data??[]).map(x=>[x.device_id,x])),latest=new Map((last.data??[]).map((x:{device_id:string;status:string;finished_at:string|null})=>[x.device_id,x]));
  return NextResponse.json({success:true,devices:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",last_sync:latest.get(x.id)??null})),has_more:(d.data??[]).length>attendanceRegisterPageSize,runs:runRows,runs_more:(runs.data??[]).length>attendanceRegisterPageSize,runDevices:labels.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric device lookup failed.");return NextResponse.json({error:"Unable to retrieve biometric devices."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_devices")))return NextResponse.json({error:"Device management permission is required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(typeof b.device_code!=="string"||!/^[-A-Za-z0-9_.]{1,80}$/.test(b.device_code)||typeof b.display_name!=="string"||!b.display_name.trim()||b.display_name.length>160||
   (b.vendor_name!==undefined&&b.vendor_name!==null&&(typeof b.vendor_name!=="string"||b.vendor_name.length>120))||
   !adapters.includes(String(b.adapter_key))||!["network","file","manual_gateway"].includes(String(b.connection_type))||
   (b.connection_type==="network"&&(typeof b.endpoint_url!=="string"||!/^https?:\/\//i.test(b.endpoint_url)))||
   (b.connection_type!=="network"&&b.endpoint_url!==undefined&&b.endpoint_url!==null&&b.endpoint_url!=="")||
   !timeZoneOk(b.timezone_name)||
   (b.credential_reference!==undefined&&b.credential_reference!==null&&b.credential_reference!==""&&(typeof b.credential_reference!=="string"||!/^vault:[A-Za-z0-9/_-]{1,180}$/.test(b.credential_reference)))||
   (b.connection_options!==undefined&&(!b.connection_options||typeof b.connection_options!=="object"||Array.isArray(b.connection_options)||JSON.stringify(b.connection_options).length>4096)))
   return NextResponse.json({error:"Enter valid device details. Credentials must be stored externally and referenced only by a vault reference."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_biometric_devices").insert({
   device_code:b.device_code,display_name:b.display_name.trim(),vendor_name:typeof b.vendor_name==="string"?b.vendor_name.trim()||null:null,
   adapter_key:b.adapter_key,connection_type:b.connection_type,endpoint_url:b.connection_type==="network"?b.endpoint_url:null,
   timezone_name:typeof b.timezone_name==="string"?b.timezone_name||null:null,
   credential_reference:typeof b.credential_reference==="string"?b.credential_reference||null:null,
   connection_options:b.connection_options??{}
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to register this device."},{status:403});if(error.code==="23505"||error.code==="23514"||error.code==="P0001")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Biometric device registration failed.");return NextResponse.json({error:"Unable to register biometric device."},{status:500});}
}
