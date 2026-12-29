import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";
import { createClient as createSupabaseClient } from "@supabase/supabase-js";

const { createClientMock, requirePermissionMock, queryMock } = vi.hoisted(() => {
  const query: Record<string, ReturnType<typeof vi.fn>> = {};
  for (const method of ["from", "select", "eq", "neq", "or", "order", "range"]) {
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

import { GET, PATCH, POST } from "@/app/api/chart-of-accounts/route";

describe("Chart of Accounts paginated API", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    requirePermissionMock.mockResolvedValue(true);
    createClientMock.mockResolvedValue({ from: queryMock.from });
    queryMock.from.mockReturnValue(queryMock);
    queryMock.select.mockReturnValue(queryMock);
    queryMock.eq.mockReturnValue(queryMock);
    queryMock.neq.mockReturnValue(queryMock);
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

  it("searches all eligible same-type parents in bounded pages including translated names", async () => {
    const response = await GET(new NextRequest(
      "http://localhost/api/chart-of-accounts?scope=parents&q=5500&type=asset&page=51&page_size=100&exclude_id=11111111-1111-4111-8111-111111111111"
    ));
    expect(response.status).toBe(200);
    expect(queryMock.eq).toHaveBeenCalledWith("is_active", true);
    expect(queryMock.eq).toHaveBeenCalledWith("is_postable", false);
    expect(queryMock.neq).toHaveBeenCalledWith("id", "11111111-1111-4111-8111-111111111111");
    expect(queryMock.eq).toHaveBeenCalledWith("account_type", "asset");
    expect(queryMock.or).toHaveBeenCalledWith("account_code.ilike.%5500%,account_name.ilike.%5500%,account_name_ku.ilike.%5500%,account_name_ar.ilike.%5500%");
    expect(queryMock.range).toHaveBeenCalledWith(5000, 5099);
  });

  it("skips parent lookup for top-level accounts", async () => {
    const response = await GET(new NextRequest("http://localhost/api/chart-of-accounts"));
    expect(queryMock.from).toHaveBeenCalledTimes(1);
    expect(await response.json()).toMatchObject({ accounts: [{ id: "account-51", parent: null }] });
  });

  it("uses the real Supabase adapter to retrieve only unique parent IDs for the current page", async () => {
    const parentId = "55555555-5555-4555-8555-555555555555";
    const hiddenId = "66666666-6666-4666-8666-666666666666";
    const parent = { id: parentId, account_code: "100", account_name: "Synthetic parent" };
    const rows = [
      { id: "child-1", parent_id: parentId }, { id: "child-2", parent_id: parentId },
      { id: "child-3", parent_id: hiddenId }, { id: "top", parent_id: null },
    ];
    const transport = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(new Response(JSON.stringify(rows), { headers: { "content-type": "application/json", "content-range": "50-53/150" } }))
      .mockResolvedValueOnce(new Response(JSON.stringify([parent]), { headers: { "content-type": "application/json" } }));
    createClientMock.mockResolvedValueOnce(createSupabaseClient("https://synthetic.invalid", "synthetic-test-key", {
      auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: transport },
    }));
    const response = await GET(new NextRequest("http://localhost/api/chart-of-accounts?page=2"));
    expect(response.status).toBe(200);
    const first = new URL(String(transport.mock.calls[0][0]));
    const second = new URL(String(transport.mock.calls[1][0]));
    expect(first.pathname).toBe("/rest/v1/chart_of_accounts");
    expect(first.searchParams.get("select")).not.toContain("parent:");
    expect(first.searchParams.get("offset")).toBe("50");
    expect(first.searchParams.get("limit")).toBe("50");
    expect(second.pathname).toBe(first.pathname);
    expect(second.searchParams.get("id")).toBe(`in.(${parentId},${hiddenId})`);
    expect(transport).toHaveBeenCalledTimes(2);
    expect(await response.json()).toMatchObject({ count: 150, page: 2, hasMore: true, accounts: [
      { ...rows[0], parent }, { ...rows[1], parent }, { ...rows[2], parent: null }, { ...rows[3], parent: null },
    ] });
  });

  it("fails the register closed if its bounded parent lookup fails", async () => {
    const transport = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(new Response(JSON.stringify([{ id: "child", parent_id: "55555555-5555-4555-8555-555555555555" }]), { headers: { "content-type": "application/json", "content-range": "0-0/1" } }))
      .mockResolvedValueOnce(new Response(JSON.stringify({ code: "42501", message: "lookup denied" }), { status: 403, headers: { "content-type": "application/json" } }));
    createClientMock.mockResolvedValueOnce(createSupabaseClient("https://synthetic.invalid", "synthetic-test-key", {
      auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: transport },
    }));
    const response = await GET(new NextRequest("http://localhost/api/chart-of-accounts"));
    expect(response.status).toBe(500);
    expect(await response.json()).toEqual({ error: "Unable to retrieve accounts." });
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


describe("Chart of Accounts targeted parent hierarchy validation", () => {
  const parentId = "55555555-5555-4555-8555-555555555555";
  const rootId = "66666666-6666-4666-8666-666666666666";
  const childId = "77777777-7777-4777-8777-777777777777";
  function account(id: string, parent_id: string | null) {
    return { id, parent_id, account_type: "asset", normal_balance: "debit", is_active: true, is_postable: false };
  }
  function queryFor(data: object | null) {
    const eq = vi.fn().mockReturnValue({ maybeSingle: vi.fn().mockResolvedValue({ data, error: null }) });
    return { select: vi.fn().mockReturnValue({ eq }), eq };
  }

  it("creates a child under a parent outside the first 5,000 rows with only targeted lookups", async () => {
    const parent = queryFor(account(parentId, rootId));
    const root = queryFor(account(rootId, null));
    const insert = vi.fn().mockReturnValue({ select: () => ({ single: async () => ({ data: { id: childId }, error: null }) }) });
    const from = vi.fn().mockReturnValueOnce(parent).mockReturnValueOnce(root).mockReturnValueOnce({ insert });
    requirePermissionMock.mockResolvedValueOnce(true);
    createClientMock.mockResolvedValueOnce({ from });
    const response = await POST(new NextRequest("http://localhost/api/chart-of-accounts", {
      method: "POST",
      body: JSON.stringify({ account_code: "5501", account_name: "Child beyond selector limit", account_type: "asset", normal_balance: "debit", parent_id: parentId, is_active: true, is_postable: true }),
    }));
    expect(response.status).toBe(201);
    expect(parent.eq).toHaveBeenCalledWith("id", parentId);
    expect(root.eq).toHaveBeenCalledWith("id", rootId);
    expect(insert).toHaveBeenCalledWith(expect.objectContaining({ parent_id: parentId }));
    expect(from).toHaveBeenCalledTimes(3);
  });

  it("retains cycle rejection when the proposed parent is a descendant in a large hierarchy", async () => {
    const child = queryFor(account(childId, null));
    const parent = queryFor(account(parentId, childId));
    const root = queryFor(account(childId, null));
    const from = vi.fn().mockReturnValueOnce(child).mockReturnValueOnce(parent).mockReturnValueOnce(root);
    requirePermissionMock.mockResolvedValueOnce(true);
    createClientMock.mockResolvedValueOnce({ from });
    const response = await PATCH(new NextRequest("http://localhost/api/chart-of-accounts", {
      method: "PATCH",
      body: JSON.stringify({ id: childId, parent_id: parentId }),
    }));
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({ error: "The selected parent would create a circular account hierarchy." });
    expect(parent.eq).toHaveBeenCalledWith("id", parentId);
    expect(root.eq).toHaveBeenCalledWith("id", childId);
  });
});
