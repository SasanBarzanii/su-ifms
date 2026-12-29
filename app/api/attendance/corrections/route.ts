import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","correct")))return NextResponse.json({error:"You do not have permission to request attendance corrections."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.record_id)||typeof b.proposed_status!=="string"||!b.proposed_status.trim()||!Array.isArray(b.proposed_sessions)||
   typeof b.reason!=="string"||!b.reason.trim()||b.reason.length>2000||
   !(b.proposed_notes===undefined||b.proposed_notes===null||typeof b.proposed_notes==="string"&&b.proposed_notes.length<=2000))
   return NextResponse.json({error:"Enter a valid correction, sessions and reason."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_daily_record_correction_requests").insert({
   record_id:b.record_id,proposed_status:b.proposed_status.trim(),proposed_sessions:b.proposed_sessions,
   proposed_notes:typeof b.proposed_notes==="string"?b.proposed_notes.trim()||null:null,reason:b.reason.trim()
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:error.message},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22007"||error.code==="22008"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance correction request failed.");return NextResponse.json({error:"Unable to request attendance correction."},{status:500});}
}