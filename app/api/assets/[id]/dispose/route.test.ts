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

  it("calls the row-locked database disposal function", async () => {
    const rpc = vi.fn().mockResolvedValue({ error: null });
    createClientMock.mockResolvedValue({ rpc });
    const response = await POST(request({ disposal_date: "2026-12-01", proceeds: "10.00", reason: "Sold" }), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("dispose_fixed_asset", {
      p_asset_id: id, p_disposal_date: "2026-12-01", p_proceeds: "10.00", p_reason: "Sold",
    });
  });

  it("rejects malformed disposal data before database access", async () => {
    const response = await POST(request({ disposal_date: "bad", proceeds: "NaN", reason: "" }), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
