import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));

vi.mock("@/src/lib/supabase-server", () => ({
  createClient: createClientMock,
}));

vi.mock("@/src/lib/authorization", () => ({
  requirePermission: requirePermissionMock,
}));

import { GET } from "./route";

const periodId = "period-123";
const routeContext = (id = periodId) => ({
  params: Promise.resolve({ id }),
});

function createAuditQuery(result: {
  data: unknown;
  error: unknown;
}) {
  const query = {
    select: vi.fn(),
    eq: vi.fn(),
    order: vi.fn(),
    limit: vi.fn(),
  };
  query.select.mockReturnValue(query);
  query.eq.mockReturnValue(query);
  query.order.mockReturnValue(query);
  query.limit.mockResolvedValue(result);

  const from = vi.fn().mockReturnValue(query);
  createClientMock.mockResolvedValue({ from });

  return { from, query };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Accounting period audit history API", () => {
  it("denies users without accounting.view before querying audit data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await GET(
      new Request(`http://localhost/api/accounting/periods/${periodId}/audit-history`),
      routeContext()
    );

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "view"
    );
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("does not query or return audit data without audit.view", async () => {
    requirePermissionMock.mockImplementation(
      async (module: string, action: string) =>
        module === "accounting" && action === "view"
    );

    const response = await GET(
      new Request(`http://localhost/api/accounting/periods/${periodId}/audit-history`),
      routeContext()
    );
    const payload = await response.json();

    expect(requirePermissionMock).toHaveBeenNthCalledWith(
      1,
      "accounting",
      "view"
    );
    expect(requirePermissionMock).toHaveBeenNthCalledWith(2, "audit", "view");
    expect(response.status).toBe(200);
    expect(payload).toEqual({
      success: true,
      audit_history: null,
      audit_history_available: false,
    });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns only scoped, approved audit fields to authorized users", async () => {
    const { from, query } = createAuditQuery({
      data: [
        {
          action: "INSERT",
          description: "Period created",
          created_at: "2026-12-05T12:00:00Z",
          user_id: "internal-user-id",
          old_values: { private: "old" },
          new_values: { private: "new" },
        },
      ],
      error: null,
    });

    const response = await GET(
      new Request(`http://localhost/api/accounting/periods/${periodId}/audit-history`),
      routeContext()
    );
    const payload = await response.json();

    expect(requirePermissionMock).toHaveBeenNthCalledWith(
      1,
      "accounting",
      "view"
    );
    expect(requirePermissionMock).toHaveBeenNthCalledWith(2, "audit", "view");
    expect(from).toHaveBeenCalledWith("audit_logs");
    expect(query.select).toHaveBeenCalledWith(
      "action, description, created_at"
    );
    expect(query.eq).toHaveBeenNthCalledWith(1, "module", "accounting");
    expect(query.eq).toHaveBeenNthCalledWith(
      2,
      "table_name",
      "accounting_periods"
    );
    expect(query.eq).toHaveBeenNthCalledWith(3, "record_id", periodId);
    expect(query.order).toHaveBeenCalledWith("created_at", {
      ascending: false,
    });
    expect(query.limit).toHaveBeenCalledWith(50);
    expect(response.status).toBe(200);
    expect(payload).toEqual({
      success: true,
      audit_history: [
        {
          action: "INSERT",
          description: "Period created",
          created_at: "2026-12-05T12:00:00Z",
        },
      ],
      audit_history_available: true,
    });
    expect(JSON.stringify(payload)).not.toContain("internal-user-id");
    expect(JSON.stringify(payload)).not.toContain("private");
  });

  it("returns an empty history when no audit records exist", async () => {
    createAuditQuery({ data: [], error: null });

    const response = await GET(
      new Request(`http://localhost/api/accounting/periods/${periodId}/audit-history`),
      routeContext()
    );

    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      audit_history: [],
      audit_history_available: true,
    });
  });

  it("rejects an empty or whitespace period ID before database access", async () => {
    const response = await GET(
      new Request("http://localhost/api/accounting/periods/%20/audit-history"),
      routeContext(" ")
    );

    expect(response.status).toBe(400);
    await expect(response.json()).resolves.toEqual({
      error: "Invalid accounting period ID.",
    });
    expect(createClientMock).not.toHaveBeenCalled();
    expect(requirePermissionMock).toHaveBeenCalledTimes(1);
  });

  it("sanitizes audit query failures", async () => {
    createAuditQuery({
      data: null,
      error: { message: "private audit policy detail" },
    });

    const response = await GET(
      new Request(`http://localhost/api/accounting/periods/${periodId}/audit-history`),
      routeContext()
    );
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to retrieve accounting period audit history.",
    });
    expect(JSON.stringify(payload)).not.toContain("private audit policy");
  });
});
