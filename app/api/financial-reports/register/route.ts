import { getUserAuthorization } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { isStatementNumber,statementExportLimit } from "@/src/lib/reports/statement-setup";
import { writeReportWorkbook } from "@/src/lib/reports/workbook";
import { encodeRegisterCsv, mayExportRegister, mayReadRegister, printRegisterHtml, privateReportHeaders, readRegisterQuery } from "@/src/lib/reporting-workspace";

const reject = (error:string,status:number) => Response.json({error},{status,headers:privateReportHeaders});
export async function GET(request:Request) {
  try {
    const auth=await getUserAuthorization();
    if (!auth) return reject("report_unauthenticated",401);
    const query=readRegisterQuery(request.url);
    if (!query) return reject("report_invalid_filters",400);
    const {report,format,filters,page,language}=query;
    if (!mayReadRegister(report,auth.permissions) || (format!=="view" && !mayExportRegister(report,auth.permissions))) {
      return reject("report_forbidden",403);
    }
    const db=await createClient();
    const statement=isStatementNumber(report.n);
    if(!statement){
    const audit=await db.rpc("record_financial_report_request",{
      p_report_id:`financial-${String(report.n).padStart(2,"0")}-${report.slug}`,p_output_format:format,p_filters:filters,
    });
    if (audit.error) return audit.error.code==="42501" ? reject("report_forbidden",403) : reject("report_audit_unavailable",503);
    }
    const maximum=statement?statementExportLimit:100;
    const {data,error}=statement?await db.rpc("get_approved_statement_page",{
      n:report.n,p_filters:filters,p_limit:format==="view"?100:maximum,p_offset:format==="view"?(page-1)*100:0,p_format:format,
    }):await db.rpc(report.operational?"get_operational_report_page":"get_financial_report_page",{
      ...(report.operational?{p_number:report.n}:{p_report_number:report.n}),p_filters:filters,p_limit:100,p_offset:format!=="view"?0:(page-1)*100,
    });
    if (error) {
      if(error.code==="23514"&&error.message==="statement_approved_package_required") return reject("report_statement_setup_required",422);
      if (statement && error.code==="23514" &&
        (error.message==="statement_ledger_currency_missing" || error.message==="statement_ledger_currency_mismatch" ||
         error.message==="statement_invalid_currency")) return reject(error.message,422);
      if(error.code==="22023") return reject("report_invalid_filters",400);
      if(error.code==="23514"&&error.message==="report_other_income_policy_required") return reject("report_policy_required",422);
      return reject(error.code==="42501"?"report_forbidden":"report_query_failed",error.code==="42501"?403:500);
    }
    if(!data||!Array.isArray(data.rows)||!data.rows.every((x:unknown)=>x!==null&&typeof x==="object"&&!Array.isArray(x))||
       !Number.isSafeInteger(data.count)||data.count<0) return reject("report_query_failed",500);
    if(statement&&(!Number.isSafeInteger(data.version)||data.version<1))return reject("report_query_failed",500);
    const documentScope:Record<string,string>=statement?{...filters,statement_version:String(data.version)}:{...filters};
    if(format!=="view") {
      if(data.count>maximum || data.rows.length!==data.count) return reject("report_export_narrow_range",422);
      if(report.domain==="payroll") {
        // Resolve the name from the same permission-filtered unit register as
        // the UI; never trust an arbitrary display label from the URL.
        const {data:workspace,error:unitError}=await db.rpc("payroll_workspace",{p_org_unit_id:null,p_period_id:null});
        if(unitError) return reject(unitError.code==="42501"?"report_forbidden":"report_query_failed",unitError.code==="42501"?403:500);
        const unit=Array.isArray(workspace?.units)?workspace.units.find((u:{id?:unknown;name?:unknown;can_read?:unknown})=>u.id===filters.org_unit_id&&u.can_read===true):null;
        if(!unit||typeof unit.name!=="string"||!unit.name.trim()) return reject("report_forbidden",403);
        documentScope.org_unit_name=unit.name;
      }
      if(format==="xlsx") {
        const bytes=await writeReportWorkbook(report,data.rows,language,documentScope);
        return new Response(new Uint8Array(bytes),{headers:{
          ...privateReportHeaders,"Content-Type":"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
          "Content-Disposition":`attachment; filename="su-ifms-report-${report.n}.xlsx"`,
        }});
      }
      if(format==="pdf") return new Response(printRegisterHtml(report,data.rows,documentScope,language),{headers:{
        ...privateReportHeaders,"Content-Type":"text/html; charset=utf-8",
        "Content-Security-Policy":"default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
      }});
      return new Response(encodeRegisterCsv(report,data.rows,language,documentScope),{headers:{
        ...privateReportHeaders,"Content-Type":"text/csv; charset=utf-8","Content-Disposition":`attachment; filename="su-ifms-report-${report.n}.csv"`,
      }});
    }
    // Do not return incidental IDs or other data the register does not display.
    const keys=new Set([...report.columns,...(report.columns.includes("account_name")?["account_name_ku","account_name_ar"]:[])]);
    const rows=data.rows.map((row:Record<string,unknown>)=>Object.fromEntries(Object.entries(row).filter(([k])=>keys.has(k))));
    return Response.json({rows,count:data.count,totals:data.totals??{},provisional:!!report.provisional,...(statement?{version:data.version}:{})},{headers:privateReportHeaders});
  } catch { return reject("report_query_failed",500); }
}
