import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","approve_financial_policies"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"You do not have permission to approve Attendance financial policies."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.policy_id)||!["approved","rejected"].includes(String(b.decision))||
   (b.decision==="approved"&&(typeof b.approval_reference!=="string"||!b.approval_reference.trim()||b.approval_reference.length>300))||
   (b.decision_note!==undefined&&b.decision_note!==null&&(typeof b.decision_note!=="string"||b.decision_note.length>2000)))
   return NextResponse.json({error:"Enter a valid decision and approval reference."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_financial_policy_decisions").insert({
   policy_id:b.policy_id,decision:b.decision,approval_reference:typeof b.approval_reference==="string"?b.approval_reference.trim()||null:null,
   decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:error.message},{status:403});if(error.code==="23505")return NextResponse.json({error:"This policy has already been decided."},{status:409});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance financial policy decision failed.");return NextResponse.json({error:"Unable to record financial policy decision."},{status:500});}
}