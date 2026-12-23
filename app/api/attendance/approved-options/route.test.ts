import {beforeEach,describe,expect,it,vi} from "vitest";
const {rpc,permission,client}=vi.hoisted(()=>({rpc:vi.fn(),permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
import {GET} from "./route";
const id="22222222-2222-4222-8222-222222222222";
const request=(query:string)=>new Request("https://su-ifms.example.invalid/api/attendance/approved-options?"+query);
beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);rpc.mockResolvedValue({data:{rows:[],selected:null,has_more:false},error:null});client.mockResolvedValue({rpc});});
describe("Approved Attendance workflow selectors",()=>{
 it("searches dates and later pages without capping unrelated decisions",async()=>{
  const result=await GET(request("kind=schedule&q=Older&page=13&date=2026-09-01&end=2026-09-30&selected="+id));
  expect(result.status).toBe(200);
  expect(result.headers.get("Cache-Control")).toBe("no-store");
  expect(rpc).toHaveBeenCalledWith("attendance_approved_schedule_picker",{p_search:"Older",p_offset:480,p_limit:40,p_on:"2026-09-01",p_end:"2026-09-30",p_selected:id});
 });
 it("requests only approved calculation selections with direct selection of an old row",async()=>{
  const result=await GET(request("kind=calculation&q=SYN&page=20&date=2026-09-09&selected="+id));
  expect(result.status).toBe(200);
  expect(rpc).toHaveBeenCalledWith("attendance_approved_calculation_picker",{p_search:"SYN",p_offset:760,p_limit:40,p_on:"2026-09-09",p_selected:id});
 });
 it("rejects invalid bounds and insufficient financial permission",async()=>{
  expect((await GET(request("kind=schedule&date=2026-02-29"))).status).toBe(400);
  expect((await GET(request("kind=calculation&page=0"))).status).toBe(400);
  permission.mockImplementation(async(module:string,action:string)=>module==="hr"||action==="view");
  expect((await GET(request("kind=calculation"))).status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();
 });
});
