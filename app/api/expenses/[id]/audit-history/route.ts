import { registryPage, registryMeta } from "@/src/lib/operational-registry";
import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export async function GET(_request:Request,{params}:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("expenses","view")))return NextResponse.json({error:"You do not have permission to view expenses."},{status:403});
  if(!(await requirePermission("expenses","view_audit"))||!(await requirePermission("audit","view")))return NextResponse.json({success:true,audit_history:null,audit_history_available:false});
  const {id}=await params;if(!UUID.test(id))return NextResponse.json({error:"Invalid expense record ID."},{status:400});
  const supabase=await createClient();
  const paging=registryPage(_request);if(!paging)return NextResponse.json({error:"Invalid page."},{status:400});
  const {data,error,count}=await supabase.from("audit_logs").select("action,description,created_at",{count:"exact"}).eq("module","expenses").eq("record_id",id).order("created_at",{ascending:false}).order("id",{ascending:false}).range(paging.offset,paging.end);
  if(error){console.error("Expense audit history query failed.");return NextResponse.json({error:"Unable to retrieve expense audit history."},{status:500});}
  return NextResponse.json({success:true,audit_history:(data??[]).map(x=>({action:x.action,description:x.description,created_at:x.created_at})),audit_history_available:true,pagination:registryMeta(paging.page,count,(data??[]).length)});
 }catch{return NextResponse.json({error:"Unable to retrieve expense audit history."},{status:500});}
}
