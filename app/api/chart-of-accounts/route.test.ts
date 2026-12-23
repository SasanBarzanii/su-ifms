import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

const { createClientMock, requirePermissionMock, queryMock } = vi.hoisted(() => {
  const query: Record<string, ReturnType<typeof vi.fn>> = {};
  for (const method of ["from", "select", "eq", "or", "order", "range"]) {
    query[method] = vi.fn();
  }
  return {
    createClientMock: vi.fn(),
    requirePermissionMock: vi.fn(),
    queryMock: query,
  };
});

vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET, PATCH } from "@/app/api/chart-of-accounts/route";

describe("Chart of Accounts paginated API", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    requirePermissionMock.mockResolvedValue(true);
    createClientMock.mockResolvedValue({ from: queryMock.from });
    queryMock.from.mockReturnValue(queryMock);
    queryMock.select.mockReturnValue(queryMock);
    queryMock.eq.mockReturnValue(queryMock);
    queryMock.or.mockReturnValue(queryMock);
    queryMock.order.mockReturnValue(queryMock);
    queryMock.range.mockResolvedValue({
      data: [{ id: "account-51", account_code: "0051" }],
      error: null,
      count: 151,
    });
  });

  it("returns a bounded first page and exact filtered total", async () => {
    const response = await GET(new NextRequest("http://localhost/api/chart-of-accounts"));
    const body = await response.json();

    expect(response.status).toBe(200);
    expect(queryMock.select).toHaveBeenCalledWith(expect.stringContaining("account_code"), { count: "exact" });
    expect(queryMock.order).toHaveBeenNthCalledWith(1, "account_code", { ascending: true });
    expect(queryMock.order).toHaveBeenNthCalledWith(2, "id", { ascending: true });
    expect(queryMock.range).toHaveBeenCalledWith(0, 49);
    expect(body).toMatchObject({ count: 151, page: 1, pageSize: 50, hasMore: true });
  });

  it("applies whole-dataset search and filters before the requested page", async () => {
    const response = await GET(new NextRequest(
      "http://localhost/api/chart-of-accounts?q=tuition&type=revenue&status=active&page=2&page_size=75"
    ));
    const body = await response.json();

    expect(response.status).toBe(200);
    expect(queryMock.or).toHaveBeenCalledWith("account_code.ilike.%tuition%,account_name.ilike.%tuition%");
    expect(queryMock.eq).toHaveBeenCalledWith("account_type", "revenue");
    expect(queryMock.eq).toHaveBeenCalledWith("is_active", true);
    expect(queryMock.range).toHaveBeenCalledWith(75, 149);
    expect(body).toMatchObject({ count: 151, page: 2, pageSize: 75, hasMore: true });
  });

  it.each(["page=0", "page=-1", "page=1.5", "page=100001", "page_size=0", "page_size=101"]) (
    "rejects unsafe pagination values (%s) before data access",
    async (query) => {
      const response = await GET(new NextRequest(`http://localhost/api/chart-of-accounts?${query}`));
      expect(response.status).toBe(400);
      expect(createClientMock).not.toHaveBeenCalled();
    }
  );

  it("denies unauthorized reads before creating the database client", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET(new NextRequest("http://localhost/api/chart-of-accounts?page=2"));
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});


describe("Chart of Accounts historical classification", () => {
  it("explains a database rejection of a change to a posted account", async () => {
    const id = "12345678-0123-4234-8234-123456789abc";
    const existingAccount = {
      id, account_type: "revenue", normal_balance: "credit",
      parent_id: null, is_postable: true, is_active: true,
    };
    const journalClassificationConflict = {
      error: { code: "23514", message: "posted_account_classification_locked" },
    };
    const updateQuery = {
      eq: vi.fn().mockReturnThis(),
      select: vi.fn().mockReturnThis(),
      maybeSingle: vi.fn().mockResolvedValue(journalClassificationConflict),
    };
    requirePermissionMock.mockResolvedValueOnce(true);
    createClientMock.mockResolvedValueOnce({
      from: vi.fn()
        .mockReturnValueOnce({ select: () => ({ eq: () => ({ maybeSingle: () => ({ data: existingAccount }) }) }) })
        .mockReturnValueOnce({ select: () => ({ data: [existingAccount] }) })
        .mockReturnValueOnce({ select: () => ({ eq: () => ({ data: [] }) }) })
        .mockReturnValueOnce({ update: () => updateQuery }),
    });

    const response = await PATCH(new NextRequest("http://localhost/api/chart-of-accounts", {
      method: "PATCH",
      body: JSON.stringify({ id, account_type: "liability" }),
    }));

    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({
      error: "An account used in posted journals cannot change code, type, normal balance, parent or posting eligibility.",
    });
  });
});
