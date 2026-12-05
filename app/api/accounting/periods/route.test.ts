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

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Accounting periods API", () => {
  it("denies users without accounting.view before querying data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await GET();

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
    };
    query.select.mockReturnValue(query);
    query.order.mockResolvedValue({ data: periods, error: null });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET();
    const payload = await response.json();

    expect(response.status).toBe(200);
    expect(payload).toEqual({ success: true, periods });
    expect(query.select).toHaveBeenCalledWith(
      "id, period_name, financial_year, start_date, end_date, status"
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
    };
    query.select.mockReturnValue(query);
    query.order.mockResolvedValue({ data: [], error: null });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET();

    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      periods: [],
    });
  });

  it("returns a safe error when the period query fails", async () => {
    const query = {
      select: vi.fn(),
      order: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.order.mockResolvedValue({
      data: null,
      error: { message: "private database policy detail" },
    });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET();
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to retrieve accounting periods.",
    });
    expect(JSON.stringify(payload)).not.toContain("private database");
  });
});
