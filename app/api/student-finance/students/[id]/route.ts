import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { validateStudentUpdate } from "@/src/lib/student-finance-validation";

const validId=(id:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
export async function PATCH(request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("student_finance","edit")))return NextResponse.json({error:"You do not have permission to edit student records."},{status:403});
  const {id}=await context.params;if(!validId(id))return NextResponse.json({error:"A valid student identifier is required."},{status:400});
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateStudentUpdate(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid student details."},{status:400});
  const d=v.data,supabase=await createClient();
  const {error}=await supabase.rpc("update_student_record",{p_student_id:id,p_student_number:d.student_number,p_full_name:d.full_name,p_full_name_ku:d.full_name_ku,p_full_name_ar:d.full_name_ar,p_email:d.email,p_phone:d.phone,p_admission_date:d.admission_date});
  if(error){if(error.code==="23505")return NextResponse.json({error:"That student number is already registered."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to edit this student."},{status:403});if(error.code==="P0002")return NextResponse.json({error:"Student not found or archived."},{status:404});console.error("Student update RPC failed.");return NextResponse.json({error:"Unable to update student details."},{status:400});}
  return NextResponse.json({success:true,message:"Student details updated."});
 }catch{return NextResponse.json({error:"Unable to update student details."},{status:500});}
}
