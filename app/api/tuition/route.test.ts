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
