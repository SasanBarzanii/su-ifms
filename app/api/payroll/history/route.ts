import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { payrollFailure, payrollPrivateHeaders, payrollQuery } from "@/src/lib/payroll-ui-contract";
import { attendanceRegisterPage } from "@/src/lib/attendance-register-page";
export async function GET(request:Request){
 try{
  const q=payrollQuery(request.url),page=attendanceRegisterPage(request);
  if(!q?.orgUnit||!q.period||!page)return payrollFailure("22023");
  if(!(await requirePermission("payroll","view")))return payrollFailure("42501");
  const supabase=await createClient();
  const {data,error}=await supabase.rpc("payroll_history_page",{p_org_unit_id:q.orgUnit,p_period_id:q.period,p_offset:page.offset,p_limit:50});
  return error?payrollFailure(error.code,error.message):Response.json(data,{headers:payrollPrivateHeaders});
 }catch{return payrollFailure();}
}
