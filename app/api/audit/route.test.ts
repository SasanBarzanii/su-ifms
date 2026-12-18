import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));

vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

function makeQuery(result: { data: unknown; error: unknown; count?: number }) {
  const query = {
    select: vi.fn(), order: vi.fn(), range: vi.fn(), eq: vi.fn(), gte: vi.fn(), lt: vi.fn(),
  };
  for (const key of Object.keys(query) as Array<keyof typeof query>) {
    query[key].mockReturnValue(query);
  }
  query.range.mockResolvedValue({ ...result, count: result.count ?? 0 });
  const from = vi.fn().mockReturnValue(query);
  createClientMock.mockResolvedValue({ from });
  return { from, query };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Audit register API", () => {
  it("denies callers without audit.view before database access", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET(new Request("http://localhost/api/audit"));
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns only approved audit metadata with stable pagination", async () => {
    const { from, query } = makeQuery({
      data: [{
        id: "row-1", user_id: "actor-1", action: "UPDATE", module: "accounting",
        table_name: "chart_of_accounts", record_id: "record-1", description: "Account updated",
        created_at: "2026-12-18T10:00:00Z", old_values: { secret: "before" }, new_values: { secret: "after" },
      }],
      error: null,
      count: 51,
    });
    const response = await GET(new Request("http://localhost/api/audit?page=2&page_size=25&module=accounting&from=2026-12-01&to=2026-12-18"));
    const payload = await response.json();
    expect(from).toHaveBeenCalledWith("audit_logs");
    expect(query.select).toHaveBeenCalledWith("id,user_id,action,module,table_name,record_id,description,created_at", { count: "exact" });
    expect(query.range).toHaveBeenCalledWith(25, 49);
    expect(query.eq).toHaveBeenCalledWith("module", "accounting");
    expect(query.gte).toHaveBeenCalledWith("created_at", "2026-12-01T00:00:00.000Z");
    expect(query.lt).toHaveBeenCalledWith("created_at", "2026-12-19T00:00:00.000Z");
    expect(response.status).toBe(200);
    expect(payload.total).toBe(51);
    expect(payload.records[0]).not.toHaveProperty("old_values");
    expect(payload.records[0]).not.toHaveProperty("new_values");
    expect(JSON.stringify(payload)).not.toContain("secret");
  });

  it.each([
    "page=0", "page=-1", "page=10001", "page_size=100", "module=bad%20module",
    "action=%3Cscript%3E", "actor_id=not-a-uuid", "from=2026-02-30",
    "from=2026-12-20&to=2026-12-01", "to=9999-12-31",
  ])("rejects invalid query parameters (%s)", async (query) => {
    const response = await GET(new Request(`http://localhost/api/audit?${query}`));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("sanitizes database errors", async () => {
    makeQuery({ data: null, error: { message: "private schema details" } });
    const response = await GET(new Request("http://localhost/api/audit"));
    const payload = await response.json();
    expect(response.status).toBe(500);
    expect(payload).toEqual({ error: "Unable to retrieve audit records." });
    expect(JSON.stringify(payload)).not.toContain("private schema");
  });
});
