import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view attendance records."},{status:403});
  const query=new URL(request.url).searchParams,page=query.get("page")??"1",employee=query.get("employee"),date=query.get("date");
  if(!/^[1-9]\d{0,4}$/.test(page)||Number(page)>20000||(employee!==null&&!uuid(employee))||(date!==null&&!dateOk(date)))
   return NextResponse.json({error:"Invalid attendance register filters."},{status:400});
  const client=await createClient(),{data,error}=await client.rpc("attendance_daily_register_page",{
   p_offset:(Number(page)-1)*50,p_limit:50,p_employee:employee,p_on:date
  });
  if(error?.code==="42501") return NextResponse.json({error:"You do not have permission to view attendance records."},{status:403});
  if(error)throw error;
  return NextResponse.json({success:true,...data},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance register query failed.");return NextResponse.json({error:"Unable to retrieve attendance records."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","record"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance recording requires HR employee-register access."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.employee_id)||!dateOk(b.attendance_date)||typeof b.attendance_status!=="string"||!b.attendance_status.trim()||
   !(b.schedule_assignment_id===undefined||b.schedule_assignment_id===null||b.schedule_assignment_id===""||uuid(b.schedule_assignment_id))||
   !Array.isArray(b.sessions)||(b.notes!==undefined&&b.notes!==null&&(typeof b.notes!=="string"||b.notes.length>2000)))
   return NextResponse.json({error:"Enter a valid employee, date, configured status and session list."},{status:400});
  const s=await createClient();
  const {data:policy,error:policyError}=await s.rpc("attendance_policy_context",{p_effective_from:b.attendance_date,p_effective_to:b.attendance_date});
  if(policyError){if(policyError.code==="42501")return NextResponse.json({error:"You are not authorized to access Attendance policy."},{status:403});return NextResponse.json({error:policyError.message},{status:400});}
  if(!uuid(policy?.id))return NextResponse.json({error:"An approved Attendance policy covering this date is required."},{status:400});
  const {data,error}=await s.from("attendance_daily_records").insert({
   employee_id:b.employee_id,attendance_date:b.attendance_date,schedule_assignment_id:b.schedule_assignment_id||null,
   attendance_status:b.attendance_status,sessions:b.sessions,notes:typeof b.notes==="string"?b.notes.trim()||null:null,policy_setting_id:policy.id
  }).select("id,version").single();
  if(error){if(error.code==="23505")return NextResponse.json({error:"An attendance record already exists for this employee and date."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to record attendance."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22007"||error.code==="22008"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id,version:data.version},{status:201});
 }catch{console.error("Attendance record creation failed.");return NextResponse.json({error:"Unable to create attendance record."},{status:500});}
}