import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","approve_calendar_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Calendar assignment approval requires HR employee-register access."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.assignment_id)||!["approved","rejected"].includes(String(b.decision))||!(b.decision_note===undefined||b.decision_note===null||typeof b.decision_note==="string"&&b.decision_note.length<=2000))return NextResponse.json({error:"Enter a valid calendar assignment decision."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_calendar_assignment_decisions").insert({assignment_id:b.assignment_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:error.message},{status:403});if(error.code==="23505")return NextResponse.json({error:"This calendar assignment has already been decided."},{status:409});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance calendar assignment decision failed.");return NextResponse.json({error:"Unable to record calendar assignment decision."},{status:500});}
}