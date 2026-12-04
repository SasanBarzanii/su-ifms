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

const PARENT_ACCOUNT_ID = "22222222-2222-4222-8222-222222222222";

type ParentQueryResult = {
  data: Array<{
    id: string;
    account_code: string;
    account_name: string;
    account_name_ku: string | null;
    account_name_ar: string | null;
  }> | null;
  error: { message: string } | null;
};

function configureParentLookup(parentResult: ParentQueryResult) {
  const journalQuery = {
    select: vi.fn(),
    eq: vi.fn(),
    gte: vi.fn(),
    lte: vi.fn(),
    order: vi.fn(),
    range: vi.fn(),
  };
  journalQuery.select.mockReturnValue(journalQuery);
  journalQuery.eq.mockReturnValue(journalQuery);
  journalQuery.gte.mockReturnValue(journalQuery);
  journalQuery.lte.mockReturnValue(journalQuery);
  journalQuery.order.mockReturnValue(journalQuery);
  journalQuery.range.mockResolvedValue({
    data: [
      {
        id: "posted-entry",
        entry_number: "JE-1",
        entry_date: "2026-03-15",
        description: "Cash receipt",
        reference_number: null,
        status: "posted",
        journal_entry_lines: [
          {
            id: "posted-line",
            account_id: "account-a",
            description: null,
            debit: "1.00",
            credit: "0.00",
            chart_of_accounts: {
              id: "account-a",
              account_code: "1000",
              account_name: "Cash",
              account_name_ku: null,
              account_name_ar: null,
              account_type: "asset",
              normal_balance: "debit",
              parent_id: PARENT_ACCOUNT_ID,
            },
          },
        ],
      },
    ],
    error: null,
  });

  const parentQuery = {
    select: vi.fn(),
    in: vi.fn(),
  };
  parentQuery.select.mockReturnValue(parentQuery);
  parentQuery.in.mockResolvedValue(parentResult);

  const from = vi.fn((table: string) =>
    table === "journal_entries" ? journalQuery : parentQuery
  );
  createClientMock.mockResolvedValue({ from });

  return { from, journalQuery, parentQuery };
}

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
                parent_id: null,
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

  it("returns parent account metadata for posted ledger accounts", async () => {
    const { from, journalQuery, parentQuery } = configureParentLookup({
      data: [
        {
          id: PARENT_ACCOUNT_ID,
          account_code: "1100",
          account_name: "Current Assets",
          account_name_ku: null,
          account_name_ar: null,
        },
      ],
      error: null,
    });

    const response = await GET(
      new Request("http://localhost/api/accounting/general-ledger")
    );
    const payload = await response.json();

    expect(response.status).toBe(200);
    expect(from).toHaveBeenNthCalledWith(1, "journal_entries");
    expect(from).toHaveBeenNthCalledWith(2, "chart_of_accounts");
    expect(journalQuery.select).toHaveBeenCalledWith(
      expect.stringContaining("parent_id")
    );
    expect(parentQuery.select).toHaveBeenCalledWith(
      "id, account_code, account_name, account_name_ku, account_name_ar"
    );
    expect(parentQuery.in).toHaveBeenCalledWith("id", [PARENT_ACCOUNT_ID]);
    expect(payload.ledger.accounts[0].parent_account).toEqual({
      id: PARENT_ACCOUNT_ID,
      account_code: "1100",
      account_name: "Current Assets",
      account_name_ku: null,
      account_name_ar: null,
    });
    expect(payload.ledger.debit_total).toBe("1.00");
    expect(payload.ledger.credit_total).toBe("0.00");
  });

  it("does not expose errors when parent account metadata cannot be retrieved", async () => {
    configureParentLookup({
      data: null,
      error: { message: "private parent account query detail" },
    });

    const response = await GET(
      new Request("http://localhost/api/accounting/general-ledger")
    );
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload.error).toBe("Unable to retrieve the General Ledger.");
    expect(JSON.stringify(payload)).not.toContain("private parent account");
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
