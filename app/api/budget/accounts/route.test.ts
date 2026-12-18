import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Budget account options API", () => {
  it("requires budget.edit", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET();
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns eligible account options from the protected database function", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: [{ account_id: "11111111-1111-4111-8111-111111111111", account_code: "6100", account_name: "Supplies", account_type: "expense" }],
      error: null,
    });
    createClientMock.mockResolvedValue({ rpc });
    const response = await GET();
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("list_budget_account_options");
    await expect(response.json()).resolves.toMatchObject({ success: true, accounts: [{ account_code: "6100" }] });
  });

  it("sanitizes database errors", async () => {
    createClientMock.mockResolvedValue({ rpc: vi.fn().mockResolvedValue({ data: null, error: { message: "private SQL detail" } }) });
    const response = await GET();
    expect(response.status).toBe(500);
    expect(JSON.stringify(await response.json())).not.toContain("private SQL detail");
  });
});
