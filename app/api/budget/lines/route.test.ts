import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { PATCH, POST } from "./route";

const accountId = "11111111-1111-4111-8111-111111111111";
const lineId = "22222222-2222-4222-8222-222222222222";
const request = (body: unknown) => new Request("http://localhost/api/budget/lines", {
  method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body),
});
const patchRequest = (body: unknown) => new Request("http://localhost/api/budget/lines", {
  method: "PATCH", headers: { "content-type": "application/json" }, body: JSON.stringify(body),
});

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Budget allocation management API", () => {
  it("requires budget.edit before creating or editing", async () => {
    requirePermissionMock.mockResolvedValue(false);
    expect((await POST(request({ financial_year: 2027, account_id: accountId, planned_amount: "125.00" }))).status).toBe(403);
    expect((await PATCH(patchRequest({ id: lineId, planned_amount: "125.00" }))).status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("creates exact decimal allocations without converting amounts to JavaScript numbers", async () => {
    const insert = vi.fn().mockResolvedValue({ error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({ insert }) });
    const response = await POST(request({ financial_year: 2027, account_id: accountId, planned_amount: "123456789012345678.90" }));
    expect(response.status).toBe(201);
    expect(insert).toHaveBeenCalledWith({ financial_year: 2027, account_id: accountId, planned_amount: "123456789012345678.90" });
  });

  it("rejects malformed years, account identifiers, and decimal precision", async () => {
    for (const body of [
      { financial_year: 0, account_id: accountId, planned_amount: "1.00" },
      { financial_year: 10000, account_id: accountId, planned_amount: "1.00" },
      { financial_year: 2027, account_id: "not-a-uuid", planned_amount: "1.00" },
      { financial_year: 2027, account_id: accountId, planned_amount: "1.001" },
      { financial_year: 2027, account_id: accountId, planned_amount: "-1.00" },
      { financial_year: 2027, account_id: accountId, planned_amount: "1e4" },
      { financial_year: 2027, account_id: accountId, planned_amount: 10 },
    ]) {
      expect((await POST(request(body))).status).toBe(400);
    }
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns a conflict for an existing year and account allocation", async () => {
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({
      insert: vi.fn().mockResolvedValue({ error: { code: "23505" } }),
    }) });
    const response = await POST(request({ financial_year: 2027, account_id: accountId, planned_amount: "10.00" }));
    expect(response.status).toBe(409);
  });

  it("updates only the amount and reports missing or inaccessible rows", async () => {
    const maybeSingle = vi.fn().mockResolvedValue({ data: { id: lineId }, error: null });
    const select = vi.fn().mockReturnValue({ maybeSingle });
    const eq = vi.fn().mockReturnValue({ select });
    const update = vi.fn().mockReturnValue({ eq });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({ update }) });
    expect((await PATCH(patchRequest({ id: lineId, planned_amount: "90.25" }))).status).toBe(200);
    expect(update).toHaveBeenCalledWith({ planned_amount: "90.25" });

    maybeSingle.mockResolvedValueOnce({ data: null, error: null });
    expect((await PATCH(patchRequest({ id: lineId, planned_amount: "90.25" }))).status).toBe(404);
  });
});
