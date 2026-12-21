import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\\d{4}-\\d{2}-\\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const [r,d]=await Promise.all([
   s.from("attendance_calculation_runs").select("id,employee_id,attendance_date,version,calculation_status,operating_mode,schedule_assignment_id,schedule_id,calculation_policy_id,source_record_id,source_event_ids,policy_snapshot,result,created_by,created_at").order("attendance_date",{ascending:false}).order("created_at",{ascending:false}).limit(2000),
   s.from("attendance_calculation_run_decisions").select("run_id,decision,decision_note,decided_by,decided_at").limit(2000)
  ]);
  if(r.error||d.error)throw r.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.run_id,x]));
  return NextResponse.json({success:true,runs:(r.data??[]).map(x=>({...x,decision:decisions.get(x.id)??null}))},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance calculation runs query failed.");return NextResponse.json({error:"Unable to retrieve calculation results."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","calculate"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance calculation and HR view permissions are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.employee_id)||!dateOk(b.attendance_date))return NextResponse.json({error:"Enter a valid employee and attendance date."},{status:400});
  const s=await createClient(),{data,error}=await s.rpc("attendance_calculate_day",{p_employee_id:b.employee_id,p_attendance_date:b.attendance_date});
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to calculate this Attendance day."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,calculation:data},{status:201});
 }catch{console.error("Attendance daily calculation failed.");return NextResponse.json({error:"Unable to calculate Attendance for this employee and date."},{status:500});}
}