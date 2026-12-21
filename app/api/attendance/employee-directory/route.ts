import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance employee directory requires HR employee-register access."},{status:403});
  const s=await createClient(),{data,error}=await s.rpc("attendance_employee_directory_options");
  if(error){if(error.code==="42501")return NextResponse.json({error:"Attendance employee directory access is not authorized."},{status:403});throw error;}
  return NextResponse.json({success:true,employees:data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance employee directory query failed.");return NextResponse.json({error:"Unable to retrieve employee directory."},{status:500});}
}