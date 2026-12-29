import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const date=new URL(request.url).searchParams.get("date");
  if(!dateOk(date))return NextResponse.json({error:"A valid effective date is required."},{status:400});
  const s=await createClient(),{data,error}=await s.rpc("attendance_calculation_rules_context",{p_on_date:date});
  if(error)throw error;
  let settings:unknown[]=[];
  if(await requirePermission("policy_settings","view")||await requirePermission("policy_settings","manage")||await requirePermission("policy_settings","approve")){
   const list=await s.rpc("policy_settings_list");if(list.error)throw list.error;
   settings=Array.isArray(list.data)?list.data.filter((x:Record<string,unknown>)=>x.setting_key==="attendance.calculation_rules"):[];
  }
  return NextResponse.json({success:true,context:data,settings},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance calculation rules lookup failed.");return NextResponse.json({error:"Unable to retrieve Attendance calculation rules."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const s=await createClient();
  if(b.action==="create_draft"){
   if(!(await requirePermission("policy_settings","manage")))return NextResponse.json({error:"Institutional policy management permission is required."},{status:403});
   if(!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||
    (b.effective_to&&String(b.effective_to)<String(b.effective_from))||!b.rules||typeof b.rules!=="object"||Array.isArray(b.rules))
    return NextResponse.json({error:"Enter valid rules and an effective date range."},{status:400});
   const {data,error}=await s.rpc("policy_settings_create_draft",{
    p_setting_key:"attendance.calculation_rules",p_category:"Attendance",p_label:"Attendance calculation rules",
    p_description:"Effective-dated rules for lateness, early departure, absence evidence, leave and holiday exemptions.",
    p_value_text:JSON.stringify(b.rules),p_value_type:"json",p_effective_from:b.effective_from,p_effective_to:b.effective_to||null
   });
   if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this policy draft."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
   return NextResponse.json({success:true,id:data},{status:201});
  }
  if(b.action==="approve"){
   if(!(await requirePermission("policy_settings","approve")))return NextResponse.json({error:"Institutional policy approval permission is required."},{status:403});
   if(typeof b.setting_id!=="string"||!/^[0-9a-f-]{36}$/i.test(b.setting_id)||typeof b.approval_reference!=="string"||!b.approval_reference.trim()||b.approval_reference.length>300)
    return NextResponse.json({error:"A valid draft and approval reference are required."},{status:400});
   const {error}=await s.rpc("policy_settings_approve",{p_setting_id:b.setting_id,p_approval_reference:b.approval_reference.trim()});
   if(error){if(error.code==="42501")return NextResponse.json({error:"You cannot approve your own draft or lack approval permission."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
   return NextResponse.json({success:true});
  }
  return NextResponse.json({error:"Unsupported calculation policy action."},{status:400});
 }catch{console.error("Attendance calculation rules change failed.");return NextResponse.json({error:"Unable to save Attendance calculation rules."},{status:500});}
}
