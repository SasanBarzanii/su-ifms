import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";

const id = "11111111-1111-4111-8111-111111111111";
const request = (body: unknown) => new Request("http://localhost/api/assets/" + id + "/dispose", {
  method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body),
});

beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });

describe("Fixed asset disposal API", () => {
  it("requires assets.dispose", async () => {
    requirePermissionMock.mockResolvedValue(false);
    expect((await POST(request({ disposal_date: "2026-12-01", proceeds: "10.00", reason: "Sold" }), { params: Promise.resolve({ id }) })).status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("submits a disposal request for independent approval", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: id, error: null });
    createClientMock.mockResolvedValue({ rpc });
    const response = await POST(request({ disposal_date: "2026-12-01", proceeds: "10.00", reason: "Sold" }), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(202);
    expect(await response.json()).toEqual({ success: true, request_id: id });
    expect(rpc).toHaveBeenCalledWith("request_asset_lifecycle", {
      p_asset: id, p_action: "dispose",
      p_payload: { event_date: "2026-12-01", proceeds: "10.00", reason: "Sold", evidence: null, request_id: expect.any(String) },
    });
  });

  it("rejects malformed disposal data before database access", async () => {
    const response = await POST(request({ disposal_date: "bad", proceeds: "NaN", reason: "" }), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
