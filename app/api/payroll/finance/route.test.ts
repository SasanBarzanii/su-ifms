import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET, POST } from "./route";

const { getUserAuthorization, rpc } = vi.hoisted(() => ({
  getUserAuthorization: vi.fn(),
  rpc: vi.fn(),
}));
vi.mock("@/src/lib/authorization", () => ({ getUserAuthorization }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: async () => ({ rpc }) }));

const id = "ffffa000-0000-4000-8000-000000000001";
const journalId = "ffffa000-0000-4000-8000-000000000002";
const url = "http://localhost/api/payroll/finance";
const post = (body: unknown) => new Request(url, { method: "POST", body: JSON.stringify(body) });

beforeEach(() => {
  vi.resetAllMocks();
  getUserAuthorization.mockResolvedValue({ permissions: ["payroll.view", "accounting.view", "accounting.create"] });
});

describe("Payroll finance API", () => {
  it("returns scoped finance results without caching and keeps amounts as strings", async () => {
    const snapshot = { events: [{ amount: "1234567890123.45" }], budget: [], can_generate: true };
    rpc.mockResolvedValue({ data: snapshot, error: null });
    const res = await GET(new Request(url + "?runId=" + id));
    expect(res.status).toBe(200);
    expect(res.headers.get("cache-control")).toBe("no-store");
    expect(await res.json()).toEqual({ finance: snapshot });
    expect(rpc).toHaveBeenCalledWith("payroll_finance_workspace", { p_run_id: id });
  });

  it("does not call the database without finance permissions or valid input", async () => {
    getUserAuthorization.mockResolvedValueOnce({ permissions: ["payroll.view"] });
    expect((await GET(new Request(url + "?runId=" + id))).status).toBe(403);
    expect((await GET(new Request(url + "?runId=wrong"))).status).toBe(400);
    expect((await POST(post({ eventId: id, journalDate: "2026-04-31" }))).status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("passes approved journal date to the secured source RPC", async () => {
    rpc.mockResolvedValue({ data: journalId, error: null });
    const res = await POST(post({ eventId: id, journalDate: "2026-04-30" }));
    expect(await res.json()).toEqual({ journalId });
    expect(rpc).toHaveBeenCalledWith("generate_payroll_source_journal", { p_event_id: id, p_journal_date: "2026-04-30" });
  });

  it("surfaces stable business errors without returning database details", async () => {
    rpc.mockResolvedValueOnce({ error: { code: "23514", message: "payroll_finance_posted_required" } })
      .mockResolvedValueOnce({ error: { code: "XX000", message: "internal diagnostic" } });
    const missing = await POST(post({ eventId: id }));
    expect(missing.status).toBe(422);
    expect(await missing.json()).toEqual({ error: "payroll_finance_posted_required" });
    expect(await (await POST(post({ eventId: id }))).json()).toEqual({ error: "payroll_finance_failure" });
  });
});
