import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","manage_device_mappings"))&&!(await requirePermission("attendance","approve_device_mappings")))return NextResponse.json({error:"Biometric mapping administration permission is required."},{status:403});
  if(!(await requirePermission("hr","view")))return NextResponse.json({error:"HR view permission is required."},{status:403});
  const s=await createClient(),[d,e]=await Promise.all([
   s.from("attendance_biometric_devices").select("id,device_code,display_name").order("device_code").limit(1000),
   s.from("hr_employees").select("id,employee_number,full_name").is("archived_at",null).order("employee_number").limit(5000)
  ]);
  if(d.error||e.error)throw d.error||e.error;
  return NextResponse.json({success:true,devices:d.data??[],employees:e.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric mapping options lookup failed.");return NextResponse.json({error:"Unable to retrieve biometric mapping options."},{status:500});}
}
