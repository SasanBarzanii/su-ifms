import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

const request = (date: string) =>
  new Request("http://localhost/api/procurement/policy-options?date=" + encodeURIComponent(date));

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Procurement policy options API", () => {
  it("accepts a valid ISO date and resolves policy options for that date", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: { procurement_methods: [{ value: "open_tender" }] },
      error: null,
    });
    createClientMock.mockResolvedValue({ rpc });

    const response = await GET(request("2026-12-22"));

    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("procurement_policy_options", { p_on_date: "2026-12-22" });
    expect(response.headers.get("cache-control")).toBe("no-store");
    await expect(response.json()).resolves.toEqual({
      success: true,
      policyOptions: { procurement_methods: [{ value: "open_tender" }] },
    });
  });

  it.each(["", "2026-2-02", "2026-02-30", "not-a-date"])(
    "rejects invalid date %s before database access",
    async (date) => {
      const response = await GET(request(date));
      expect(response.status).toBe(400);
      expect(createClientMock).not.toHaveBeenCalled();
    },
  );

  it("requires procurement.view", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET(request("2026-12-22"));
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
