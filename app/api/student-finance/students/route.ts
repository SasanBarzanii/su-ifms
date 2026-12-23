import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {studentRegisterPage,studentRegisterSearch} from "@/src/lib/student-register-pagination";
import { validateStudentCreate } from "@/src/lib/student-finance-validation";

export async function GET(request:Request){
 try{
  if(!(await requirePermission("student_finance","view")))return NextResponse.json({error:"You do not have permission to view student records."},{status:403});
  const url=new URL(request.url),term=studentRegisterSearch(url.searchParams.get("q")),pager=studentRegisterPage(url.searchParams.get("page"));
  if(!pager)return NextResponse.json({error:"Invalid register page."},{status:400});
  const showArchived=url.searchParams.get("archived")==="true";
  if(showArchived&&!(await requirePermission("student_finance","archive")))return NextResponse.json({error:"You do not have permission to view archived student records."},{status:403});
  const supabase=await createClient();
  let query=supabase.from("students").select("id,student_number,full_name,full_name_ku,full_name_ar,email,phone,admission_date,archived_at,created_at,student_enrollments(id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,enrollment_end_date,is_current,created_at)",{count:"exact"}).order("created_at",{ascending:false}).order("id",{ascending:false});
  query=showArchived?query.not("archived_at","is",null):query.is("archived_at",null);
  if(term)query=query.or(["student_number","full_name","full_name_ku","full_name_ar"].map(column=>column+".ilike.%"+term+"%").join(","));
  const {data,error,count}=await query.range(pager.offset,pager.offset+pager.limit-1);
  if(error){console.error("Student register query failed.");return NextResponse.json({error:"Unable to retrieve student records."},{status:500});}
  const students=(data??[]).map(s=>({...s,student_enrollments:[...(s.student_enrollments??[])].sort((a,b)=>b.academic_year.localeCompare(a.academic_year)||b.created_at.localeCompare(a.created_at))}));
  return NextResponse.json({success:true,students,count:count??0,page:pager.page});
 }catch{return NextResponse.json({error:"Unable to load student records."},{status:500});}
}

export async function POST(request:Request){
 try{
  if(!(await requirePermission("student_finance","create"))||!(await requirePermission("student_finance","manage_enrollments")))
   return NextResponse.json({error:"Student creation and enrollment permissions are required."},{status:403});
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateStudentCreate(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid student details."},{status:400});
  const d=v.data,supabase=await createClient();
  const {data,error}=await supabase.rpc("create_student_record",{
   p_student_number:d.student_number,p_full_name:d.full_name,p_full_name_ku:d.full_name_ku,p_full_name_ar:d.full_name_ar,
   p_email:d.email,p_phone:d.phone,p_admission_date:d.admission_date,p_academic_year:d.academic_year,
   p_faculty_name:d.faculty_name,p_department_name:d.department_name,p_study_level:d.study_level,p_study_mode:d.study_mode,
   p_enrollment_start_date:d.enrollment_start_date,p_is_current:d.is_current
  });
  if(error){if(error.code==="PA001"||error.code==="PA002")return NextResponse.json({error:error.code==="PA001"?"No approved Student Finance academic options apply on this date. Configure and approve them in Institutional Configuration.":"Select a study level and study mode approved for the effective date."},{status:400});if(error.code==="23505")return NextResponse.json({error:"That student number is already registered."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this student record."},{status:403});console.error("Student creation RPC failed.");return NextResponse.json({error:"Unable to create the student record. Check the student and enrollment details."},{status:400});}
  return NextResponse.json({success:true,id:data,message:"Student record and initial enrollment created."},{status:201});
 }catch{return NextResponse.json({error:"Unable to create the student record."},{status:500});}
}
