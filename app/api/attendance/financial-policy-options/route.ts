import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  const [manage,calculate,view,hr]=await Promise.all([requirePermission("attendance","manage_financial_policies"),requirePermission("attendance","calculate_financial_impact"),requirePermission("attendance","view"),requirePermission("hr","view")]);
  if((!manage&&!calculate)||!view||!hr)return NextResponse.json({error:"Attendance financial policy and HR access are required."},{status:403});
  const s=await createClient();
  const [e,g,u]=await Promise.all([
   s.rpc("attendance_employee_directory_options"),
   s.from("attendance_schedule_groups").select("id,group_code,name,name_ku,name_ar").eq("is_active",true).order("name").limit(1000),
   s.from("hr_organisational_units").select("id,unit_code,name,name_ku,name_ar").eq("is_active",true).order("name").limit(2000)
  ]);
  if(e.error||g.error||u.error)throw e.error||g.error||u.error;
  return NextResponse.json({success:true,employees:(e.data??[]).map((x:Record<string,unknown>)=>({id:x.id,employee_number:x.employee_number,name:x.full_name})),groups:g.data??[],departments:u.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance financial policy target options failed.");return NextResponse.json({error:"Unable to retrieve financial policy targets."},{status:500});}
}