import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { validateEnrollment } from "@/src/lib/student-finance-validation";
const validId=(id:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
export async function POST(request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("student_finance","manage_enrollments")))return NextResponse.json({error:"You do not have permission to manage enrollments."},{status:403});
  const {id}=await context.params;if(!validId(id))return NextResponse.json({error:"A valid student identifier is required."},{status:400});
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateEnrollment(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid enrollment details."},{status:400});
  const d=v.data,supabase=await createClient();
  const {data,error}=await supabase.rpc("add_student_enrollment",{p_student_id:id,p_academic_year:d.academic_year,p_faculty_name:d.faculty_name,p_department_name:d.department_name,p_study_level:d.study_level,p_study_mode:d.study_mode,p_enrollment_start_date:d.enrollment_start_date,p_enrollment_end_date:d.enrollment_end_date,p_is_current:d.is_current});
  if(error){if(error.code==="PA001"||error.code==="PA002")return NextResponse.json({error:error.code==="PA001"?"No approved Student Finance academic options apply on this date. Configure and approve them in Institutional Configuration.":"Select a study level and study mode approved for the effective date."},{status:400});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to manage enrollments."},{status:403});if(error.code==="P0002")return NextResponse.json({error:"Student not found or archived."},{status:404});console.error("Student enrollment RPC failed.");return NextResponse.json({error:"Unable to add enrollment. Check the academic year and enrollment details."},{status:400});}
  return NextResponse.json({success:true,id:data,message:"Enrollment record added."},{status:201});
 }catch{return NextResponse.json({error:"Unable to add enrollment."},{status:500});}
}
