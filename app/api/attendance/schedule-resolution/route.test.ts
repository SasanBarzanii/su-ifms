import {beforeEach,expect,it,vi} from "vitest";
const {rpc,from,permission,client}=vi.hoisted(()=>({rpc:vi.fn(),from:vi.fn(),permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
import {GET} from "./route";
const employee="22222222-2222-4222-8222-222222222222",schedule="33333333-3333-4333-8333-333333333333",assignment="44444444-4444-4444-8444-444444444444";
const request=new Request("https://su-ifms.example.invalid/api/attendance/schedule-resolution?employee_id="+employee+"&date=2026-09-02");
beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({rpc,from});});
it("resolves a shared schedule and loads the exact older schedule label directly",async()=>{
 rpc.mockResolvedValue({data:{status:"assigned",scope:"group",assignment_id:assignment,schedule_id:schedule},error:null});
 const eq=vi.fn().mockReturnValue({maybeSingle:async()=>({data:{id:schedule,schedule_code:"OLD",version:1,name:"Approved old schedule"},error:null})});
 from.mockReturnValue({select:()=>({eq})});
 const result=await GET(request);
 expect(result.status).toBe(200);
 expect(eq).toHaveBeenCalledWith("id",schedule);
 expect(await result.json()).toMatchObject({resolution:{scope:"group",assignment_id:assignment},schedule:{schedule_code:"OLD"}});
});
it("does not fabricate options for an ambiguous schedule",async()=>{
 rpc.mockResolvedValue({data:{status:"ambiguous"},error:null});
 const result=await GET(request);
 expect(result.status).toBe(200);
 expect(await result.json()).toMatchObject({resolution:{status:"ambiguous"},schedule:null});
 expect(from).not.toHaveBeenCalled();
});
