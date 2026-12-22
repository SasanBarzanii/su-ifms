import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
  rpcMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { POST } from "./route";

const planId = "11111111-1111-4111-8111-111111111111";
const request = (body: unknown) =>
  new Request("http://localhost/api/tuition", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
  rpcMock.mockResolvedValue({ data: null, error: null });
  createClientMock.mockResolvedValue({ rpc: rpcMock });
});

describe("Tuition adjustment approval API", () => {
  it("submits an adjustment without accepting a self-approval reference", async () => {
    const response = await POST(request({action:"adjust",account_id:planId,installment_id:planId,type:"discount",calculation:"percentage",rate:"10",effective_from:"2026-09-01",reason:"Approved policy discount",policy_reference:"POLICY-001"}));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("add_tuition_adjustment", {p_account:planId,p_installment:planId,p_type:"discount",p_calc:"percentage",p_rate:"10",p_from:"2026-09-01",p_to:null,p_reason:"Approved policy discount",p_policy:"POLICY-001"});
  });
  it("requires independent adjustment approval permission", async () => {
    requirePermissionMock.mockImplementation(async (_module:string, action:string) => action !== "approve_adjustments");
    const response = await POST(request({action:"approve_adjustment",id:planId,decision_reference:"DECISION-001"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("approves through the independent database decision RPC", async () => {
    const response = await POST(request({action:"approve_adjustment",id:planId,decision_reference:" DECISION-001 "}));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("approve_tuition_adjustment",{p_adjustment:planId,p_decision_reference:"DECISION-001"});
  });
  it("requires a rejection reason and decision reference", async () => {
    const response = await POST(request({action:"reject_adjustment",id:planId,decision_reference:"DECISION-002",reason:"no"}));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("records rejection through the independent decision RPC", async () => {
    const response = await POST(request({action:"reject_adjustment",id:planId,decision_reference:" DECISION-002 ",reason:" Does not meet approved criteria "}));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("reject_tuition_adjustment",{p_adjustment:planId,p_decision_reference:"DECISION-002",p_reason:"Does not meet approved criteria"});
  });
});

describe("Tuition installment plan approval API", () => {
  it("requires the independent approve_plans permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "activate_plan",
      id: planId,
      approval_reference: "PLAN-APPROVAL-001",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "approve_plans");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("requires an approval reference before calling the database", async () => {
    const response = await POST(request({ action: "activate_plan", id: planId }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("activates a plan through the independent approval RPC", async () => {
    const response = await POST(request({
      action: "activate_plan",
      id: planId,
      approval_reference: " PLAN-APPROVAL-001 ",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("activate_tuition_installment_plan", {
      p_id: planId,
      p_approval_reference: "PLAN-APPROVAL-001",
    });
  });
});
