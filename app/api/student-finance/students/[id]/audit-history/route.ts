import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
const validId=(id:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
export async function GET(_request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("student_finance","view_audit"))||!(await requirePermission("audit","view")))
   return NextResponse.json({error:"Student finance and general audit permissions are required."},{status:403});
  const {id}=await context.params;if(!validId(id))return NextResponse.json({error:"A valid student identifier is required."},{status:400});
  const supabase=await createClient();
  const {data,error}=await supabase.from("audit_logs").select("action,description,created_at")
   .eq("module","student_finance").eq("record_id",id).order("created_at",{ascending:false}).limit(100);
  if(error){console.error("Student finance audit query failed.");return NextResponse.json({error:"Unable to retrieve student audit history."},{status:500});}
  return NextResponse.json({success:true,audit_history:data??[]});
 }catch{return NextResponse.json({error:"Unable to load student audit history."},{status:500});}
}
