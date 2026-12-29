import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const text=(v:unknown,n:number)=>typeof v==="string"&&v.trim().length>0&&v.length<=n;
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view holiday calendars."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const a=await s.from("attendance_holiday_calendars").select("id,calendar_code,version,name,name_ku,name_ar,effective_from,effective_to,policy_setting_id,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(a.error)throw a.error;
  const rows=(a.data??[]).slice(0,attendanceRegisterPageSize);
  const b=rows.length?await s.from("attendance_holiday_calendar_decisions").select("calendar_id,decision,decision_note,decided_by,decided_at").in("calendar_id",rows.map(x=>x.id)):{data:[],error:null};
  if(b.error)throw b.error;
  const decisions=new Map((b.data??[]).map(x=>[x.calendar_id,x]));
  return NextResponse.json({success:true,calendars:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null})),page:page.page,has_more:(a.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance holiday calendar query failed.");return NextResponse.json({error:"Unable to retrieve holiday calendars."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_calendars")))return NextResponse.json({error:"You do not have permission to create holiday calendars."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!text(b.calendar_code,50)||!text(b.name,200)||!dateOk(b.effective_from)||
   !(b.effective_to===null||b.effective_to===undefined||b.effective_to===""||dateOk(b.effective_to))||
   ![b.name_ku,b.name_ar].every(v=>v===undefined||v===null||typeof v==="string"&&v.length<=200))
   return NextResponse.json({error:"Enter a valid calendar code, name and effective period."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient(),{data:policy,error:policyError}=await s.rpc("attendance_policy_context",{p_effective_from:b.effective_from,p_effective_to:b.effective_to||null});
  if(policyError){if(policyError.code==="42501")return NextResponse.json({error:"You are not authorized to access Attendance policy."},{status:403});return NextResponse.json({error:policyError.message},{status:400});}
  if(!policy?.id)return NextResponse.json({error:"An approved Attendance policy covering the full calendar period is required."},{status:400});
  const {data,error}=await s.from("attendance_holiday_calendars").insert({
   calendar_code:String(b.calendar_code).trim(),name:String(b.name).trim(),name_ku:b.name_ku?String(b.name_ku).trim():null,name_ar:b.name_ar?String(b.name_ar).trim():null,
   effective_from:b.effective_from,effective_to:b.effective_to||null,policy_setting_id:policy.id
  }).select("id,version").single();
  if(error){if(error.code==="23505")return NextResponse.json({error:"That calendar version already exists for this effective period."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this calendar."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id,version:data.version},{status:201});
 }catch{console.error("Attendance holiday calendar creation failed.");return NextResponse.json({error:"Unable to create holiday calendar."},{status:500});}
}