import { beforeEach,describe,expect,it,vi } from "vitest";

const { auth,rpc }=vi.hoisted(()=>({auth:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({getUserAuthorization:auth}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:async()=>({rpc})}));
import { GET as registers } from "./financial-reports/register/route";
import { GET as dashboard } from "./dashboard/summary/route";

const report=(suffix="")=>new Request("http://test.invalid/api/financial-reports/register?report=4&start_date=2025-02-01&end_date=2025-02-28"+suffix);
const dashboardRequest=new Request("http://test.invalid/api/dashboard/summary?start_date=2025-02-01&end_date=2025-02-28");
const reader=["reports.view","reports.view_accounting","accounting.view"];
describe("release reporting API boundaries",()=>{
 beforeEach(()=>{auth.mockReset();rpc.mockReset();});
 it("fails closed for catalogue-only users and viewer-only exports",async()=>{
   auth.mockResolvedValue({permissions:["reports.view"]});
   expect((await registers(report())).status).toBe(403);
   auth.mockResolvedValue({permissions:reader});
   expect((await registers(report("&format=csv"))).status).toBe(403);
   expect((await registers(report("&format=pdf"))).status).toBe(403);
   expect(rpc).not.toHaveBeenCalled();
 });
 it("records each request before running a scoped query and strips incidental fields",async()=>{
   auth.mockResolvedValue({permissions:reader});
   rpc.mockResolvedValueOnce({data:"synthetic-run"}).mockResolvedValueOnce({data:{rows:[{account_code:"SYN", account_name:"Synthetic",debit:"0.01",internal_id:"not-a-display-field"}],count:1}});
   const response=await registers(report());
   expect(response.status).toBe(200);
   expect(response.headers.get("cache-control")).toContain("no-store");
   expect(rpc.mock.calls.map(c=>c[0])).toEqual(["record_financial_report_request","get_financial_report_page"]);
   expect((await response.json()).rows[0]).toEqual({account_code:"SYN",account_name:"Synthetic",debit:"0.01"});
 });
 it("does not run a report if its request history cannot be recorded",async()=>{
   auth.mockResolvedValue({permissions:reader});
   rpc.mockResolvedValue({error:{code:"synthetic"}});
   expect((await registers(report())).status).toBe(503);
   expect(rpc).toHaveBeenCalledTimes(1);
 });
 it("refuses to download a misleading partial export and records its format",async()=>{
   auth.mockResolvedValue({permissions:[...reader,"reports.export_accounting"]});
   rpc.mockResolvedValueOnce({data:"synthetic-run"}).mockResolvedValueOnce({data:{rows:[],count:101}});
   expect((await registers(report("&format=csv"))).status).toBe(422);
   expect(rpc.mock.calls[0][1].p_output_format).toBe("csv");
 });
 it("maps an audit RPC scope denial to forbidden without exposing a protected report",async()=>{
   auth.mockResolvedValue({permissions:["reports.view","reports.view_payroll","payroll.view"]});
   rpc.mockResolvedValueOnce({error:{code:"42501",message:"Operational report audit permission denied."}});
   const response=await registers(new Request("http://test.invalid/api/financial-reports/register?report=38&start_date=2025-02-01&end_date=2025-02-28&unit=10000000-0000-4000-8000-000000000001"));
   expect(response.status).toBe(403);
   expect(await response.json()).toEqual({error:"report_forbidden"});
   expect(rpc).toHaveBeenCalledTimes(1);
 });
 it("applies separate recording and source-query controls to configured Other Income",async()=>{
   auth.mockResolvedValue({permissions:reader});
   rpc.mockResolvedValueOnce({data:"synthetic-run"}).mockResolvedValueOnce({error:{code:"23514",message:"report_other_income_policy_required"}});
   const response=await registers(new Request("http://test.invalid/api/financial-reports/register?report=23&start_date=2025-02-01&end_date=2025-02-28"));
   expect(response.status).toBe(422);
   expect(await response.json()).toEqual({error:"report_policy_required"});
   expect(rpc.mock.calls[1][0]).toBe("get_operational_report_page");
 });
 it("fails closed for missing approved snapshots and exports the pinned revision",async()=>{
   auth.mockResolvedValue({permissions:[...reader,"reports.export_accounting"]});
   const url="http://test.invalid/api/financial-reports/register?report=2&end_date=2025-02-28";
   rpc.mockResolvedValueOnce({error:{code:"23514",message:"statement_approved_package_required"}});
   const missing=await registers(new Request(url));
   expect(missing.status).toBe(422);
   expect(await missing.json()).toEqual({error:"report_statement_setup_required"});
   const rows=[{section:"assets",statement_line:"Synthetic",currency:"XYZ",amount:"40.01",statement_version:2}];
   rpc.mockResolvedValueOnce({data:{rows,count:1,version:2}});
   const actual=await registers(new Request(url+"&format=csv&statement_version=2"));
   expect(actual.status).toBe(200);
   expect(await actual.text()).toContain("40.01");
   expect(rpc.mock.calls[1]).toEqual(["get_approved_statement_page",{
    n:2,p_filters:{start_date:"2025-02-28",end_date:"2025-02-28",statement_version:"2"},p_limit:2000,p_offset:0,p_format:"csv",
   }]);
 });
 it("returns an actionable denial for a historical statement with a conflicting ledger currency",async()=>{
   auth.mockResolvedValue({permissions:[...reader,"reports.export_accounting"]});
   rpc.mockResolvedValueOnce({error:{code:"23514",message:"statement_ledger_currency_mismatch"}});
   const response=await registers(new Request("http://test.invalid/api/financial-reports/register?report=2&end_date=2025-02-28&format=csv"));
   expect(response.status).toBe(422);
   expect(await response.json()).toEqual({error:"statement_ledger_currency_mismatch"});
 });
 it("blocks dashboard-only users from accounting totals and returns exact strings to authorized roles",async()=>{
   auth.mockResolvedValue({permissions:["dashboard.view"]});
   expect((await dashboard(dashboardRequest)).status).toBe(403);
   expect(rpc).not.toHaveBeenCalled();
   auth.mockResolvedValue({permissions:["dashboard.view","accounting.view"]});
   rpc.mockResolvedValue({data:{revenue:"900719925474099.01",months:[]}});
   const result=await dashboard(dashboardRequest);
   expect(result.status).toBe(200);
   expect((await result.json()).summary.revenue).toBe("900719925474099.01");
 });
});


describe("Payroll report scope in downloadable documents",()=>{
 const unit="10000000-0000-4000-8000-000000000001";
 const get=(report:number,format:string)=>registers(new Request("http://test.invalid/api/financial-reports/register?report="+report+"&start_date=2026-12-01&end_date=2026-12-23&unit="+unit+"&format="+format));
 const permissions=["reports.view","reports.view_payroll","reports.export_payroll","payroll.view","payroll.export"];
 beforeEach(()=>{auth.mockReset();rpc.mockReset();auth.mockResolvedValue({permissions});});
 it.each([40,41,42])("identifies the authorized unit in all document formats for report %s",async report=>{
  for(const format of ["pdf","csv","xlsx"]){
   rpc.mockResolvedValueOnce({data:"audit"}).mockResolvedValueOnce({data:{rows:[{period_name:"Synthetic",date:"2026-12-23",event:"settlement",currency:"IQD",component:"Synthetic",amount:"16.25"}],count:1}}).mockResolvedValueOnce({data:{units:[{id:unit,name:"Synthetic authorized faculty",can_read:true}]}});
   const response=await get(report,format);
   expect(response.status).toBe(200);
   if(format==="xlsx"){
    const {default:JSZip}=await import("jszip");
    const zip=await JSZip.loadAsync(await response.arrayBuffer());
    expect(await zip.file("xl/worksheets/sheet1.xml")!.async("string")).toContain("Synthetic authorized faculty");
   }else expect(await response.text()).toContain("Synthetic authorized faculty");
  }
 });
 it("does not expose a document when the unit is not permitted",async()=>{
  rpc.mockResolvedValueOnce({data:"audit"}).mockResolvedValueOnce({data:{rows:[],count:0}}).mockResolvedValueOnce({data:{units:[{id:unit,name:"Synthetic forbidden unit",can_read:false}]}});
  const response=await get(40,"pdf");
  expect(response.status).toBe(403);
  expect(await response.text()).not.toContain("Synthetic forbidden unit");
 });
});
