import {beforeEach,describe,expect,it,vi} from "vitest";
const {permission,client}=vi.hoisted(()=>({permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import {PATCH} from "./route";
const id="33333333-3333-4333-8333-333333333333";
const request=(evidence:unknown)=>new Request("http://localhost/api/student-grants/disbursements/"+id+"/evidence-review",{method:"PATCH",headers:{"content-type":"application/json"},body:JSON.stringify({evidence})});
const context={params:Promise.resolve({id})};
describe("historical grant payment evidence review route",()=>{
 beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);});
 it("requires the specific review capability as well as grant and student visibility",async()=>{
  permission.mockResolvedValueOnce(true).mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  expect((await PATCH(request("evidence"),context)).status).toBe(403);
  expect(permission).toHaveBeenLastCalledWith("student_grants","approve_payment_evidence");
  expect(client).not.toHaveBeenCalled();
 });
 it("validates evidence and UUID before calling the RPC",async()=>{
  expect((await PATCH(request(" "),context)).status).toBe(400);
  expect((await PATCH(request("evidence"),{params:Promise.resolve({id:"bad"})})).status).toBe(400);
  expect(client).not.toHaveBeenCalled();
 });
 it("passes only the selected payment and trimmed independent evidence",async()=>{
  const rpc=vi.fn().mockResolvedValue({data:id,error:null});client.mockResolvedValue({rpc});
  const result=await PATCH(request("  bank-confirmation  "),context);
  expect(result.status).toBe(200);
  expect(await result.json()).toEqual({success:true,id});
  expect(rpc).toHaveBeenCalledWith("approve_student_grant_payment_evidence",{p_payment_id:id,p_evidence:"bank-confirmation"});
 });
 it.each([
  [{code:"42501",message:"GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN"},403,"GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN"],
  [{code:"23514",message:"GRANT_PAYMENT_FUTURE_DATE"},409,"GRANT_PAYMENT_FUTURE_DATE"],
  [{code:"23514",message:"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"},409,"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"],
 ])("returns actionable review denial",async(error,status,code)=>{
  client.mockResolvedValue({rpc:vi.fn().mockResolvedValue({data:null,error})});
  const response=await PATCH(request("evidence"),context);
  expect(response.status).toBe(status);
  expect(await response.json()).toEqual({error:code});
 });
});
