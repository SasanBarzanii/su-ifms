import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET } from "./route";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

vi.mock("@/src/lib/authorization", () => ({ requirePermission: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: vi.fn() }));

const rpc = vi.fn();
const request = (date: string) => new Request("http://localhost/api/hr/policy-options?date=" + date);
beforeEach(() => {
  vi.resetAllMocks();
  vi.mocked(createClient).mockResolvedValue({ rpc } as unknown as Awaited<ReturnType<typeof createClient>>);
});

describe("HR options effective-date access", () => {
  it.each(["manage_leave_balances", "manage_leave_accruals", "manage_leave_carry_forward", "manage_leave_expiry"])("returns options for the exact date for permitted %s callers", async action => {
    vi.mocked(requirePermission).mockImplementation(async (_module, permission) => permission === action);
    const options = { leave_types: [{ value: "synthetic_leave" }], leave_measurement_units: [{ value: "synthetic_unit" }] };
    rpc.mockResolvedValue({ data: options, error: null });
    const result = await GET(request("2026-01-02"));
    expect(result.status).toBe(200);
    expect(result.headers.get("Cache-Control")).toBe("no-store");
    expect(rpc).toHaveBeenCalledWith("hr_policy_options", { p_on_date: "2026-01-02" });
    expect(await result.json()).toEqual({ success: true, policyOptions: options });
  });

  it("rejects invalid calendar dates without policy lookup", async () => {
    vi.mocked(requirePermission).mockResolvedValue(true);
    expect((await GET(request("2026-02-30"))).status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });
  it("rejects unauthorized requests without policy lookup", async () => {
    vi.mocked(requirePermission).mockResolvedValue(false);
    expect((await GET(request("2026-02-02"))).status).toBe(403);
    expect(rpc).not.toHaveBeenCalled();
  });
});
