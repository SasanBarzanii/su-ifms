import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
const validId=(id:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
export async function POST(_request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("student_finance","archive")))return NextResponse.json({error:"You do not have permission to archive student records."},{status:403});
  const {id}=await context.params;if(!validId(id))return NextResponse.json({error:"A valid student identifier is required."},{status:400});
  const supabase=await createClient(),{error}=await supabase.rpc("archive_student_record",{p_student_id:id});
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to archive this student."},{status:403});if(error.code==="P0002")return NextResponse.json({error:"Student not found or already archived."},{status:404});console.error("Student archive RPC failed.");return NextResponse.json({error:"Unable to archive this student."},{status:400});}
  return NextResponse.json({success:true,message:"Student record archived. Historical enrollment records are preserved."});
 }catch{return NextResponse.json({error:"Unable to archive student record."},{status:500});}
}
