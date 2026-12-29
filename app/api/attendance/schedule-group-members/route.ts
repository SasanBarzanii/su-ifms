import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance group membership and HR access are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.group_id)||!uuid(b.employee_id)||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to)))
   return NextResponse.json({error:"Enter a valid group, employee and effective period."},{status:400});
  if(b.ends_membership_id!==undefined&&b.ends_membership_id!==null&&(!uuid(b.ends_membership_id)||b.effective_to))return NextResponse.json({error:"Choose an approved membership and the first inactive date."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_schedule_group_members").insert({group_id:b.group_id,employee_id:b.employee_id,effective_from:b.effective_from,effective_to:b.effective_to||null,ends_membership_id:b.ends_membership_id||null}).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to add this employee."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance schedule group membership creation failed.");return NextResponse.json({error:"Unable to add employee to schedule group."},{status:500});}
}
