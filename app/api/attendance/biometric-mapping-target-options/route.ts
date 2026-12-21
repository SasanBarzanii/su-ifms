import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","manage_device_mappings"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Device mapping management and HR access are required."},{status:403});
  const s=await createClient();
  const [d,decisions,e]=await Promise.all([
   s.from("attendance_biometric_devices").select("id,device_code,display_name,adapter_key,timezone_name").order("display_name").limit(1000),
   s.from("attendance_biometric_device_decisions").select("device_id,decision").eq("decision","approved").limit(1000),
   s.from("hr_employees").select("id,employee_number,full_name,appointment_date,separation_date").is("archived_at",null).order("employee_number").limit(5000)
  ]);
  if(d.error||decisions.error||e.error)throw d.error||decisions.error||e.error;
  const approved=new Set((decisions.data??[]).map(x=>x.device_id));
  return NextResponse.json({success:true,devices:(d.data??[]).filter(x=>approved.has(x.id)),employees:e.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric mapping target query failed.");return NextResponse.json({error:"Unable to retrieve approved devices and employees."},{status:500});}
}
