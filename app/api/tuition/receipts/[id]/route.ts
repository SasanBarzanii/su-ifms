import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const reply=(data:unknown,status=200)=>NextResponse.json(data,{status,headers:{"Cache-Control":"private, no-store"}});
export async function GET(_request:Request,context:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return reply({error:"Permission denied."},403);
  const {id}=await context.params;
  if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id))return reply({error:"Invalid receipt."},400);
  const db=await createClient();
  const {data,error}=await db.rpc("get_tuition_receipt_for_print",{p_payment:id});
  if(error?.code==="42501")return reply({error:"Permission denied."},403);
  if(error?.code==="P0002")return reply({error:"Receipt not found."},404);
  if(error||!data)return reply({error:"Unable to load receipt."},500);
  return reply({success:true,receipt:data});
 }catch{return reply({error:"Unable to load receipt."},500);}
}
