import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET } from "./route";

const id = "11111111-1111-4111-8111-111111111111";
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });

describe("Fixed asset audit history API", () => {
  it("requires both asset audit and general audit permissions", async () => {
    requirePermissionMock.mockResolvedValueOnce(false);
    const response = await GET(new Request("http://localhost"), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns only the selected fixed asset's audit history", async () => {
    const limit = vi.fn().mockResolvedValue({ data: [{ action: "CREATE", description: "Created", created_at: "2026-01-01" }], error: null });
    const order = vi.fn().mockReturnValue({ limit });
    const eqRecord = vi.fn().mockReturnValue({ order });
    const eqTable = vi.fn().mockReturnValue({ eq: eqRecord });
    const eqModule = vi.fn().mockReturnValue({ eq: eqTable });
    const select = vi.fn().mockReturnValue({ eq: eqModule });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({ select }) });
    const response = await GET(new Request("http://localhost"), { params: Promise.resolve({ id }) });
    expect(response.status).toBe(200);
    expect(select).toHaveBeenCalledWith("action,description,created_at,old_values,new_values");
  });
});
