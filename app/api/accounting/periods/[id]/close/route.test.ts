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

const periodId = "00000000-0000-4000-8000-000000000001";

function routeContext(id = periodId) {
  return { params: Promise.resolve({ id }) };
}

function createRequest(body?: string) {
  return new Request(
    `http://localhost/api/accounting/periods/${periodId}/close`,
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
    `http://localhost/api/accounting/periods/${periodId}/close`,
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
  period = { id: periodId, status: "open" },
  periodError = null,
  pendingJournals = [],
  journalError = null,
  closedPeriod = { id: periodId },
  closeError = null,
}: {
  period?: { id: string; status: string } | null;
  periodError?: unknown;
  pendingJournals?: Array<{ id: string }>;
  journalError?: unknown;
  closedPeriod?: { id: string } | null;
  closeError?: unknown;
} = {}) {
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

  const journalQuery = {
    select: vi.fn(),
    eq: vi.fn(),
    in: vi.fn(),
    limit: vi.fn().mockResolvedValue({
      data: pendingJournals,
      error: journalError,
    }),
  };
  journalQuery.select.mockReturnValue(journalQuery);
  journalQuery.eq.mockReturnValue(journalQuery);
  journalQuery.in.mockReturnValue(journalQuery);

  const closeQuery = {
    eq: vi.fn(),
    select: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: closedPeriod,
      error: closeError,
    }),
  };
  closeQuery.eq.mockReturnValue(closeQuery);
  closeQuery.select.mockReturnValue(closeQuery);

  const periodTable = {
    select: vi.fn().mockReturnValue(periodLookup),
    update: vi.fn().mockReturnValue(closeQuery),
  };
  const from = vi.fn((table: string) =>
    table === "accounting_periods" ? periodTable : journalQuery
  );
  createClientMock.mockResolvedValue({ from });

  return {
    closeQuery,
    from,
    journalQuery,
    periodLookup,
    periodTable,
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Close accounting period API", () => {
  it("closes an open period after checking pending journals", async () => {
    const { closeQuery, from, journalQuery, periodLookup, periodTable } =
      configureClient();

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "close_period"
    );
    expect(from).toHaveBeenNthCalledWith(1, "accounting_periods");
    expect(periodTable.select).toHaveBeenCalledWith("id, status");
    expect(periodLookup.eq).toHaveBeenCalledWith("id", periodId);
    expect(from).toHaveBeenNthCalledWith(2, "journal_entries");
    expect(journalQuery.select).toHaveBeenCalledWith("id");
    expect(journalQuery.eq).toHaveBeenCalledWith(
      "accounting_period_id",
      periodId
    );
    expect(journalQuery.in).toHaveBeenCalledWith("status", [
      "draft",
      "submitted",
    ]);
    expect(journalQuery.limit).toHaveBeenCalledWith(1);
    expect(periodTable.update).toHaveBeenCalledWith({ status: "closed" });
    expect(closeQuery.eq).toHaveBeenNthCalledWith(1, "id", periodId);
    expect(closeQuery.eq).toHaveBeenNthCalledWith(2, "status", "open");
    expect(closeQuery.select).toHaveBeenCalledWith("id");
    expect(response.status).toBe(200);
    expect(payload).toEqual({
      success: true,
      message: "Accounting period closed.",
    });
  });

  it("accepts an empty but non-null request stream", async () => {
    configureClient();

    const response = await POST(createEmptyBodyRequest(), routeContext());

    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      message: "Accounting period closed.",
    });
  });

  it("denies users without accounting.close_period before database access", async () => {
    requirePermissionMock.mockImplementation(
      async (module: string, action: string) =>
        module === "accounting" && action === "view"
    );

    const response = await POST(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenNthCalledWith(
      1,
      "accounting",
      "view"
    );
    expect(requirePermissionMock).toHaveBeenNthCalledWith(
      2,
      "accounting",
      "close_period"
    );
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("denies users without accounting.view before reading period data", async () => {
    requirePermissionMock.mockResolvedValue(false);

    const response = await POST(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenCalledWith(
      "accounting",
      "view"
    );
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects an invalid period ID before database access", async () => {
    const response = await POST(createRequest(), routeContext("not-a-uuid"));

    expect(response.status).toBe(400);
    await expect(response.json()).resolves.toEqual({
      error: "Invalid accounting period ID.",
    });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns not found for a valid but nonexistent period ID", async () => {
    const { from } = configureClient({ period: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(404);
    await expect(response.json()).resolves.toEqual({
      error: "Accounting period not found.",
    });
    expect(from).toHaveBeenCalledTimes(1);
  });

  it.each(["closed", "locked"])(
    "rejects a period whose status is %s",
    async (status) => {
      const { from, periodTable } = configureClient({
        period: { id: periodId, status },
      });

      const response = await POST(createRequest(), routeContext());

      expect(response.status).toBe(409);
      await expect(response.json()).resolves.toEqual({
        error: "Only open accounting periods can be closed.",
      });
      expect(from).toHaveBeenCalledTimes(1);
      expect(periodTable.update).not.toHaveBeenCalled();
    }
  );

  it.each(["draft", "submitted"])(
    "does not close when a %s journal remains in the period",
    async (status) => {
      const { journalQuery, periodTable } = configureClient({
        pendingJournals: [{ id: `${status}-journal` }],
      });

      const response = await POST(createRequest(), routeContext());

      expect(response.status).toBe(409);
      await expect(response.json()).resolves.toEqual({
        error:
          "The accounting period cannot be closed while draft or submitted journals remain.",
      });
      expect(journalQuery.in).toHaveBeenCalledWith("status", [
        "draft",
        "submitted",
      ]);
      expect(periodTable.update).not.toHaveBeenCalled();
    }
  );

  it.each(["closed_by", "closed_at", "status"])(
    "rejects client-supplied %s without database access",
    async (field) => {
      const response = await POST(
        createRequest(JSON.stringify({ [field]: "client value" })),
        routeContext()
      );

      expect(response.status).toBe(400);
      await expect(response.json()).resolves.toEqual({
        error: "Closing an accounting period does not accept a request body.",
      });
      expect(createClientMock).not.toHaveBeenCalled();
    }
  );

  it("sanitizes lifecycle-trigger rejections", async () => {
    configureClient({
      closeError: {
        message:
          "enforce_accounting_period_lifecycle rejected pending journal closure",
      },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to close accounting period.",
    });
    expect(JSON.stringify(payload)).not.toContain(
      "enforce_accounting_period_lifecycle"
    );
  });

  it("sanitizes failures while checking pending journals", async () => {
    configureClient({
      journalError: { message: "private journal policy details" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify journals for the accounting period.",
    });
    expect(JSON.stringify(payload)).not.toContain("private journal policy");
  });
});
