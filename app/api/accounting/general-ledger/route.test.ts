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

describe("General Ledger API", () => {
  it("denies users without accounting.view before querying data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await GET(
      new Request("http://localhost/api/accounting/general-ledger")
    );

    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("queries posted journals only and returns account-level activity", async () => {
    const query = {
      select: vi.fn(),
      eq: vi.fn(),
      gte: vi.fn(),
      lte: vi.fn(),
      order: vi.fn(),
      range: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.eq.mockReturnValue(query);
    query.gte.mockReturnValue(query);
    query.lte.mockReturnValue(query);
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({
      data: [
        {
          id: "posted-entry",
          entry_number: "JE-1",
          entry_date: "2026-03-15",
          description: "Tuition receipt",
          reference_number: "RCPT-1",
          status: "posted",
          journal_entry_lines: [
            {
              id: "posted-line",
              account_id: "account-a",
              description: "Cash received",
              debit: "0.10",
              credit: "0.00",
              chart_of_accounts: {
                id: "account-a",
                account_code: "1000",
                account_name: "Cash",
                account_name_ku: null,
                account_name_ar: null,
                account_type: "asset",
                normal_balance: "debit",
              },
            },
          ],
        },
        {
          id: "draft-entry",
          entry_number: "JE-2",
          entry_date: "2026-03-16",
          description: "Draft",
          reference_number: null,
          status: "draft",
          journal_entry_lines: [],
        },
      ],
      error: null,
    });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET(
      new Request("http://localhost/api/accounting/general-ledger")
    );
    const payload = await response.json();

    expect(query.eq).toHaveBeenCalledWith("status", "posted");
    expect(query.gte).not.toHaveBeenCalled();
    expect(query.lte).not.toHaveBeenCalled();
    expect(response.status).toBe(200);
    expect(payload.ledger.accounts[0].transactions).toEqual([
      {
        line_id: "posted-line",
        date: "2026-03-15",
        journal_entry_id: "posted-entry",
        journal_number: "JE-1",
        journal_description: "Tuition receipt",
        reference_number: "RCPT-1",
        line_description: "Cash received",
        debit: "0.10",
        credit: "0.00",
      },
    ]);
    expect(payload.ledger.accounts[0].normal_balance).toBe("debit");
    expect(JSON.stringify(payload)).not.toContain("draft-entry");
  });

  it.each([
    [
      "start_date=2026-02-30",
      "Invalid start date. Use a valid YYYY-MM-DD date.",
    ],
    ["end_date=2026-3-01", "Invalid end date. Use a valid YYYY-MM-DD date."],
    [
      "start_date=2026-04-01&end_date=2026-03-31",
      "Start date must be on or before end date.",
    ],
  ])("rejects invalid date query parameters", async (queryString, error) => {
    const response = await GET(
      new Request(
        `http://localhost/api/accounting/general-ledger?${queryString}`
      )
    );

    expect(response.status).toBe(400);
    await expect(response.json()).resolves.toEqual({ error });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it.each([
    {
      queryString: "start_date=2026-03-01",
      startDate: "2026-03-01",
      endDate: null,
    },
    {
      queryString: "end_date=2026-03-31",
      startDate: null,
      endDate: "2026-03-31",
    },
    {
      queryString: "start_date=2026-03-01&end_date=2026-03-31",
      startDate: "2026-03-01",
      endDate: "2026-03-31",
    },
  ])(
    "applies optional date filters to posted journal retrieval",
    async ({ queryString, startDate, endDate }) => {
      const query = {
        select: vi.fn(),
        eq: vi.fn(),
        gte: vi.fn(),
        lte: vi.fn(),
        order: vi.fn(),
        range: vi.fn().mockResolvedValue({ data: [], error: null }),
      };
      query.select.mockReturnValue(query);
      query.eq.mockReturnValue(query);
      query.gte.mockReturnValue(query);
      query.lte.mockReturnValue(query);
      query.order.mockReturnValue(query);
      createClientMock.mockResolvedValue({
        from: vi.fn().mockReturnValue(query),
      });

      const response = await GET(
        new Request(
          `http://localhost/api/accounting/general-ledger?${queryString}`
        )
      );
      const payload = await response.json();

      expect(response.status).toBe(200);
      expect(query.eq).toHaveBeenCalledWith("status", "posted");
      if (startDate) {
        expect(query.gte).toHaveBeenCalledWith("entry_date", startDate);
      } else {
        expect(query.gte).not.toHaveBeenCalled();
      }
      if (endDate) {
        expect(query.lte).toHaveBeenCalledWith("entry_date", endDate);
      } else {
        expect(query.lte).not.toHaveBeenCalled();
      }
      expect(payload.ledger.debit_total).toBe("0.00");
      expect(payload.ledger.credit_total).toBe("0.00");
      expect(payload.ledger.opening_balance).toBeNull();
    }
  );

  it("does not expose raw database errors", async () => {
    const query = {
      select: vi.fn(),
      eq: vi.fn(),
      gte: vi.fn(),
      lte: vi.fn(),
      order: vi.fn(),
      range: vi.fn(),
    };
    query.select.mockReturnValue(query);
    query.eq.mockReturnValue(query);
    query.gte.mockReturnValue(query);
    query.lte.mockReturnValue(query);
    query.order.mockReturnValue(query);
    query.range.mockResolvedValue({
      data: null,
      error: { message: "private database detail" },
    });
    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(query),
    });

    const response = await GET(
      new Request("http://localhost/api/accounting/general-ledger")
    );
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload.error).toBe("Unable to retrieve the General Ledger.");
    expect(JSON.stringify(payload)).not.toContain("private database");
  });
});
