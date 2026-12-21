import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\\d{4}-\\d{2}-\\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const optionalNumber=(v:unknown)=>v===undefined||v===null||v===""||(typeof v==="number"&&Number.isFinite(v)&&v>=0);
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const [p,d]=await Promise.all([
   s.from("attendance_financial_policies").select("id,scope_type,employee_id,group_id,organisational_unit_id,selector_value,event_type,calculation_method,fixed_amount,percentage,base_amount,rate_amount,rate_unit,formula,currency_code,rounding_scale,rounding_method,effective_from,effective_to,policy_note,created_by,created_at").order("created_at",{ascending:false}).limit(2000),
   s.from("attendance_financial_policy_decisions").select("policy_id,decision,decision_note,approval_reference,decided_by,decided_at").limit(2000)
  ]);
  if(p.error||d.error)throw p.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.policy_id,x]));
  return NextResponse.json({success:true,policies:(p.data??[]).map(x=>({...x,decision:decisions.get(x.id)??null,status:decisions.get(x.id)?.decision??"pending"}))},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance financial policy query failed.");return NextResponse.json({error:"Unable to retrieve Attendance financial policies."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_financial_policies"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance financial policy management and HR access are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const scopes=["employee","group","department","employee_rank","employee_category","university"];
  const events=["full_day_absence","partial_absence","late_arrival","early_departure"];
  const methods=["fixed_amount","percentage","rate_based","formula_based"];
  if(!scopes.includes(String(b.scope_type))||!events.includes(String(b.event_type))||!dateOk(b.effective_from)||
   (b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||
   (b.calculation_method!==undefined&&b.calculation_method!==null&&b.calculation_method!==""&&!methods.includes(String(b.calculation_method)))||
   !optionalNumber(b.fixed_amount)||!optionalNumber(b.percentage)||!optionalNumber(b.base_amount)||!optionalNumber(b.rate_amount)||
   (b.currency_code!==undefined&&b.currency_code!==null&&b.currency_code!==""&&(typeof b.currency_code!=="string"||!/^[A-Z]{3}$/.test(b.currency_code)))||
   (b.rounding_scale!==undefined&&b.rounding_scale!==null&&b.rounding_scale!==""&&(!Number.isInteger(Number(b.rounding_scale))||Number(b.rounding_scale)<0||Number(b.rounding_scale)>8))||
   (b.rounding_method!==undefined&&b.rounding_method!==null&&b.rounding_method!==""&&!["half_up","truncate","ceiling","floor"].includes(String(b.rounding_method)))||
   (b.rate_unit!==undefined&&b.rate_unit!==null&&b.rate_unit!==""&&!["minute","hour","session","day"].includes(String(b.rate_unit)))||
   (b.formula!==undefined&&b.formula!==null&&(typeof b.formula!=="object"||Array.isArray(b.formula)))||
   (b.policy_note!==undefined&&b.policy_note!==null&&(typeof b.policy_note!=="string"||b.policy_note.length>2000)))
   return NextResponse.json({error:"Enter a valid policy scope, event, effective period and optional calculation settings."},{status:400});
  if(b.effective_to&&String(b.effective_to)<String(b.effective_from))return NextResponse.json({error:"The effective end date cannot precede the start date."},{status:400});
  const scope=String(b.scope_type),selector=["employee_rank","employee_category"].includes(scope);
  if((scope==="employee"&&!uuid(b.employee_id))||(scope==="group"&&!uuid(b.group_id))||(scope==="department"&&!uuid(b.organisational_unit_id))||
   (selector&&(typeof b.selector_value!=="string"||!b.selector_value.trim()||b.selector_value.length>200))||
   (!selector&&b.selector_value!==undefined&&b.selector_value!==null&&b.selector_value!==""))
   return NextResponse.json({error:"The selected scope requires its matching employee, group, department or exact HR rank/category."},{status:400});
  const s=await createClient();
  const payload={
   scope_type:scope,employee_id:scope==="employee"?b.employee_id:null,group_id:scope==="group"?b.group_id:null,
   organisational_unit_id:scope==="department"?b.organisational_unit_id:null,selector_value:selector?String(b.selector_value).trim():null,
   event_type:b.event_type,calculation_method:b.calculation_method||null,
   fixed_amount:b.fixed_amount===""||b.fixed_amount===undefined?null:b.fixed_amount,
   percentage:b.percentage===""||b.percentage===undefined?null:b.percentage,
   base_amount:b.base_amount===""||b.base_amount===undefined?null:b.base_amount,
   rate_amount:b.rate_amount===""||b.rate_amount===undefined?null:b.rate_amount,
   rate_unit:b.rate_unit||null,formula:b.formula||null,currency_code:b.currency_code||null,
   rounding_scale:b.rounding_scale===""||b.rounding_scale===undefined?null:b.rounding_scale,
   rounding_method:b.rounding_method||null,effective_from:b.effective_from,effective_to:b.effective_to||null,
   policy_note:typeof b.policy_note==="string"?b.policy_note.trim()||null:null
  };
  const {data,error}=await s.from("attendance_financial_policies").insert(payload).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this policy."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance financial policy creation failed.");return NextResponse.json({error:"Unable to create Attendance financial policy."},{status:500});}
}