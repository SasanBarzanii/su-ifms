import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET, POST } from "@/app/api/expenses/[id]/payments/[paymentId]/corrections/route";
const mocks = vi.hoisted(() => ({ permission: vi.fn(), rpc: vi.fn() }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: mocks.permission }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: vi.fn(async () => ({ rpc: mocks.rpc })) }));

const id = "eeeeeeee-2000-4000-8000-000000000001";
const paymentId = "eeeeeeee-2000-4000-8000-000000000002";
const correctionId = "eeeeeeee-2000-4000-8000-000000000003";
const ctx = { params: Promise.resolve({ id, paymentId }) };
const url = "http://example.invalid/api/expenses/" + id + "/payments/" + paymentId + "/corrections";
const request = (input: unknown) => new Request(url, { method: "POST", body: JSON.stringify(input) });
describe("settled expense correction API", () => {
  beforeEach(() => { mocks.permission.mockReset().mockResolvedValue(true); mocks.rpc.mockReset(); });

  it("requires the action permission before making a database call", async () => {
    mocks.permission.mockImplementation(async (_, action) => action !== "confirm_correction");
    const response = await POST(request({ action: "confirm", correction_id: correctionId, reference: "TEST", effective_on: "2026-12-22" }), ctx);
    expect(response.status).toBe(403);
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("rejects non-exact amounts at the API boundary", async () => {
    for (const amount of [10.01, "10.009", "0", "Infinity", "0001.00"]) {
      const response = await POST(request({ action: "request", amount, reference: "TEST", reason: "Synthetic", mode: "recovery", request_key: correctionId }), ctx);
      expect(response.status).toBe(400);
    }
    expect(mocks.rpc).not.toHaveBeenCalled();
  });

  it("preserves high-precision amounts and strips unexpected fields", async () => {
    mocks.rpc.mockResolvedValue({ data: correctionId, error: null });
    const response = await POST(request({ action: "request", amount: "999999999999999999.99", reference: " TEST ",
      reason: "Synthetic request", mode: "reissue", request_key: correctionId, actor: "unexpected" }), ctx);
    expect(response.status).toBe(201);
    expect(mocks.rpc).toHaveBeenCalledWith("change_expense_correction", { p_expense: id, p_payment: paymentId, p_action: "request",
      p_input: { amount: "999999999999999999.99", reference: "TEST", reason: "Synthetic request", mode: "reissue", request_key: correctionId } });
  });

  it("does not forward raw database errors", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { code: "23505", message: "internal constraint details" } });
    const response = await POST(request({ action: "record", correction_id: correctionId, reference: "TEST", effective_on: "2026-12-22" }), ctx);
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "expense_correction_conflict" });
  });

  it("returns a retryable conflict when a concurrent financial update wins", async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { code: "40001", message: "internal database detail" } });
    const response = await POST(request({ action: "record", correction_id: correctionId, reference: "TEST", effective_on: "2026-12-22" }), ctx);
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({ error: "expense_transaction_retry" });
  });

  it("validates dates and bounds/paginates read results", async () => {
    const invalid = await POST(request({ action: "confirm", correction_id: correctionId, reference: "TEST", effective_on: "2026-02-30" }), ctx);
    expect(invalid.status).toBe(400);
    mocks.rpc.mockResolvedValue({ data: { can_request: true, corrections: Array(51).fill({ id: correctionId }) }, error: null });
    const response = await GET(new Request(url + "?offset=100"), ctx);
    const data = await response.json();
    expect(mocks.rpc).toHaveBeenCalledWith("read_expense_corrections", { p_expense: id, p_payment: paymentId, p_offset: 100 });
    expect(data.corrections).toHaveLength(50);
    expect(data.next_offset).toBe(150);
  });
});
