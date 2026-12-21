import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","manage_modes"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Operating mode management and HR access are required."},{status:403});
  const s=await createClient();
  const [u,g,e]=await Promise.all([
   s.from("hr_organisational_units").select("id,unit_code,unit_type,name,name_ku,name_ar").eq("is_active",true).order("name").limit(2000),
   s.from("attendance_schedule_groups").select("id,group_code,name,name_ku,name_ar").eq("is_active",true).order("name").limit(1000),
   s.from("hr_employees").select("id,employee_number,full_name").is("archived_at",null).order("employee_number").limit(5000)
  ]);
  if(u.error||g.error||e.error)throw u.error||g.error||e.error;
  return NextResponse.json({success:true,departments:u.data??[],groups:g.data??[],employees:e.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance operating mode target query failed.");return NextResponse.json({error:"Unable to retrieve operating mode targets."},{status:500});}
}
