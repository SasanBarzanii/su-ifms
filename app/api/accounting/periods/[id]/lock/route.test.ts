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
    `http://localhost/api/accounting/periods/${periodId}/lock`,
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
    `http://localhost/api/accounting/periods/${periodId}/lock`,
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
  period = { id: periodId, status: "closed" },
  periodError = null,
  lockedPeriod = { id: periodId },
  lockError = null,
}: {
  period?: { id: string; status: string } | null;
  periodError?: unknown;
  lockedPeriod?: { id: string } | null;
  lockError?: unknown;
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

  const lockQuery = {
    eq: vi.fn(),
    select: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: lockedPeriod,
      error: lockError,
    }),
  };
  lockQuery.eq.mockReturnValue(lockQuery);
  lockQuery.select.mockReturnValue(lockQuery);

  const periodTable = {
    select: vi.fn().mockReturnValue(periodLookup),
    update: vi.fn().mockReturnValue(lockQuery),
  };
  const from = vi.fn(() => periodTable);
  createClientMock.mockResolvedValue({ from });

  return { from, lockQuery, periodLookup, periodTable };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Lock accounting period API", () => {
  it("locks a closed period by updating only its status", async () => {
    const { from, lockQuery, periodLookup, periodTable } = configureClient();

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
    expect(from).toHaveBeenCalledWith("accounting_periods");
    expect(periodTable.select).toHaveBeenCalledWith("id, status");
    expect(periodLookup.eq).toHaveBeenCalledWith("id", periodId);
    expect(periodTable.update).toHaveBeenCalledWith({ status: "locked" });
    expect(lockQuery.eq).toHaveBeenNthCalledWith(1, "id", periodId);
    expect(lockQuery.eq).toHaveBeenNthCalledWith(2, "status", "closed");
    expect(lockQuery.select).toHaveBeenCalledWith("id");
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      message: "Accounting period locked.",
    });
  });

  it("accepts an empty but non-null request stream", async () => {
    configureClient();

    const response = await POST(createEmptyBodyRequest(), routeContext());

    expect(response.status).toBe(200);
  });

  it("denies users without accounting.close_period before database access", async () => {
    requirePermissionMock.mockImplementation(
      async (module: string, action: string) =>
        module === "accounting" && action === "view"
    );

    const response = await POST(createRequest(), routeContext());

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
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns not found for a valid but nonexistent period ID", async () => {
    const { from } = configureClient({ period: null });

    const response = await POST(createRequest(), routeContext());

    expect(response.status).toBe(404);
    expect(from).toHaveBeenCalledTimes(1);
  });

  it.each(["open", "locked"])(
    "rejects a period whose status is %s",
    async (status) => {
      const { from, periodTable } = configureClient({
        period: { id: periodId, status },
      });

      const response = await POST(createRequest(), routeContext());

      expect(response.status).toBe(409);
      await expect(response.json()).resolves.toEqual({
        error: "Only closed accounting periods can be locked.",
      });
      expect(from).toHaveBeenCalledTimes(1);
      expect(periodTable.update).not.toHaveBeenCalled();
    }
  );

  it.each(["status", "closed_by", "closed_at", "period_name", "updated_at"])(
    "rejects client-supplied %s without database access",
    async (field) => {
      const response = await POST(
        createRequest(JSON.stringify({ [field]: "client value" })),
        routeContext()
      );

      expect(response.status).toBe(400);
      await expect(response.json()).resolves.toEqual({
        error: "Locking an accounting period does not accept a request body.",
      });
      expect(createClientMock).not.toHaveBeenCalled();
    }
  );

  it("sanitizes lifecycle-trigger rejections", async () => {
    configureClient({
      lockError: {
        message: "private enforce_accounting_period_lifecycle details",
      },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({ error: "Unable to lock accounting period." });
    expect(JSON.stringify(payload)).not.toContain(
      "enforce_accounting_period_lifecycle"
    );
  });

  it("sanitizes failures while checking the period", async () => {
    configureClient({
      periodError: { message: "private database policy detail" },
    });

    const response = await POST(createRequest(), routeContext());
    const payload = await response.json();

    expect(response.status).toBe(500);
    expect(payload).toEqual({
      error: "Unable to verify the accounting period.",
    });
    expect(JSON.stringify(payload)).not.toContain("private database policy");
  });
});
