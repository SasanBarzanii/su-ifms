import {beforeEach,expect,it,vi} from "vitest";
const {from,rpc,permission,client}=vi.hoisted(()=>({from:vi.fn(),rpc:vi.fn(),permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
import {GET} from "./route";
const employee="22222222-2222-4222-8222-222222222222";
const request=(query:string)=>new Request("https://su-ifms.example.invalid/api/hr/contracts?"+query);
beforeEach(()=>{vi.resetAllMocks();permission.mockImplementation(async(_:string,action:string)=>action==="view");client.mockResolvedValue({from,rpc});});
it("pages the employee's historical contracts and never fetches sensitive metadata without permission",async()=>{
 const records=Array.from({length:51},(_,i)=>({id:"record-"+i,employee_id:employee,contract_reference:"Synthetic "+i}));
 const eq=vi.fn().mockResolvedValue({data:records,error:null});
 const range=vi.fn().mockReturnValue({eq});
 const order2=vi.fn().mockReturnValue({range});
 const order1=vi.fn().mockReturnValue({order:order2});
 from.mockReturnValue({select:()=>({order:order1})});
 const result=await GET(request("page=25&employee="+employee));
 expect(result.status).toBe(200);
 expect(range).toHaveBeenCalledWith(1200,1250);
 expect(eq).toHaveBeenCalledWith("employee_id",employee);
 const body=await result.json();
 expect(body.contracts).toHaveLength(50);
 expect(body.has_more).toBe(true);
 expect(rpc).not.toHaveBeenCalled();
});
it("validates bounds and employee identifiers",async()=>{
 expect((await GET(request("page=0"))).status).toBe(400);
 expect((await GET(request("employee=invalid"))).status).toBe(400);
 expect(from).not.toHaveBeenCalled();
});
