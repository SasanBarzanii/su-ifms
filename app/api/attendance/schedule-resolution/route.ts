import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const url=new URL(request.url),employee_id=url.searchParams.get("employee_id"),date=url.searchParams.get("date");
  if(!uuid(employee_id)||!dateOk(date))return NextResponse.json({error:"A valid employee and attendance date are required."},{status:400});
  const s=await createClient();
  const {data,error}=await s.rpc("attendance_resolved_schedule",{p_employee_id:employee_id,p_attendance_date:date});
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to resolve this schedule."},{status:403});throw error;}
  // A directly resolved historical schedule may be outside any register page.
  // Fetch its label by exact ID; never select a schedule from a bounded list.
  let schedule=null;
  if(data?.status==="assigned"&&uuid(data.schedule_id)){
   const result=await s.from("attendance_work_schedules").select("id,schedule_code,version,name,name_ku,name_ar,time_zone").eq("id",data.schedule_id).maybeSingle();
   if(result.error)throw result.error;
   schedule=result.data;
  }
  return NextResponse.json({success:true,resolution:data,schedule},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance schedule resolution failed.");return NextResponse.json({error:"Unable to resolve the employee schedule."},{status:500});}
}
