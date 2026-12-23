import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {studentRegisterPage} from "@/src/lib/student-register-pagination";
const validId=(id:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
export async function GET(request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("student_finance","view_audit"))||!(await requirePermission("audit","view")))
   return NextResponse.json({error:"Student finance and general audit permissions are required."},{status:403});
  const {id}=await context.params;if(!validId(id))return NextResponse.json({error:"A valid student identifier is required."},{status:400});
  const pager=studentRegisterPage(new URL(request.url).searchParams.get("page"));
  if(!pager)return NextResponse.json({error:"Invalid register page."},{status:400});
  const supabase=await createClient();
  const {data,error}=await supabase.rpc("student_finance_audit_page",{p_student:id,p_offset:pager.offset,p_limit:pager.limit});
  if(error?.code==="42501")return NextResponse.json({error:"Student finance and general audit permissions are required."},{status:403});
  if(error){console.error("Student finance audit query failed.");return NextResponse.json({error:"Unable to retrieve student audit history."},{status:500});}
  return NextResponse.json({success:true,audit_history:data?.rows??[],count:data?.count??0,page:pager.page});
 }catch{return NextResponse.json({error:"Unable to load student audit history."},{status:500});}
}
