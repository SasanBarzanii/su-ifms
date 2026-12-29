import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view schedule assignments."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const a=await s.from("attendance_shared_schedule_assignments").select("id,assignment_scope,organisational_unit_id,group_id,schedule_id,effective_from,effective_to,assignment_note,replacement_kind,created_by,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(a.error)throw a.error;
  const rows=(a.data??[]).slice(0,attendanceRegisterPageSize);
  const b=rows.length?await s.from("attendance_shared_schedule_assignment_decisions").select("assignment_id,decision,decision_note,decided_by,decided_at,replaces_assignment_id").in("assignment_id",rows.map(x=>x.id)):{data:[],error:null};
  if(b.error)throw b.error;
  const unitIds=[...new Set(rows.map(x=>x.organisational_unit_id).filter((x):x is string=>typeof x==="string"))];
  const u=unitIds.length&&await requirePermission("hr","view")?await s.from("hr_organisational_units").select("id,unit_code,name,name_ku,name_ar").in("id",unitIds):{data:[],error:null};
  if(u.error)throw u.error;
  const units=new Map((u.data??[]).map(x=>[x.id,x]));
  const decisions=new Map((b.data??[]).map(x=>[x.assignment_id,x]));
  return NextResponse.json({success:true,assignments:rows.map(x=>({...x,department:units.get(x.organisational_unit_id)??null,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null})),page:page.page,has_more:(a.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance shared assignment query failed.");return NextResponse.json({error:"Unable to retrieve shared schedule assignments."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Shared schedule assignment requires Attendance management and HR access."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const scope=b.assignment_scope;
  const targetValid=scope==="department"?uuid(b.organisational_unit_id)&&!b.group_id:scope==="group"?uuid(b.group_id)&&!b.organisational_unit_id:false;
  if(!targetValid||!uuid(b.schedule_id)||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||
   (b.assignment_note!==undefined&&b.assignment_note!==null&&typeof b.assignment_note!=="string"||typeof b.assignment_note==="string"&&b.assignment_note.length>2000))
   return NextResponse.json({error:"Enter a valid department or group, approved schedule and effective period."},{status:400});
  if(b.replacement_kind!==undefined&&b.replacement_kind!==null&&b.replacement_kind!=="permanent"&&b.replacement_kind!=="temporary"||b.replacement_kind==="temporary"&&!b.effective_to)return NextResponse.json({error:"Choose a valid schedule change type and an end date for a temporary replacement."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_shared_schedule_assignments").insert({
   assignment_scope:scope,organisational_unit_id:scope==="department"?b.organisational_unit_id:null,
   group_id:scope==="group"?b.group_id:null,schedule_id:b.schedule_id,effective_from:b.effective_from,effective_to:b.effective_to||null,
   replacement_kind:b.replacement_kind||null,assignment_note:typeof b.assignment_note==="string"?b.assignment_note.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this shared assignment."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance shared assignment creation failed.");return NextResponse.json({error:"Unable to create shared schedule assignment."},{status:500});}
}
