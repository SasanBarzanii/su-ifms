import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","approve_assignments")))return NextResponse.json({error:"You do not have permission to approve shared schedule assignments."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.assignment_id)||!["approved","rejected"].includes(String(b.decision))||
   (b.decision_note!==undefined&&b.decision_note!==null&&typeof b.decision_note!=="string"||typeof b.decision_note==="string"&&b.decision_note.length>2000))
   return NextResponse.json({error:"Enter a valid assignment, decision and optional note."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_shared_schedule_assignment_decisions").insert({
   assignment_id:b.assignment_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You cannot approve your own assignment or lack approval permission."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance shared assignment decision failed.");return NextResponse.json({error:"Unable to record shared assignment decision."},{status:500});}
}
