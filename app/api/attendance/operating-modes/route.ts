import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\\d{4}-\\d{2}-\\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view operating modes."},{status:403});
  const s=await createClient();
  const [a,d]=await Promise.all([
   s.from("attendance_operating_mode_assignments").select("id,assignment_scope,organisational_unit_id,group_id,employee_id,operating_mode,effective_from,effective_to,change_reason,created_by,created_at").order("created_at",{ascending:false}).limit(2000),
   s.from("attendance_operating_mode_decisions").select("assignment_id,decision,decision_note,decided_by,decided_at").limit(2000)
  ]);
  if(a.error||d.error)throw a.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.assignment_id,x]));
  return NextResponse.json({success:true,assignments:(a.data??[]).map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null}))},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance operating mode query failed.");return NextResponse.json({error:"Unable to retrieve operating modes."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_modes"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Operating mode management and HR access are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const scope=b.assignment_scope;
  const targetValid=scope==="university"?!b.organisational_unit_id&&!b.group_id&&!b.employee_id:
   scope==="department"?uuid(b.organisational_unit_id)&&!b.group_id&&!b.employee_id:
   scope==="group"?uuid(b.group_id)&&!b.organisational_unit_id&&!b.employee_id:
   scope==="employee"?uuid(b.employee_id)&&!b.organisational_unit_id&&!b.group_id:false;
  if(!targetValid||!["manual","biometric"].includes(String(b.operating_mode))||!dateOk(b.effective_from)||
   (b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||
   (b.change_reason!==undefined&&b.change_reason!==null&&(typeof b.change_reason!=="string"||b.change_reason.length>2000)))
   return NextResponse.json({error:"Enter a valid scope, target, operating mode and effective period."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_operating_mode_assignments").insert({
   assignment_scope:scope,organisational_unit_id:scope==="department"?b.organisational_unit_id:null,
   group_id:scope==="group"?b.group_id:null,employee_id:scope==="employee"?b.employee_id:null,
   operating_mode:b.operating_mode,effective_from:b.effective_from,effective_to:b.effective_to||null,
   change_reason:typeof b.change_reason==="string"?b.change_reason.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this mode change."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance operating mode creation failed.");return NextResponse.json({error:"Unable to create operating mode change."},{status:500});}
}
