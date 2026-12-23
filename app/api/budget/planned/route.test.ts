import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

const accountId = "11111111-1111-4111-8111-111111111111";
const rows = [{
  id: "line-1", financial_year: 2099, account_id: accountId,
  planned_amount: "123456789012345.67",
}];

function request(query = "") {
  return new Request(`http://localhost/api/budget/planned${query}`);
}

function setup(options: { budgetError?: unknown; labelsError?: unknown } = {}) {
  const query = {
    select: vi.fn(), order: vi.fn(), range: vi.fn(), eq: vi.fn(),
  };
  query.select.mockReturnValue(query);
  query.order.mockReturnValue(query);
  query.range.mockReturnValue(query);
  query.eq.mockReturnValue(query);
  Object.assign(query, {
    then: (resolve: (value: unknown) => unknown) => Promise.resolve({
      data: rows,count:1051,
      error: options.budgetError ?? null,
    }).then(resolve),
  });
  const rpc = vi.fn().mockReturnValue({in:vi.fn().mockResolvedValue({
    data: [{ account_id: accountId, account_code: "B-01", account_name: "Planned account" }],
    error: options.labelsError ?? null,
  })});
  createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query), rpc });
  return { query, rpc };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Planned budget API", () => {
  it("requires budget.view before accessing data", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET(request());
    expect(response.status).toBe(403);
    expect(requirePermissionMock).toHaveBeenCalledWith("budget", "view");
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns exact stored amount text and the restricted account label", async () => {
    const { query, rpc } = setup();
    const response = await GET(request("?page=22"));
    expect(query.range).toHaveBeenCalledWith(1050,1099);
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true, pagination:{page:22,page_size:50,total:1051,has_more:false},
      planned_budget_lines: [{
        ...rows[0], account_code: "B-01", account_name: "Planned account",
      }],
    });
    expect(query.select).toHaveBeenCalledWith(
      "id, financial_year, account_id, planned_amount::text",{count:"exact"}
    );
    expect(rpc).toHaveBeenCalledWith("list_planned_budget_account_labels");
    expect(query).not.toHaveProperty("insert");
    expect(query).not.toHaveProperty("update");
  });

  it("validates filters before constructing a database client", async () => {
    expect((await GET(request("?financial_year=0"))).status).toBe(400);
    expect((await GET(request(`?account_id=${encodeURIComponent("not-a-uuid")}`))).status).toBe(400);
    expect((await GET(request("?status=available"))).status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("applies allowlisted year and account filters to the session query", async () => {
    const { query } = setup();
    const response = await GET(request(`?financial_year=2099&account_id=${accountId}`));
    expect(response.status).toBe(200);
    expect(query.eq).toHaveBeenNthCalledWith(1, "financial_year", 2099);
    expect(query.eq).toHaveBeenNthCalledWith(2, "account_id", accountId);
    expect(query.order).toHaveBeenNthCalledWith(1, "financial_year", { ascending: false });
    expect(query.order).toHaveBeenNthCalledWith(2, "account_id", { ascending: true });
  });

  it("returns a sanitized error if the planned rows or label query fails", async () => {
    for (const options of [
      { budgetError: { message: "private budget RLS detail" } },
      { labelsError: { message: "private COA RLS detail" } },
    ]) {
      setup(options);
      const response = await GET(request());
      expect(response.status).toBe(500);
      expect(JSON.stringify(await response.json())).not.toMatch(/private .* RLS detail/);
    }
  });
});
