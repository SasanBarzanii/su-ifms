import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClient, requirePermission } = vi.hoisted(() => ({ createClient: vi.fn(), requirePermission: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission }));
import { GET, POST } from "./route";

const id = "12345678-1234-4123-8123-123456789abc";
const context = { params: Promise.resolve({ id }) };
const url = `http://localhost/api/procurement/purchase-orders/${id}/workflow`;
const request = (action: string, data: object) => new Request(url, { method: "POST", body: JSON.stringify({ action, data }) });

describe("purchase order financial closure API", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    requirePermission.mockResolvedValue(true);
  });

  it("requires a separate authority to decide a close", async () => {
    requirePermission.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
    expect((await POST(request("approve_close", { close_id: id, reference: "REVIEW" }), context)).status).toBe(403);
    expect(requirePermission).toHaveBeenCalledWith("procurement", "approve_financial_close");
    expect(createClient).not.toHaveBeenCalled();
  });

  it("requires reconciliation evidence and dispatches closure to its dedicated RPC", async () => {
    expect((await POST(request("request_close", { reference: "REQ" }), context)).status).toBe(422);
    expect(createClient).not.toHaveBeenCalled();
    const rpc = vi.fn().mockResolvedValue({ data: id, error: null });
    createClient.mockResolvedValue({ rpc });
    const data = { reference: "REQ", evidence: "RECONCILIATION" };
    expect((await POST(request("request_close", data), context)).status).toBe(200);
    expect(requirePermission).toHaveBeenCalledWith("procurement", "request_financial_close");
    expect(rpc).toHaveBeenCalledWith("purchase_order_close_operation", { p_order: id, p_action: "request_close", p_data: data });
  });

  it("returns a retryable conflict after a concurrent order update", async () => {
    createClient.mockResolvedValue({ rpc: vi.fn().mockResolvedValue({ error: { code: "40001", message: "internal database detail" } }) });
    const result = await POST(request("receive", { reference: "SYN-RECEIVE" }), context);
    expect(result.status).toBe(409);
    expect(await result.json()).toEqual({ error: "procurement_transaction_retry" });
  });

  it("returns the blocking reason and does not cache order evidence", async () => {
    const rpc = vi.fn().mockResolvedValueOnce({ error: { code: "23514", message: "procurement_close_unmatched" } })
      .mockResolvedValueOnce({ data: { id, financial_closes: [] }, error: null });
    createClient.mockResolvedValue({ rpc });
    const blocked = await POST(request("approve_close", { close_id: id, reference: "REVIEW" }), context);
    expect(blocked.status).toBe(422);
    expect(await blocked.json()).toEqual({ error: "procurement_close_unmatched" });
    const readable = await GET(new Request(url), context);
    expect(readable.headers.get("cache-control")).toBe("private, no-store");
  });
});
