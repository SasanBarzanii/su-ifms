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

import { POST } from "./route";

const journalId = "00000000-0000-4000-8000-000000000001";
const periodId = "00000000-0000-4000-8000-000000000002";

function routeContext(id = journalId) {
  return { params: Promise.resolve({ id }) };
}

function createRequest(body?: string) {
  return new Request(
    `http://localhost/api/accounting/journal-entries/${journalId}/submit`,
    {
      method: "POST",
      ...(body === undefined
        ? {}
        : {
            headers: { "Content-Type": "application/json" },
            body,
          }),
    }
  );
}

function configureClient({
  entry = {
    id: journalId,
    entry_date: "2026-03-15",
    status: "draft",
    approved_by: null,
    posted_at: null,
    accounting_period_id: periodId,
    journal_entry_lines: [
      { debit: "10.00", credit: "0.00" },
      { debit: "0.00", credit: "10.00" },
    ],
  },
  entryError = null,
  period = {
    id: periodId,
    status: "open",
    start_date: "2026-03-01",
    end_date: "2026-03-31",
  },
  periodError = null,
  submittedEntry = {
    id: journalId,
    status: "submitted",
    approved_by: null,
    posted_at: null,
  },
  submissionError = null,
}: {
  entry?: {
    id: string;
    entry_date: string;
    status: string;
    approved_by: string | null;
    posted_at: string | null;
    accounting_period_id: string | null;
    journal_entry_lines: Array<{ debit: string; credit: string }>;
  } | null;
  entryError?: unknown;
  period?: {
    id: string;
    status: string;
    start_date: string;
    end_date: string;
  } | null;
  periodError?: unknown;
  submittedEntry?: {
    id: string;
    status: string;
    approved_by: string | null;
    posted_at: string | null;
  } | null;
  submissionError?: unknown;
} = {}) {
  const entryLookup = {
    select: vi.fn(),
    eq: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: entry,
      error: entryError,
    }),
  };
  entryLookup.select.mockReturnValue(entryLookup);
  entryLookup.eq.mockReturnValue(entryLookup);

  const periodLookup = {
    select: vi.fn(),
    eq: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: period,
      error: periodError,
    }),
  };
  periodLookup.select.mockReturnValue(periodLookup);
  periodLookup.eq.mockReturnValue(periodLookup);

  const submissionQuery = {
    eq: vi.fn(),
    select: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: submittedEntry,
      error: submissionError,
    }),
  };
  submissionQuery.eq.mockReturnValue(submissionQuery);
  submissionQuery.select.mockReturnValue(submissionQuery);

  const journalTable = {
    select: vi.fn().mockReturnValue(entryLookup),
    update: vi.fn().mockReturnValue(submissionQuery),
  };
  const periodTable = {
    select: vi.fn().mockReturnValue(periodLookup),
  };
  const from = vi.fn((table: string) =>
    table === "journal_entries" ? journalTable : periodTable
  );
  createClientMock.mockResolvedValue({ from });

  return {
    entryLookup,
    from,
    journalTable,
    periodLookup,
    submissionQuery,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Submit Draft journal API", () => {
  it("submits an authorized Draft journal without changing its details or metadata", async () => {
    const { from, journalTable, periodLookup, submissionQuery } =
      configureClient();

    const response = await POST(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "create"
    );
    expect(from).toHaveBeenNthCalledWith(1, "journal_entries");
    expect(from).toHaveBeenNthCalledWith(2, "accounting_periods");
    expect(from).toHaveBeenNthCalledWith(3, "journal_entries");
    expect(periodLookup.eq).toHaveBeenCalledWith("id", periodId);
    expect(journalTable.update).toHaveBeenCalledWith({
      status: "submitted",
    });
    expect(submissionQuery.eq).toHaveBeenNthCalledWith(1, "id", journalId);
    expect(submissionQuery.eq).toHaveBeenNthCalledWith(2, "status", "draft");
    expect(submissionQuery.select).toHaveBeenCalledWith(
      "id, status, approved_by, posted_at"
    );
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      message: "Journal entry submitted.",
    });
  });

  it("denies users without accounting.create before accessing journal data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await POST(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "create"
    );
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects an invalid journal ID before database access", async () => {
    const response = await POST(createRequest(), routeContext("not-a-uuid"));

    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns not found for a nonexistent journal", async () => {
    configureClient({ entry: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(404);
  });

  it.each(["submitted", "posted", "reversed"])(
    "rejects a journal whose status is %s",
    async (status) => {
      const { journalTable } = configureClient({
        entry: {
          id: journalId,
          entry_date: "2026-03-15",
          status,
          approved_by: null,
          posted_at: null,
          accounting_period_id: periodId,
          journal_entry_lines: [
            { debit: "10.00", credit: "0.00" },
            { debit: "0.00", credit: "10.00" },
          ],
        },
      });

      const response = await POST(createRequest(), routeContext());

      expect(response.status).toBe(409);
      expect(journalTable.update).not.toHaveBeenCalled();
    }
  );

  it.each([
    ["approved_by", { approved_by: "client-value" }],
    ["posted_at", { posted_at: "client-value" }],
    ["status", { status: "posted" }],
    ["journal details", { entry_date: "2026-03-20", description: "changed" }],
    ["journal lines", { lines: [{ debit: 100, credit: 0 }] }],
  ])("rejects client-supplied %s", async (_label, body) => {
    const response = await POST(
      createRequest(JSON.stringify(body)),
      routeContext()
    );

    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("allows an empty request body", async () => {
    configureClient();
    const request = new Request(
      `http://localhost/api/accounting/journal-entries/${journalId}/submit`,
      {
        method: "POST",
        body: new ReadableStream<Uint8Array>({
          start(controller) {
            controller.close();
          },
        }),
        duplex: "half",
      } as RequestInit & { duplex: "half" }
    );

    const response = await POST(request, routeContext());

    expect(response.status).toBe(200);
  });

  it("rejects a Draft journal with approval or posting metadata", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: "existing-approver",
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [
          { debit: "10.00", credit: "0.00" },
          { debit: "0.00", credit: "10.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("rejects a Draft journal with posting metadata", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: null,
        posted_at: "2026-03-15T12:00:00Z",
        accounting_period_id: periodId,
        journal_entry_lines: [
          { debit: "10.00", credit: "0.00" },
          { debit: "0.00", credit: "10.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("rejects a journal without an assigned accounting period", async () => {
    const { from, journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: null,
        posted_at: null,
        accounting_period_id: null,
        journal_entry_lines: [
          { debit: "10.00", credit: "0.00" },
          { debit: "0.00", credit: "10.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(from).toHaveBeenCalledTimes(1);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("rejects a nonexistent accounting period", async () => {
    const { journalTable } = configureClient({ period: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it.each(["closed", "locked"])(
    "rejects a %s accounting period",
    async (status) => {
      const { journalTable } = configureClient({
        period: {
          id: periodId,
          status,
          start_date: "2026-03-01",
          end_date: "2026-03-31",
        },
      });

      const response = await POST(createRequest(), routeContext());

      expect(response.status).toBe(409);
      expect(journalTable.update).not.toHaveBeenCalled();
    }
  );

  it("rejects an entry date outside the accounting period", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-04-01",
        status: "draft",
        approved_by: null,
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [
          { debit: "10.00", credit: "0.00" },
          { debit: "0.00", credit: "10.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("requires at least two journal lines", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: null,
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [{ debit: "10.00", credit: "0.00" }],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("rejects unbalanced totals", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: null,
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [
          { debit: "10.00", credit: "0.00" },
          { debit: "0.00", credit: "9.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("rejects zero totals", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "draft",
        approved_by: null,
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [
          { debit: "0.00", credit: "0.00" },
          { debit: "0.00", credit: "0.00" },
        ],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("does not mutate journal lines while changing status", async () => {
    const { from, journalTable } = configureClient();

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(200);
    expect(journalTable.update).toHaveBeenCalledTimes(1);
    expect(journalTable.update).toHaveBeenCalledWith({
      status: "submitted",
    });
    expect(from.mock.calls.map(([table]) => table)).toEqual([
      "journal_entries",
      "accounting_periods",
      "journal_entries",
    ]);
  });

  it("rejects a stale transition if the row is no longer Draft", async () => {
    const { submissionQuery } = configureClient({ submittedEntry: null });

    const response = await POST(createRequest(), routeContext());

    expect(submissionQuery.eq).toHaveBeenCalledWith("status", "draft");
    expect(response.status).toBe(409);
  });

  it("sanitizes journal lookup errors", async () => {
    configureClient({
      entryError: { message: "private journal lookup details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify the journal entry for submission.",
    });
    expect(JSON.stringify(payload)).not.toContain("private journal lookup");
  });

  it("sanitizes accounting period lookup errors", async () => {
    configureClient({
      periodError: { message: "private accounting period details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify the journal accounting period.",
    });
    expect(JSON.stringify(payload)).not.toContain("private accounting period");
  });

  it("sanitizes lifecycle-trigger rejections", async () => {
    configureClient({
      submissionError: { message: "private trigger and SQL details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({ error: "Unable to submit the journal entry." });
    expect(JSON.stringify(payload)).not.toContain("private trigger");
  });

  it("does not report success if lifecycle metadata is unexpectedly populated", async () => {
    configureClient({
      submittedEntry: {
        id: journalId,
        status: "submitted",
        approved_by: "database-value",
        posted_at: null,
      },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({ error: "Unable to submit the journal entry." });
    expect(JSON.stringify(payload)).not.toContain("database-value");
  });
});
