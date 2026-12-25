import { beforeEach, describe, expect, it, vi } from "vitest";
const { permission, rpc } = vi.hoisted(() => ({ permission: vi.fn(), rpc: vi.fn() }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: permission }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: async () => ({ rpc }) }));
import { GET } from "./route";
const request = (query: string) => new Request(`https://example.invalid/api/budget/workflow?${query}`);
beforeEach(() => { permission.mockReset(); rpc.mockReset(); permission.mockResolvedValue(true); });
describe("Budget workflow effective-date options", () => {
  it("queries the selected date rather than today's policy", async () => {
    const options = { effective_date: "2026-01-01", currency_options: ["IQD"], allocation_scope: "account", policy_version: 1 };
    rpc.mockResolvedValue({ data: options, error: null });
    const response = await GET(request("effective_date=2026-01-01"));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual(options);
    expect(rpc).toHaveBeenCalledWith("budget_transaction_policy_options", { p_date: "2026-01-01" });
    expect(response.headers.get("Cache-Control")).toContain("no-store");
  });
  it("requires both view and edit permissions", async () => {
    permission.mockImplementation(async (_module, action) => action === "view");
    expect((await GET(request("effective_date=2026-01-01"))).status).toBe(403);
    expect(rpc).not.toHaveBeenCalled();
  });
  it("rejects impossible dates before querying", async () => {
    expect((await GET(request("effective_date=2026-02-30"))).status).toBe(422);
    expect(rpc).not.toHaveBeenCalled();
  });
  it("propagates missing approved policy without substituting values", async () => {
    rpc.mockResolvedValue({ data: null, error: { code: "23514", message: "budget_policy_required" } });
    const response = await GET(request("effective_date=2026-01-01"));
    expect(response.status).toBe(422);
    expect(await response.json()).toEqual({ error: "budget_policy_required" });
  });
  it("preserves the original register route", async () => {
    rpc.mockResolvedValue({ data: { allocations: [] }, error: null });
    expect((await GET(request("year=2026&page=2"))).status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("read_budget_workflow", { p_year: 2026, p_offset: 50 });
  });
});
