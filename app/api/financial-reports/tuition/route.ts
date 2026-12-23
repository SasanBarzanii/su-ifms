import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { privateReportHeaders } from "@/src/lib/reporting-workspace";
import { renderTuitionReport } from "@/src/lib/tuition-report-print";

const reject=(error:string,status:number)=>Response.json({error},{status,headers:privateReportHeaders});
const viewSize=100,printLimit=500;
const validDate=(date:string|null)=>!date||(/^\d{4}-\d{2}-\d{2}$/.test(date)
  && Number.isFinite(Date.parse(date)) && new Date(date).toISOString().slice(0,10)===date);

export async function GET(request:Request){
 try{
  for(const [module,action] of [["reports","view"],["reports","view_student_finance"],["student_finance","view"],["tuition","view"]] as const){
   if(!(await requirePermission(module,action)))return reject("report_forbidden",403);
  }
  const {searchParams}=new URL(request.url);
  const report=Number(searchParams.get("report")||15),page=Number(searchParams.get("page")||1);
  const format=searchParams.get("format")||"view",language=searchParams.get("language")||"EN";
  const start=searchParams.get("start_date")||null,end=searchParams.get("end_date")||null,year=searchParams.get("year")||null;
  if(!Number.isInteger(report)||report<15||report>23||!Number.isInteger(page)||page<1||page>10001
    ||!["view","pdf"].includes(format)||!["EN","KU","AR"].includes(language)
    ||!validDate(start)||!validDate(end)||(start&&end&&start>end)||(year&&!/^\d{4}-\d{4}$/.test(year))){
   return reject("report_invalid_filters",400);
  }
  if(format==="pdf"&&!(await requirePermission("reports","export_student_finance")))return reject("report_forbidden",403);
  const db=await createClient();
  const {data,error}=await db.rpc("get_tuition_financial_report_page",{
   p_report:report,p_start:start,p_end:end,p_year:year,
   p_limit:format==="pdf"?printLimit:viewSize,p_offset:format==="pdf"?0:(page-1)*viewSize,
  });
  if(error)return reject(error.code==="42501"?"report_forbidden":"report_query_failed",error.code==="42501"?403:500);
  if(!data||!Array.isArray(data.rows)||!data.rows.every((row:unknown)=>row!==null&&typeof row==="object"&&!Array.isArray(row))
    ||!Number.isSafeInteger(data.count)||data.count<0)return reject("report_query_failed",500);
  if(format==="pdf"&&data.reconciliation_required===true)return reject("tuition_report_reconciliation_required",422);
  if(format==="pdf"&&(data.count>printLimit||data.rows.length!==data.count))return reject("report_export_narrow_range",422);
  const audit=await db.rpc("record_financial_report_request",{
   p_report_id:"financial-"+report+"-tuition",p_output_format:format,
   p_filters:{start_date:start,end_date:end,academic_year:year,...(format==="view"?{page}:{}),language},
  });
  if(audit.error)return reject("report_audit_unavailable",503);
  if(format==="pdf")return new Response(renderTuitionReport(report,language,{start,end,year},data.rows,data.totals?.by_currency??[]),{headers:{
   ...privateReportHeaders,"Content-Type":"text/html; charset=utf-8",
   "Content-Security-Policy":"default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
  }});
  return Response.json({success:true,report_number:report,page,rows:data.rows,count:data.count,totals:data.totals,reconciliation_required:data.reconciliation_required===true},{headers:privateReportHeaders});
 }catch{return reject("report_query_failed",500);}
}
