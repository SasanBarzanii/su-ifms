import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance assignment management and HR access are required."},{status:403});
  const url=new URL(request.url),scope=url.searchParams.get("scope"),target_id=url.searchParams.get("target_id"),date=url.searchParams.get("date");
  if(!["department","group"].includes(String(scope))||!uuid(target_id)||!dateOk(date))return NextResponse.json({error:"A valid assignment scope, target and effective date are required."},{status:400});
  const s=await createClient();
  const {data,error}=await s.rpc("attendance_schedule_assignment_preview",{p_scope:scope,p_target_id:target_id,p_effective_date:date});
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to preview this assignment."},{status:403});throw error;}
  return NextResponse.json({success:true,preview:data},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance assignment preview failed.");return NextResponse.json({error:"Unable to preview affected employees."},{status:500});}
}
