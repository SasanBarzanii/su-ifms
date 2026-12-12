import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({ createClientMock: vi.fn(), requirePermissionMock: vi.fn(), rpcMock: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";

const id = "00000000-0000-4000-8000-000000000001";
const context = { params: Promise.resolve({ id }) };
function req(body: unknown) { return new Request(`http://localhost/api/accounting/periods/${id}/reopen`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) }); }
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); rpcMock.mockResolvedValue({ data: {}, error: null }); createClientMock.mockResolvedValue({ rpc: rpcMock }); });

describe("reopen accounting period API", () => {
  it("requires reopen permission and a reason before calling the atomic RPC", async () => {
    expect((await POST(req({ reason: "approved correction" }), context)).status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("accounting", "reopen_period");
    expect(rpcMock).toHaveBeenCalledWith("transition_accounting_period", { p_period_id: id, p_target_status: "open", p_reason: "approved correction" });
  });
  it("rejects missing reason", async () => { expect((await POST(req({}), context)).status).toBe(400); expect(createClientMock).not.toHaveBeenCalled(); });
  it("denies before database access", async () => { requirePermissionMock.mockResolvedValue(false); expect((await POST(req({ reason: "reason" }), context)).status).toBe(403); expect(createClientMock).not.toHaveBeenCalled(); });
  it("sanitizes invalid state database errors", async () => { rpcMock.mockResolvedValue({ data: null, error: { message: "permission denied internal" } }); expect((await POST(req({ reason: "reason" }), context)).status).toBe(403); });
});
