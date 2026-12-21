import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","manage_calculation_policies"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Calculation policy management and HR view permissions are required."},{status:403});
  const s=await createClient();
  const [e,g,u]=await Promise.all([
   s.rpc("attendance_employee_directory_options"),
   s.from("attendance_schedule_groups").select("id,group_code,name,name_ku,name_ar").eq("is_active",true).order("name").limit(1000),
   s.from("hr_organisational_units").select("id,unit_code,name,name_ku,name_ar").eq("is_active",true).order("name").limit(2000)
  ]);
  if(e.error||g.error||u.error)throw e.error||g.error||u.error;
  return NextResponse.json({success:true,employees:e.data??[],groups:g.data??[],departments:u.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance calculation policy target options failed.");return NextResponse.json({error:"Unable to retrieve calculation policy targets."},{status:500});}
}