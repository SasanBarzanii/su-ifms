import {beforeEach,describe,expect,it,vi} from "vitest";
const {permission,client,from,insert}=vi.hoisted(()=>({permission:vi.fn(),client:vi.fn(),from:vi.fn(),insert:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import {POST as individual} from "./assignments/route";
import {POST as shared} from "./shared-assignments/route";
const employee="eeeeeeee-7500-4000-8000-000000000003",schedule="eeeeeeee-7500-4000-8000-000000000006",department="eeeeeeee-7500-4000-8000-000000000005";
const body={employee_id:employee,schedule_id:schedule,effective_from:"2027-02-01",effective_to:null};
const request=(payload:Record<string,unknown>)=>new Request("https://su-ifms.example.invalid",{method:"POST",body:JSON.stringify(payload)});
beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({from});from.mockReturnValue({insert});insert.mockReturnValue({select:()=>({single:async()=>({data:{id:"created"},error:null})})});});
describe("Explicit schedule changes",()=>{
 it("keeps legacy ordinary assignments compatible",async()=>{expect((await individual(request(body))).status).toBe(201);expect(insert).toHaveBeenCalledWith(expect.objectContaining({employee_id:employee,replacement_kind:null}));});
 it("requires an end date for a temporary change and rejects unknown changes",async()=>{
  expect((await individual(request({...body,replacement_kind:"temporary"}))).status).toBe(400);
  expect((await individual(request({...body,replacement_kind:"unknown"}))).status).toBe(400);
  expect(insert).not.toHaveBeenCalled();
 });
 it("preserves the explicit permanent choice",async()=>{expect((await individual(request({...body,replacement_kind:"permanent"}))).status).toBe(201);expect(insert).toHaveBeenCalledWith(expect.objectContaining({replacement_kind:"permanent"}));});
 it("applies the same explicit temporary contract to shared assignments",async()=>{
  const payload={assignment_scope:"department",organisational_unit_id:department,schedule_id:schedule,effective_from:"2027-02-01",replacement_kind:"temporary"};
  expect((await shared(request(payload))).status).toBe(400);
  expect((await shared(request({...payload,effective_to:"2027-02-02"}))).status).toBe(201);
  expect(insert).toHaveBeenCalledWith(expect.objectContaining({replacement_kind:"temporary",effective_to:"2027-02-02"}));
 });
});
