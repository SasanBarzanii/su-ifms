import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const text=(v:unknown,n:number)=>typeof v==="string"&&v.trim().length>0&&v.length<=n;
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view schedules."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const a=await s.from("attendance_work_schedules").select("id,schedule_code,version,name,name_ku,name_ar,schedule_type,time_zone,effective_from,effective_to,weekly_pattern,policy_setting_id,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(a.error)throw a.error;
  const rows=(a.data??[]).slice(0,attendanceRegisterPageSize);
  const b=rows.length?await s.from("attendance_work_schedule_decisions").select("schedule_id,decision,decision_note,decided_by,decided_at").in("schedule_id",rows.map(x=>x.id)):{data:[],error:null};
  if(b.error)throw b.error;
  const decisions=new Map((b.data??[]).map(x=>[x.schedule_id,x]));
  return NextResponse.json({success:true,schedules:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null})),page:page.page,has_more:(a.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance schedule query failed.");return NextResponse.json({error:"Unable to retrieve work schedules."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_schedules")))return NextResponse.json({error:"You do not have permission to create schedules."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!text(b.schedule_code,50)||!text(b.name,200)||!text(b.schedule_type,100)||!text(b.time_zone,100)||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||
   !Array.isArray(b.weekly_pattern)||b.weekly_pattern.length!==7||
   ![b.name_ku,b.name_ar].every(v=>v===undefined||v===null||typeof v==="string"&&v.length<=200)){
   return NextResponse.json({error:"Enter a valid schedule, effective period and seven-day weekly pattern."},{status:400});
  }
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient();
  const {data:policy,error:policyError}=await s.rpc("attendance_policy_context",{p_effective_from:b.effective_from,p_effective_to:b.effective_to||null});
  if(policyError){if(policyError.code==="42501")return NextResponse.json({error:"You are not authorized to access Attendance policy."},{status:403});return NextResponse.json({error:policyError.message},{status:400});}
  if(!uuid(policy?.id))return NextResponse.json({error:"An approved Attendance policy covering the full schedule period is required."},{status:400});
  const {data,error}=await s.from("attendance_work_schedules").insert({
   schedule_code:String(b.schedule_code).trim(),name:String(b.name).trim(),name_ku:b.name_ku?String(b.name_ku).trim():null,name_ar:b.name_ar?String(b.name_ar).trim():null,
   schedule_type:String(b.schedule_type).trim(),time_zone:String(b.time_zone).trim(),effective_from:b.effective_from,effective_to:b.effective_to||null,
   weekly_pattern:b.weekly_pattern,policy_setting_id:policy.id
  }).select("id").single();
  if(error){if(error.code==="23505")return NextResponse.json({error:"That schedule code already exists."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this schedule."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance schedule creation failed.");return NextResponse.json({error:"Unable to create work schedule."},{status:500});}
}