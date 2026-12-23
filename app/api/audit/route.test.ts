import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));

vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

function makeQuery(result: { data: unknown; error: unknown }) {
  const rpc = vi.fn().mockResolvedValue(result);
  createClientMock.mockResolvedValue({rpc});
  return rpc;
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
    const rpc = makeQuery({
      data: {records:[{
        id: "row-1", user_id: "actor-1", action: "UPDATE", module: "accounting",
        table_name: "chart_of_accounts", record_id: "record-1", description: "Account updated",
        created_at: "2026-12-18T10:00:00Z", old_values: { secret: "before" }, new_values: { secret: "after" },
      }],total:51,modules:["accounting","reports"]},error:null,
    });
    const response = await GET(new Request("http://localhost/api/audit?page=2&page_size=25&module=accounting&from=2026-12-01&to=2026-12-18&q= literal "));
    const payload = await response.json();
    expect(rpc).toHaveBeenCalledWith("audit_register_page",{
      p_scope:"all",p_offset:25,p_limit:25,p_search:"literal",p_module:"accounting",p_action:null,p_table:null,
      p_record_id:null,p_actor_id:null,p_from:"2026-12-01",p_to:"2026-12-18",
    });
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    expect(payload.modules).toEqual(["accounting","reports"]);
    expect(response.status).toBe(200);
    expect(payload.total).toBe(51);
    expect(payload.records[0]).not.toHaveProperty("old_values");
    expect(payload.records[0]).not.toHaveProperty("new_values");
    expect(JSON.stringify(payload)).not.toContain("secret");
  });

  it.each([
    "page=0", "page=-1", "page=999999999", "page_size=100", "module=bad%20module",
    "action=%3Cscript%3E", "actor_id=not-a-uuid","record_id=invalid","scope=admin","scope=administration&module=accounting", "from=2026-02-30",
    "from=2026-12-20&to=2026-12-01", "to=9999-12-31",
  ])("rejects invalid query parameters (%s)", async (query) => {
    const response = await GET(new Request(`http://localhost/api/audit?${query}`));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("passes administration scope and complete identifiers to the database", async () => {
    const id="abababab-7000-4000-8000-000000000205";
    const rpc=makeQuery({data:{records:[],modules:["policy_settings"],total:0},error:null});
    const response=await GET(new Request("http://localhost/api/audit?scope=administration&module=policy_settings&record_id="+id));
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("audit_register_page",expect.objectContaining({p_scope:"administration",p_record_id:id,p_module:"policy_settings"}));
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
