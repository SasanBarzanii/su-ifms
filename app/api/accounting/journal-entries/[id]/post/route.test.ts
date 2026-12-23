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
    `http://localhost/api/accounting/journal-entries/${journalId}/post`,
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

function createEmptyBodyRequest() {
  return new Request(
    `http://localhost/api/accounting/journal-entries/${journalId}/post`,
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
}

function configureClient({
  entry = {
    id: journalId,
    entry_date: "2026-03-15",
    status: "submitted",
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
  postedEntry = { id: journalId },
  postingError = null,
}: {
  entry?: {
    id: string;
    entry_date: string;
    status: string;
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
  postedEntry?: { id: string } | null;
  postingError?: unknown;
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

  const postingQuery = {
    eq: vi.fn(),
    select: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: postedEntry,
      error: postingError,
    }),
  };
  postingQuery.eq.mockReturnValue(postingQuery);
  postingQuery.select.mockReturnValue(postingQuery);

  const journalTable = {
    select: vi.fn().mockReturnValue(entryLookup),
    update: vi.fn().mockReturnValue(postingQuery),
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
    periodTable,
    postingQuery,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Post submitted journal API", () => {
  it("denies users without accounting.approve before database access", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await POST(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "approve"
    );
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("requires a different authorized poster when the database rejects self-approval", async () => {
    configureClient({
      postingError: { code: "42501", message: "journal_independent_poster_required" },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(403);
    await expect(response.json()).resolves.toEqual({
      error: "A different authorized user must approve and post this journal.",
    });
  });

  it("rejects an invalid journal ID before database access", async () => {
    const response = await POST(createRequest(), routeContext("not-a-uuid"));

    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects request bodies so clients cannot supply lifecycle fields", async () => {
    const response = await POST(
      createRequest(JSON.stringify({ protected: "client value" })),
      routeContext()
    );

    expect(response.status).toBe(400);
    await expect(response.json()).resolves.toEqual({
      error: "Posting a journal entry does not accept a request body.",
    });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("allows an empty request body", async () => {
    configureClient();

    const response = await POST(createEmptyBodyRequest(), routeContext());

    expect(response.status).toBe(200);
  });

  it("returns not found for a missing journal", async () => {
    const { from } = configureClient({ entry: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(404);
    expect(from).toHaveBeenCalledTimes(1);
  });

  it("sanitizes journal lookup errors", async () => {
    configureClient({
      entryError: { message: "private journal lookup details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify the journal entry for posting.",
    });
    expect(JSON.stringify(payload)).not.toContain("private journal lookup");
  });

  it.each(["draft", "posted", "reversed"])(
    "rejects a journal whose status is %s",
    async (status) => {
      const { from, journalTable } = configureClient({
        entry: {
          id: journalId,
          entry_date: "2026-03-15",
          status,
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
      expect(from).toHaveBeenCalledTimes(1);
      expect(journalTable.update).not.toHaveBeenCalled();
    }
  );

  it("rejects a submitted journal that already has known posting metadata", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "submitted",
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

  it("rejects a journal without an assigned valid period", async () => {
    const { from, journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "submitted",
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

  it("rejects a journal whose period does not exist", async () => {
    const { journalTable } = configureClient({ period: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("sanitizes period lookup errors", async () => {
    configureClient({
      periodError: { message: "private period lookup details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify the journal accounting period.",
    });
    expect(JSON.stringify(payload)).not.toContain("private period lookup");
  });

  it.each([
    {
      label: "closed",
      period: {
        id: periodId,
        status: "closed",
        start_date: "2026-03-01",
        end_date: "2026-03-31",
      },
      entryDate: "2026-03-15",
    },
    {
      label: "outside its date range",
      period: {
        id: periodId,
        status: "open",
        start_date: "2026-03-01",
        end_date: "2026-03-31",
      },
      entryDate: "2026-04-01",
    },
  ])("rejects a $label accounting period", async ({ period, entryDate }) => {
    const { journalTable } = configureClient({
      period,
      entry: {
        id: journalId,
        entry_date: entryDate,
        status: "submitted",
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

  it("rejects unbalanced totals", async () => {
    const { journalTable } = configureClient({
      entry: {
        id: journalId,
        entry_date: "2026-03-15",
        status: "submitted",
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
        status: "submitted",
        posted_at: null,
        accounting_period_id: periodId,
        journal_entry_lines: [],
      },
    });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(409);
    expect(journalTable.update).not.toHaveBeenCalled();
  });

  it("posts a valid submitted journal by changing status only", async () => {
    const {
      from,
      journalTable,
      periodLookup,
      postingQuery,
    } = configureClient();

    const response = await POST(createRequest(), routeContext());

    expect(from).toHaveBeenNthCalledWith(1, "journal_entries");
    expect(from).toHaveBeenNthCalledWith(2, "accounting_periods");
    expect(periodLookup.eq).toHaveBeenCalledWith("id", periodId);
    expect(journalTable.update).toHaveBeenCalledWith({ status: "posted" });
    expect(postingQuery.eq).toHaveBeenNthCalledWith(1, "id", journalId);
    expect(postingQuery.eq).toHaveBeenNthCalledWith(2, "status", "submitted");
    expect(postingQuery.select).toHaveBeenCalledWith("id");
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      message: "Journal entry posted.",
    });
  });

  it("rejects a stale transition when the submitted row no longer matches", async () => {
    const { journalTable, postingQuery } = configureClient({
      postedEntry: null,
    });

    const response = await POST(createRequest(), routeContext());

    expect(journalTable.update).toHaveBeenCalledWith({ status: "posted" });
    expect(postingQuery.eq).toHaveBeenCalledWith("status", "submitted");
    expect(response.status).toBe(409);
  });

  it("sanitizes database errors", async () => {
    configureClient({
      postingError: { message: "private lifecycle and SQL details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({ error: "Unable to post the journal entry." });
    expect(JSON.stringify(payload)).not.toContain("private lifecycle");
  });
});
