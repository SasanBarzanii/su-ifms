import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(), rpcMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";

const id = "00000000-0000-4000-8000-000000000001";
const context = { params: Promise.resolve({ id }) };
const request = () => new Request(`http://localhost/api/accounting/periods/${id}/lock`, { method: "POST" });

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
  rpcMock.mockResolvedValue({ data: { status: "locked" }, error: null });
  createClientMock.mockResolvedValue({ rpc: rpcMock });
});

describe("lock accounting period API", () => {
  it("delegates the atomic transition to the database RPC", async () => {
    const response = await POST(request(), context);
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("accounting", "close_period");
    expect(rpcMock).toHaveBeenCalledWith("transition_accounting_period", {
      p_period_id: id, p_target_status: "locked", p_reason: null,
    });
  });
  it("denies before database access without permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request(), context);
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });
  it("rejects malformed IDs", async () => {
    const response = await POST(request(), { params: Promise.resolve({ id: "bad" }) });
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });
  it("maps invalid state to conflict", async () => {
    rpcMock.mockResolvedValue({ data: null, error: { message: "The requested accounting period transition is not allowed." } });
    const response = await POST(request(), context);
    expect(response.status).toBe(409);
  });
  it("sanitizes unexpected database errors", async () => {
    rpcMock.mockResolvedValue({ data: null, error: { message: "private database details" } });
    const response = await POST(request(), context);
    expect(response.status).toBe(500);
    expect(await response.json()).toEqual({ error: "Unable to lock accounting period." });
  });
});
