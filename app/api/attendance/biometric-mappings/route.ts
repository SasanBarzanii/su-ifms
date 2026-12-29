import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request?:Request){
 try{
  if((!(await requirePermission("attendance","manage_device_mappings"))&&!(await requirePermission("attendance","approve_device_mappings")))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Device mapping permission and HR access are required."},{status:403});
  const page=attendanceRegisterPage(request);if(!page)return NextResponse.json({error:"Invalid page."},{status:400});
  const s=await createClient(),m=await s.from("attendance_biometric_employee_mappings").select("id,device_id,device_user_key,employee_id,effective_from,effective_to,mapping_reason,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(m.error)throw m.error;
  const rows=(m.data??[]).slice(0,attendanceRegisterPageSize);
  const [d,e]=await Promise.all([
   rows.length?s.from("attendance_biometric_mapping_decisions").select("mapping_id,decision,decision_note,decided_by,decided_at").in("mapping_id",rows.map(x=>x.id)):{data:[],error:null},
   rows.length?s.from("hr_employees").select("id,employee_number,full_name").in("id",[...new Set(rows.map(x=>x.employee_id))]):{data:[],error:null}
  ]);
  if(d.error||e.error)throw d.error||e.error;const decisions=new Map((d.data??[]).map(x=>[x.mapping_id,x]));
  return NextResponse.json({success:true,mappings:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending"})),employees:e.data??[],has_more:(m.data??[]).length>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric mapping lookup failed.");return NextResponse.json({error:"Unable to retrieve biometric mappings."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_device_mappings"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Mapping management and HR view permissions are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.device_id)||!uuid(b.employee_id)||typeof b.device_user_key!=="string"||!b.device_user_key.trim()||b.device_user_key.length>200||!dateOk(b.effective_from)||
   (b.effective_to!==undefined&&b.effective_to!==null&&b.effective_to!==""&&!dateOk(b.effective_to))||
   (b.mapping_reason!==undefined&&b.mapping_reason!==null&&(typeof b.mapping_reason!=="string"||b.mapping_reason.length>2000)))return NextResponse.json({error:"Enter a valid device identity mapping and effective period."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The mapping end date cannot precede its start date."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_biometric_employee_mappings").insert({
   device_id:b.device_id,device_user_key:b.device_user_key.trim(),employee_id:b.employee_id,effective_from:b.effective_from,effective_to:b.effective_to||null,
   mapping_reason:typeof b.mapping_reason==="string"?b.mapping_reason.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this mapping."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Biometric mapping creation failed.");return NextResponse.json({error:"Unable to create biometric mapping."},{status:500});}
}
