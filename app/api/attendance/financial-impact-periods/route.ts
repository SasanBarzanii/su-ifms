import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const p=await s.from("attendance_financial_impact_periods").select("id,employee_id,period_start,period_end,version,supersedes_id,period_status,total_amount,currency_code,impact_ids,calculation_run_ids,breakdown,reason,created_by,created_at").order("period_start",{ascending:false}).order("version",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(p.error)throw p.error;
  const rows=(p.data??[]).slice(0,attendanceRegisterPageSize);
  const [d,e]=rows.length?await Promise.all([
   s.from("attendance_financial_impact_period_decisions").select("period_id,decision,decision_note,decided_by,decided_at").in("period_id",rows.map(x=>x.id)),
   s.from("hr_employees").select("id,employee_number,full_name,archived_at,appointment_date,separation_date").in("id",[...new Set(rows.map(x=>x.employee_id))])
  ]):[{data:[],error:null},{data:[],error:null}];
  if(d.error||e.error)throw d.error||e.error;
  const decisions=new Map((d.data??[]).map(x=>[x.period_id,x]));
  return NextResponse.json({success:true,periods:rows.map(x=>({...x,decision:decisions.get(x.id)??null})),employees:e.data??[],page:page.page,has_more:(p.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance financial impact periods lookup failed.");return NextResponse.json({error:"Unable to retrieve financial impact periods."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const s=await createClient();
  if(b.action==="aggregate"){
   if(!(await requirePermission("attendance","aggregate_financial_impact_periods"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Financial impact period aggregation and HR view permissions are required."},{status:403});
   if(!uuid(b.employee_id)||!dateOk(b.period_start)||!dateOk(b.period_end)||String(b.period_end)<String(b.period_start))return NextResponse.json({error:"Enter a valid employee and pay-period date range."},{status:400});
   const {data,error}=await s.rpc("attendance_aggregate_financial_impact_period",{p_employee_id:b.employee_id,p_period_start:b.period_start,p_period_end:b.period_end});
   if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to aggregate this period."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
   return NextResponse.json({success:true,result:data},{status:201});
  }
  if(b.action==="decide"){
   if(!(await requirePermission("attendance","approve_financial_impact_periods"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Financial impact period approval permission is required."},{status:403});
   if(!uuid(b.period_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid financial period decision."},{status:400});
   const {data,error}=await s.from("attendance_financial_impact_period_decisions").insert({period_id:b.period_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single();
   if(error){if(error.code==="42501")return NextResponse.json({error:error.message},{status:403});if(error.code==="23505")return NextResponse.json({error:"This period version has already been decided."},{status:409});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
   return NextResponse.json({success:true,id:data.id},{status:201});
  }
  return NextResponse.json({error:"Unsupported financial impact period action."},{status:400});
 }catch{console.error("Attendance financial impact period action failed.");return NextResponse.json({error:"Unable to save the financial impact period action."},{status:500});}
}