import {beforeEach,describe,expect,it,vi} from "vitest";
const {from,rpc,permission,client}=vi.hoisted(()=>({from:vi.fn(),rpc:vi.fn(),permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
import {GET as mappings} from "./biometric-mappings/route";
import {GET as modes} from "./operating-modes/route";
import {GET as finance} from "./financial-policies/route";
const request=(q:string)=>new Request("https://su-ifms.example.invalid/?"+q);
const calls:Record<string,ReturnType<typeof vi.fn>>={};
const ids=Array.from({length:51},(_,i)=>"row"+i);
beforeEach(()=>{
 vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({from,rpc});
 from.mockImplementation((table:string)=>{
  const records=table==="attendance_biometric_employee_mappings"||table==="attendance_financial_impacts"||table==="attendance_operating_mode_assignments"?ids.map(id=>({id,employee_id:"employee"})):[];
  const range=vi.fn().mockResolvedValue({data:records,error:null});
  const lookup=vi.fn().mockResolvedValue({data:table==="attendance_biometric_mapping_decisions"?[{mapping_id:"row0",decision:"approved"}]:table==="attendance_financial_impact_decisions"?[{impact_id:"row0",decision:"approved"}]:table==="attendance_operating_mode_decisions"?[{assignment_id:"row0",decision:"approved"}]:[],error:null});
  calls[table]=table.endsWith("decisions")?lookup:range;
  const chain={range,in:lookup,order:vi.fn().mockReturnThis(),then:(resolve:(v:{data:unknown[];error:null})=>unknown)=>resolve({data:records,error:null})};
  return {select:vi.fn().mockReturnValue(chain)};
 });
});
describe("Attendance bounded decision histories",()=>{
 it("pages mode decisions and joins labels on the actual target IDs",async()=>{
  const result=await modes(request("page=24"));expect(result.status).toBe(200);
  const body=await result.json();expect(body.has_more).toBe(true);expect(body.assignments).toHaveLength(50);expect(body.assignments[0].status).toBe("approved");
  expect(calls.attendance_operating_mode_assignments).toHaveBeenCalledWith(1150,1200);
  expect(calls.attendance_operating_mode_decisions).toHaveBeenCalledWith("assignment_id",ids.slice(0,50));
 });
 it("pages biometric mappings and matches exact decision IDs, not the sentinel",async()=>{
  const result=await mappings(request("page=23"));expect(result.status).toBe(200);
  const body=await result.json();expect(body.has_more).toBe(true);expect(body.mappings).toHaveLength(50);expect(body.mappings[0].status).toBe("approved");
  expect(calls.attendance_biometric_employee_mappings).toHaveBeenCalledWith(1100,1150);
  expect(calls.attendance_biometric_mapping_decisions).toHaveBeenCalledWith("mapping_id",ids.slice(0,50));
 });
 it("pages financial impact history independently from its policies",async()=>{
  const result=await finance(request("impacts_page=22&policies_page=3"));expect(result.status).toBe(200);
  const body=await result.json();expect(body.impacts_more).toBe(true);expect(body.impacts).toHaveLength(50);expect(body.impacts[0].decision.decision).toBe("approved");
  expect(calls.attendance_financial_impacts).toHaveBeenCalledWith(1050,1100);
  expect(calls.attendance_financial_policy_versions).toHaveBeenCalledWith(100,150);
  expect(calls.attendance_financial_impact_decisions).toHaveBeenCalledWith("impact_id",ids.slice(0,50));
 });
});
