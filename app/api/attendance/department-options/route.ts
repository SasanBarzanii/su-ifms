import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
export async function GET(){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance assignment management and HR access are required."},{status:403});
  const s=await createClient();
  const {data,error}=await s.from("hr_organisational_units").select("id,unit_code,unit_type,name,name_ku,name_ar,effective_from,effective_to").eq("is_active",true).order("name").limit(2000);
  if(error)throw error;
  return NextResponse.json({success:true,departments:data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance department options query failed.");return NextResponse.json({error:"Unable to retrieve organisational units."},{status:500});}
}
