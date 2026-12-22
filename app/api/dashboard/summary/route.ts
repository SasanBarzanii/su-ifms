import { getUserAuthorization } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { boundedReportDates, privateReportHeaders } from "@/src/lib/reporting-workspace";

export async function GET(request:Request) {
 const reply=(value:object,status=200)=>Response.json(value,{status,headers:privateReportHeaders});
 try {
  const auth=await getUserAuthorization();
  if(!auth) return reply({error:"dashboard_unauthenticated"},401);
  if(!auth.permissions.includes("dashboard.view")||!auth.permissions.includes("accounting.view")){
   return reply({error:"dashboard_forbidden"},403);
  }
  const query=new URL(request.url).searchParams;
  const date=boundedReportDates(query.get("start_date"),query.get("end_date"));
  if(!date) return reply({error:"dashboard_invalid_dates"},400);
  const db=await createClient();
  const {data,error}=await db.rpc("get_dashboard_accounting_summary",{p_start:date.start_date,p_end:date.end_date});
  if(error||!data) return reply({error:"dashboard_unavailable"},error?.code==="42501"?403:503);
  return reply({summary:data});
 }catch{return reply({error:"dashboard_unavailable"},503);}
}
