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
    const response = await GET(new Request("http://localhost/api/budget/accounts"));
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns eligible account options from the protected database function", async () => {
    const query = {order: vi.fn(), range: vi.fn()};
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({
      data: [{ account_id: "11111111-1111-4111-8111-111111111111", account_code: "6100", account_name: "Supplies", account_type: "expense" }],
      error: null, count: 1,
    });
    const rpc = vi.fn().mockReturnValue(query);
    createClientMock.mockResolvedValue({ rpc });
    const response = await GET(new Request("http://localhost/api/budget/accounts"));
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("list_budget_account_options", {}, {count: "exact"});
    expect(query.range).toHaveBeenCalledWith(0,49);
    await expect(response.json()).resolves.toMatchObject({ success: true, accounts: [{ account_code: "6100" }] });
  });

  it("sanitizes database errors", async () => {
    const query = {order: vi.fn(), range: vi.fn()};
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({data: null, error: {message:"private SQL detail"}});
    createClientMock.mockResolvedValue({rpc: vi.fn().mockReturnValue(query)});
    const response = await GET(new Request("http://localhost/api/budget/accounts"));
    expect(response.status).toBe(500);
    expect(JSON.stringify(await response.json())).not.toContain("private SQL detail");
  });
});

it("returns accounts beyond the former API cap with exact pagination metadata and search", async () => {
    const query = {order: vi.fn(), range: vi.fn(), or: vi.fn()};
    query.order.mockReturnValue(query); query.range.mockReturnValue(query);
    query.or.mockResolvedValue({data:[{account_id:"last", account_code:"9999"}],count:1001,error:null});
    createClientMock.mockResolvedValue({rpc:vi.fn().mockReturnValue(query)});
    const response=await GET(new Request("http://localhost/api/budget/accounts?page=21&q=Supplies"));
    expect(response.status).toBe(200);
    expect(query.range).toHaveBeenCalledWith(1000,1049);
    expect(query.or).toHaveBeenCalledWith("account_code.ilike.%Supplies%,account_name.ilike.%Supplies%");
    expect(await response.json()).toMatchObject({accounts:[{account_id:"last"}],pagination:{page:21,total:1001,has_more:false}});
});
