import {beforeEach,describe,expect,it,vi} from "vitest";
const {permission,client,from,rpc}=vi.hoisted(()=>({permission:vi.fn(),client:vi.fn(),from:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import {GET} from "./schedule-groups/route";
const original={id:"original",group_id:"group",employee_id:"employee",effective_from:"2027-01-01",effective_to:null,ends_membership_id:null};
const other={...original,id:"other",effective_to:"2027-01-02"};
beforeEach(()=>{
 vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({from,rpc});
 from.mockImplementation((table:string)=>{
  if(table==="attendance_schedule_group_members")return {select:()=>({order:()=>({order:()=>({range:async()=>({data:[original,other],error:null})})})})};
  if(table==="attendance_schedule_group_member_decisions")return {select:()=>({in:async()=>({data:[{membership_id:"original",decision:"approved"},{membership_id:"other",decision:"approved"}],error:null})})};
  return {select:()=>({in:async()=>({data:[{id:"group"}],error:null})})};
 });
});
describe("Membership end history",()=>{
 it("reports a current end from outside the page and queries only listed open-ended approved originals",async()=>{
  rpc.mockResolvedValue({data:[{membership_id:"original",end_request_id:"another-page",end_date:"2027-02-01",end_status:"pending"}],error:null});
  const result=await GET();expect(result.status).toBe(200);
  expect(rpc).toHaveBeenCalledWith("attendance_group_membership_end_states",{p_membership_ids:["original"]});
  expect((await result.json()).memberships).toEqual([
   expect.objectContaining({id:"original",end_state:expect.objectContaining({end_request_id:"another-page",end_status:"pending"})}),
   expect.objectContaining({id:"other",end_state:null})
  ]);
 });
 it("fails closed if the end state lookup fails",async()=>{
  rpc.mockResolvedValue({error:{message:"lookup failed"},data:null});
  expect((await GET()).status).toBe(500);
 });
});
