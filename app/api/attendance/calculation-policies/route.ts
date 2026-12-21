import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\\d{4}-\\d{2}-\\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const [p,d]=await Promise.all([
   s.from("attendance_calculation_policies").select("id,scope_type,employee_id,group_id,organisational_unit_id,selector_value,rules,effective_from,effective_to,policy_note,created_by,created_at").order("created_at",{ascending:false}).limit(1000),
   s.from("attendance_calculation_policy_decisions").select("policy_id,decision,decision_note,decided_by,decided_at").limit(1000)
  ]);
  if(p.error||d.error)throw p.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.policy_id,x]));
  return NextResponse.json({success:true,policies:(p.data??[]).map(x=>({...x,decision:decisions.get(x.id)??null,status:decisions.get(x.id)?.decision??"pending"}))},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance calculation policy query failed.");return NextResponse.json({error:"Unable to retrieve calculation policies."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_calculation_policies"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Calculation policy management and HR view permissions are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const scopes=["employee","group","department","employee_rank","employee_category","university"];
  if(!scopes.includes(String(b.scope_type))||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||!b.rules||typeof b.rules!=="object"||Array.isArray(b.rules)||(b.policy_note!==undefined&&b.policy_note!==null&&(typeof b.policy_note!=="string"||b.policy_note.length>2000)))return NextResponse.json({error:"Enter a valid policy scope, effective period and rule object."},{status:400});
  const scope=String(b.scope_type);
  const selector=scope==="employee_rank"||scope==="employee_category";
  if((scope==="employee"&&!uuid(b.employee_id))||(scope==="group"&&!uuid(b.group_id))||(scope==="department"&&!uuid(b.organisational_unit_id))||(selector&&(typeof b.selector_value!=="string"||!b.selector_value.trim()||b.selector_value.length>200))||(!selector&&b.selector_value!==undefined&&b.selector_value!==null))return NextResponse.json({error:"The selected policy scope requires its matching employee, group, department or HR category/rank."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_calculation_policies").insert({
   scope_type:scope,employee_id:scope==="employee"?b.employee_id:null,group_id:scope==="group"?b.group_id:null,
   organisational_unit_id:scope==="department"?b.organisational_unit_id:null,selector_value:selector?String(b.selector_value).trim():null,
   rules:b.rules,effective_from:b.effective_from,effective_to:b.effective_to||null,policy_note:typeof b.policy_note==="string"?b.policy_note.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="23505")return NextResponse.json({error:"This policy already exists."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this policy."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance calculation policy creation failed.");return NextResponse.json({error:"Unable to create calculation policy."},{status:500});}
}