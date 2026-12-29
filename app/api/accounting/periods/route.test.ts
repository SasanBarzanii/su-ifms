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

import { GET, POST } from "./route";

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

function validPeriodBody(overrides: Record<string, unknown> = {}) {
  return {
    period_name: "March 2026",
    financial_year: 2026,
    period_type: "monthly",
    start_date: "2026-03-01",
    end_date: "2026-03-31",
    ...overrides,
  };
}

function createPeriodRequest(body: unknown) {
  return new Request("http://localhost/api/accounting/periods", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

describe("Accounting periods API", () => {
  it("denies users without accounting.view before querying data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await GET(new Request("http://localhost/api/accounting/periods"));

    expect(requirePermissionMock).toHaveBeenCalledWith("accounting", "view");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns periods across all verified statuses", async () => {
    const periods = [
      {
        id: "open-period",
        period_name: "Open",
        financial_year: 2026,
        start_date: "2026-03-01",
        end_date: "2026-03-31",
        status: "open",
      },
      {
        id: "closed-period",
        period_name: "Closed",
        financial_year: 2026,
        start_date: "2026-02-01",
        end_date: "2026-02-28",
        status: "closed",
      },
      {
        id: "locked-period",
        period_name: "Locked",
        financial_year: 2026,
        start_date: "2026-01-01",
        end_date: "2026-01-31",
        status: "locked",
      },
    ];
    const query = {
      select: vi.fn(),
      order: vi.fn(),
      eq: vi.fn(),
      range: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({ data: periods, error: null, count: periods.length });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET(new Request("http://localhost/api/accounting/periods"));
    const payload = await response.json();

    expect(response.status).toBe(200);
    expect(payload).toEqual({ success: true, periods, pagination: {page: 1, page_size: 50, total: 3, has_more: false} });
    expect(query.select).toHaveBeenCalledWith(
      "id, period_name, financial_year, start_date, end_date, status", {count: "exact"}
    );
    expect(query.order).toHaveBeenCalledWith("start_date", {
      ascending: false,
    });
    expect(query.eq).not.toHaveBeenCalled();
  });

  it("returns an empty list when no periods are available", async () => {
    const query = {
      select: vi.fn(),
      order: vi.fn(),
      range: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({ data: [], error: null, count: 0 });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET(new Request("http://localhost/api/accounting/periods"));

    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      periods: [],
      pagination: {page: 1, page_size: 50, total: 0, has_more: false},
    });
  });

  it("can request the record after the former 1,000-row boundary with server filters", async () => {
    const period = { id: "oldest", period_name: "Historical", status: "locked" };
    const query = {select: vi.fn(), order: vi.fn(), range: vi.fn(), eq: vi.fn(), ilike: vi.fn()};
    for (const key of ["select", "order", "range", "eq"] as const) query[key].mockReturnValue(query);
    query.ilike.mockResolvedValue({data: [period], count: 1001, error: null});
    createClientMock.mockResolvedValue({from: vi.fn().mockReturnValue(query)});
    const response = await GET(new Request("http://localhost/api/accounting/periods?page=21&financial_year=2026&status=locked&q=Historical"));
    expect(query.range).toHaveBeenCalledWith(1000,1049);
    expect(query.eq).toHaveBeenCalledWith("financial_year","2026");
    expect(query.eq).toHaveBeenCalledWith("status","locked");
    expect(query.ilike).toHaveBeenCalledWith("period_name","%Historical%");
    expect(await response.json()).toEqual({success: true, periods: [period], pagination: {page: 21,page_size: 50,total: 1001,has_more: false}});
  });

  it("filters an existing historical textual fiscal identifier exactly", async () => {
    const period = { id: "historical", financial_year: "UAT-OCT26" };
    const query = { select: vi.fn(), order: vi.fn(), range: vi.fn(), eq: vi.fn() };
    for (const key of ["select", "order", "range"] as const) query[key].mockReturnValue(query);
    query.eq.mockResolvedValue({ data: [period], count: 1, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await GET(new Request("http://localhost/api/accounting/periods?financial_year=UAT-OCT26"));
    expect(response.status).toBe(200);
    expect(query.eq).toHaveBeenCalledWith("financial_year", "UAT-OCT26");
    expect((await response.json()).periods).toEqual([period]);
  });

  it("rejects overlong historical fiscal identifier before querying", async () => {
    const response = await GET(new Request("http://localhost/api/accounting/periods?financial_year=" + "A".repeat(21)));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects invalid filters and does not access data", async () => {
    const response = await GET(new Request("http://localhost/api/accounting/periods?page=0&status=invalid"));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });


  describe("Accounting period creation API", () => {
    it("denies users without accounting.create before querying data", async () => {
      requirePermissionMock.mockResolvedValue(false);

      const response = await POST(createPeriodRequest(validPeriodBody()));

      expect(requirePermissionMock).toHaveBeenCalledWith(
        "accounting",
        "create"
      );
      expect(response.status).toBe(403);
      expect(createClientMock).not.toHaveBeenCalled();
    });

    it.each(["monthly", "quarterly", "annual"])(
      "creates a %s period with only business fields and reports it as open",
      async (periodType) => {
        const insert = vi.fn().mockResolvedValue({ error: null });
        const from = vi.fn().mockReturnValue({ insert });
        createClientMock.mockResolvedValue({ from });

        const response = await POST(
          createPeriodRequest(validPeriodBody({ period_type: periodType }))
        );
        const payload = await response.json();

        expect(response.status).toBe(201);
        expect(payload).toEqual({
          success: true,
          message: "Accounting period created as open.",
        });
        expect(from).toHaveBeenCalledWith("accounting_periods");
        expect(insert).toHaveBeenCalledWith({
          period_name: "March 2026",
          financial_year: 2026,
          period_type: periodType,
          start_date: "2026-03-01",
          end_date: "2026-03-31",
        });
      }
    );

    it("allows a period whose start and end dates are equal", async () => {
      const insert = vi.fn().mockResolvedValue({ error: null });
      createClientMock.mockResolvedValue({
        from: vi.fn().mockReturnValue({ insert }),
      });

      const response = await POST(
        createPeriodRequest(
          validPeriodBody({
            start_date: "2026-03-15",
            end_date: "2026-03-15",
          })
        )
      );

      expect(response.status).toBe(201);
      expect(insert).toHaveBeenCalledWith(
        expect.objectContaining({
          start_date: "2026-03-15",
          end_date: "2026-03-15",
        })
      );
    });

    it.each([
      "status",
      "created_by",
      "created_at",
      "updated_at",
      "closed_by",
      "closed_at",
      "id",
    ])("rejects a client-supplied %s field", async (field) => {
      const response = await POST(
        createPeriodRequest(validPeriodBody({ [field]: "client value" }))
      );

      expect(response.status).toBe(400);
      await expect(response.json()).resolves.toEqual({
        error: "Unsupported accounting period field.",
      });
      expect(createClientMock).not.toHaveBeenCalled();
    });

    it.each([
      ["blank name", { period_name: "   " }],
      ["missing period name", { period_name: undefined }],
      ["missing financial year", { financial_year: undefined }],
      ["missing period type", { period_type: undefined }],
      ["missing start date", { start_date: undefined }],
      ["missing end date", { end_date: undefined }],
      ["null financial year", { financial_year: null }],
      ["fractional financial year", { financial_year: 2026.5 }],
      ["zero financial year", { financial_year: 0 }],
      ["financial year above supported range", { financial_year: 10000 }],
      ["period name longer than database limit", { period_name: "P".repeat(101) }],
      ["non-numeric financial year", { financial_year: "2026" }],
      ["unsupported period type", { period_type: "weekly" }],
      ["invalid start date", { start_date: "2026-02-30" }],
      ["invalid end date", { end_date: "2026-03-32" }],
      ["end date before start date", { end_date: "2026-02-28" }],
    ])("rejects %s before database access", async (_label, overrides) => {
      const response = await POST(
        createPeriodRequest(validPeriodBody(overrides))
      );

      expect(response.status).toBe(400);
      expect(createClientMock).not.toHaveBeenCalled();
    });

    it("returns a safe conflict when the unique period key already exists", async () => {
      const insert = vi.fn().mockResolvedValue({
        error: {
          code: "23505",
          message: "private duplicate constraint details",
        },
      });
      createClientMock.mockResolvedValue({
        from: vi.fn().mockReturnValue({ insert }),
      });

      const response = await POST(createPeriodRequest(validPeriodBody()));
      const payload = await response.json();

      expect(response.status).toBe(409);
      expect(payload).toEqual({
        error: "A period with this name and financial year already exists.",
      });
      expect(JSON.stringify(payload)).not.toContain("private duplicate");
    });

    it("does not expose other database errors", async () => {
      const insert = vi.fn().mockResolvedValue({
        error: {
          code: "42501",
          message: "private row-level security policy detail",
        },
      });
      createClientMock.mockResolvedValue({
        from: vi.fn().mockReturnValue({ insert }),
      });

      const response = await POST(createPeriodRequest(validPeriodBody()));
      const payload = await response.json();

      expect(response.status).toBe(500);
      expect(payload).toEqual({
        error: "Unable to create accounting period.",
      });
      expect(JSON.stringify(payload)).not.toContain("private row-level");
    });
  });

  it("returns a safe error when the period query fails", async () => {
    const query = {
      select: vi.fn(),
      order: vi.fn(),
      range: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({
      data: null,
      error: { message: "private database policy detail" },
    });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET(new Request("http://localhost/api/accounting/periods"));
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to retrieve accounting periods.",
    });
    expect(JSON.stringify(payload)).not.toContain("private database");
  });
});
