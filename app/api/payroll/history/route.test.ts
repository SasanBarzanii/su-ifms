import { beforeEach,describe,it,expect,vi } from "vitest";
const { permission,rpc,createClient }=vi.hoisted(()=>({permission:vi.fn(),rpc:vi.fn(),createClient:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient}));
import {GET} from "./route";
const unit="10000000-0000-4000-8000-000000000001",period="10000000-0000-4000-8000-000000000002";
const request=(page:string)=>new Request("https://example.invalid/api/payroll/history?unit="+unit+"&period="+period+"&page="+page);
describe("bounded Payroll history",()=>{
 beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);createClient.mockResolvedValue({rpc});rpc.mockResolvedValue({data:{rows:[],has_more:true},error:null});});
 it("requests the selected scoped page", async()=>{
  const response=await GET(request("3"));
  expect(response.status).toBe(200);
  expect(response.headers.get("Cache-Control")).toContain("no-store");
  expect(rpc).toHaveBeenCalledExactlyOnceWith("payroll_history_page",{p_org_unit_id:unit,p_period_id:period,p_offset:100,p_limit:50});
  expect(await response.json()).toEqual({rows:[],has_more:true});
 });
 it("rejects an invalid page and unauthorized access before reading", async()=>{
  expect((await GET(request("-1"))).status).toBe(422);
  permission.mockResolvedValue(false);
  expect((await GET(request("1"))).status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();
 });
 it("honors the database's organization-scope denial",async()=>{
  rpc.mockResolvedValue({data:null,error:{code:"42501",message:"payroll_forbidden"}});
  expect((await GET(request("1"))).status).toBe(403);
 });
});
