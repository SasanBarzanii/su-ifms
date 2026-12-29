import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";
import { createClient as createSupabaseClient } from "@supabase/supabase-js";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({ createClientMock: vi.fn(), requirePermissionMock: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET } from "./route";

const id = "55555555-5555-4555-8555-555555555555";
const context = { params: Promise.resolve({ id }) };
describe("Account detail child register", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    requirePermissionMock.mockImplementation(async (module: string) => module === "accounting");
  });
  it("retrieves child accounts beyond the default database row cap with an exact count", async () => {
    const rows = [{ id: "child-1051", account_code: "1051" }];
    const transport = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(new Response(JSON.stringify([{ id, parent_id: null }]), { headers: { "content-type": "application/json" } }))
      .mockResolvedValueOnce(new Response(JSON.stringify(rows), { headers: { "content-type": "application/json", "content-range": "1050-1050/1051" } }));
    createClientMock.mockResolvedValueOnce(createSupabaseClient("https://synthetic.invalid", "synthetic-test-key", { auth: { persistSession: false, autoRefreshToken: false }, global: { fetch: transport } }));
    const result = await GET(new NextRequest(`http://localhost/api/chart-of-accounts/${id}?child_page=22`), context);
    expect(result.status).toBe(200);
    const query = new URL(String(transport.mock.calls[1][0]));
    expect(query.searchParams.get("parent_id")).toBe(`eq.${id}`);
    expect(query.searchParams.get("offset")).toBe("1050");
    expect(query.searchParams.get("limit")).toBe("50");
    expect(query.searchParams.get("order")).toBe("account_code.asc,id.asc");
    expect(await result.json()).toMatchObject({ children: rows, child_count: 1051, child_page: 22, child_page_size: 50, child_has_more: false, audit_history_available: false });
    expect(transport).toHaveBeenCalledTimes(2);
  });
  it.each(["0", "1.5", "10001", "nonsense"])("rejects an invalid child page (%s)", async page => {
    const result = await GET(new NextRequest(`http://localhost/api/chart-of-accounts/${id}?child_page=${page}`), context);
    expect(result.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });
  it("denies unauthorised detail reads before creating a database client", async () => {
    requirePermissionMock.mockResolvedValueOnce(false);
    const result = await GET(new NextRequest(`http://localhost/api/chart-of-accounts/${id}`), context);
    expect(result.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
