import { beforeEach,describe,expect,it,vi } from "vitest";

const { permission,rpc }=vi.hoisted(()=>({permission:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:async()=>({rpc})}));
import { GET } from "./route";
import { displayJournalRegisterTotal,readJournalRegisterQuery } from "@/src/lib/journal-register";

const request=(query="")=>new Request("http://test.invalid/api/accounting/journal-entries"+query);
describe("journal register server paging and matching totals",()=>{
 beforeEach(()=>{permission.mockReset().mockResolvedValue(true);rpc.mockReset();});
 it("returns exact whole-filter count and totals while requesting only the selected page",async()=>{
  rpc.mockResolvedValue({data:{entries:Array.from({length:7},(_,i)=>({id:String(i)})),total:107,debit_total:"900719925474099.01",credit_total:"900719925474099.01"}});
  const response=await GET(request("?page=5&q=old%20receipt&status=submitted"));
  expect(response.status).toBe(200);
  expect(response.headers.get("cache-control")).toContain("no-store");
  expect(rpc).toHaveBeenCalledWith("get_journal_register_page",{p_search:"old receipt",p_status:"submitted",p_limit:25,p_offset:100});
  const body=await response.json();
  expect(body).toMatchObject({total:107,count:107,page:5,page_size:25,has_more:false,debit_total:"900719925474099.01"});
  expect(body.entries).toHaveLength(7);
  expect(displayJournalRegisterTotal("900719925474099999999999999.01")).toBe("900,719,925,474,099,999,999,999,999.01");
 });
 it("accepts an empty page only with matching count and exact zero aggregation",async()=>{
  rpc.mockResolvedValue({data:{entries:[],total:0,debit_total:"0.00",credit_total:"0.00"}});
  const response=await GET(request("?q=unmatched&page=9"));
  expect(response.status).toBe(200);
  expect(await response.json()).toMatchObject({total:0,entries:[],has_more:false,debit_total:"0.00"});
 });
 it("rejects invalid filters and unsafe offsets before invoking the database",async()=>{
  for(const query of ["?page=0","?page=2147483648&page_size=100","?status=pending","?page_size=101","?q="+encodeURIComponent("a".repeat(201))]){
   expect((await GET(request(query))).status).toBe(400);
  }
  expect(rpc).not.toHaveBeenCalled();
  expect(readJournalRegisterQuery(request("?page=2&page_size=100&q=%25_").url)).toEqual({page:2,pageSize:100,search:"%_",status:""});
 });
 it("enforces route and database permissions separately and fails closed on mismatched data",async()=>{
  permission.mockResolvedValueOnce(false);
  expect((await GET(request())).status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();
  rpc.mockResolvedValueOnce({error:{code:"42501"}});
  expect((await GET(request())).status).toBe(403);
  rpc.mockResolvedValueOnce({data:{entries:[],total:2,debit_total:"1.00",credit_total:"1.00"}});
  expect((await GET(request())).status).toBe(500);
 });
});
