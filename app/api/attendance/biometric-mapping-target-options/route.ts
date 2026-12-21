import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if((!(await requirePermission("attendance","manage_device_mappings"))&&!(await requirePermission("attendance","approve_device_mappings")))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Device mapping management or approval and HR access are required."},{status:403});
  const s=await createClient();
  const [d,decisions,e,runs]=await Promise.all([
   s.from("attendance_biometric_devices").select("id,device_code,display_name,adapter_key,timezone_name").order("display_name").limit(1000),
   s.from("attendance_biometric_device_decisions").select("device_id,decision").eq("decision","approved").limit(1000),
   s.from("hr_employees").select("id,employee_number,full_name,appointment_date,separation_date").is("archived_at",null).order("employee_number").limit(5000),
   s.from("attendance_biometric_sync_runs").select("id,device_id,status,finished_at,received_count,stored_count,duplicate_count").order("created_at",{ascending:false}).limit(3000)
  ]);
  if(d.error||decisions.error||e.error||runs.error)throw d.error||decisions.error||e.error||runs.error;
  const approved=new Set((decisions.data??[]).map(x=>x.device_id)),latest=new Map<string,typeof runs.data[number]>();
  for(const run of runs.data??[])if(!latest.has(run.device_id))latest.set(run.device_id,run);
  return NextResponse.json({success:true,devices:(d.data??[]).filter(x=>approved.has(x.id)).map(x=>({...x,status:'approved',last_sync:latest.get(x.id)??null})),employees:e.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric mapping target query failed.");return NextResponse.json({error:"Unable to retrieve approved devices and employees."},{status:500});}
}
