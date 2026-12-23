import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, POST } from "./route";

const url = "http://localhost/api/student-grants/recoveries";
const id = "33333333-3333-4333-8333-333333333333";
const request = (body: unknown) => POST(new Request(url,{method:"POST",body:JSON.stringify(body)}));
beforeEach(() => {vi.clearAllMocks();requirePermissionMock.mockResolvedValue(true);});
describe("Student grant recovery API", () => {
  it("protects the register with both student grants and student finance visibility", async () => {
    requirePermissionMock.mockImplementation(async module => module==="student_grants");
    expect((await GET(new Request(url))).status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("sends money as an exact decimal string and rejects excess precision locally", async () => {
    const rpc=vi.fn().mockResolvedValue({data:id,error:null});
    createClientMock.mockResolvedValue({rpc});
    const body={action:"request",id,amount:"12.34",reason:"Synthetic recovery",reference:"Request evidence"};
    expect((await request({...body,amount:"12.345"})).status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
    expect((await request(body)).status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("transition_student_grant_correction",{
      p_action:"request",p_id:id,p_amount:"12.34",p_reason:"Synthetic recovery",p_reference:"Request evidence",p_recovered_on:null,p_mode:"cash_recovery",
    });
  });

  it("does not expose database rejection details to clients", async () => {
    createClientMock.mockResolvedValue({rpc:vi.fn().mockResolvedValue({error:{code:"42501",message:"private details"}})});
    const response=await request({action:"approve",id,reference:"Decision supporting evidence"});
    expect(response.status).toBe(403);
    expect(await response.json()).toEqual({error:"forbidden"});
  });

  it("requires accounting creation permission before journal generation", async () => {
    requirePermissionMock.mockImplementation(async (module,action) => !(module==="accounting"&&action==="create"));
    expect((await request({action:"journal",id,date:"2026-10-31"})).status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
