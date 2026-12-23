import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock }=vi.hoisted(()=>({createClientMock:vi.fn(),requirePermissionMock:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:createClientMock}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:requirePermissionMock}));
import { PATCH } from "./route";
const id="33333333-3333-4333-8333-333333333333";
const context={params:Promise.resolve({id})};
const send=(value:unknown)=>PATCH(new Request("http://localhost/api/student-grants/awards/"+id,{method:"PATCH",body:JSON.stringify(value)}),context);
beforeEach(()=>{vi.clearAllMocks();requirePermissionMock.mockResolvedValue(true);});
describe("Independent grant award decisions",()=>{
 it("requires a separate grant approval capability",async()=>{
  requirePermissionMock.mockImplementation(async (_module,action)=>action!=="approve_awards");
  expect((await send({decision:"approved",evidence:"Synthetic reference"})).status).toBe(403);
  expect(createClientMock).not.toHaveBeenCalled();
 });
 it("requires evidence and propagates database rejection of a maker's decision",async()=>{
  const rpc=vi.fn().mockResolvedValue({data:null,error:{code:"42501"}});
  createClientMock.mockResolvedValue({rpc});
  expect((await send({decision:"approved",evidence:" "})).status).toBe(400);
  expect(rpc).not.toHaveBeenCalled();
  expect((await send({decision:"approved",evidence:"  Synthetic decision  "})).status).toBe(403);
  expect(rpc).toHaveBeenCalledWith("decide_student_grant_award",{p_award_id:id,p_decision:"approved",p_evidence:"Synthetic decision"});
 });
});
