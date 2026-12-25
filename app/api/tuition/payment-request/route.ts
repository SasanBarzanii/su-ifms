import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:string|null):v is string=>!!v&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const reply=(v:unknown,status=200)=>NextResponse.json(v,{status,headers:{"Cache-Control":"private, no-store"}});
export async function GET(request:Request){
 try{
  if(!(await requirePermission("tuition","record_payments"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return reply({error:"Not authorized."},403);
  const params=new URL(request.url).searchParams;
  const installment=params.get("installment_id"),key=params.get("request_id");
  if(!uuid(installment)||!uuid(key))return reply({error:"Invalid payment request."},400);
  const db=await createClient();
  const {data,error}=await db.rpc("get_tuition_payment_request",{p_installment:installment,p_request_id:key});
  if(error||!data)return reply({error:"Unable to reconcile payment request."},error?.code==="42501"?403:error?.code==="22023"?400:500);
  return reply(data);
 }catch{return reply({error:"Unable to reconcile payment request."},500);}
}
