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

const journalId = "00000000-0000-4000-8000-000000000001";
const lineId = "00000000-0000-4000-8000-000000000002";
const unrelatedLineId = "00000000-0000-4000-8000-000000000003";
const unrelatedJournalId = "00000000-0000-4000-8000-000000000004";

type AuditFixture = {
  action: string;
  module: string;
  table_name: string;
  record_id: string;
  description: string | null;
  created_at: string;
  user_id?: string;
  old_values?: unknown;
  new_values?: unknown;
  ip_address?: string;
};

function createRequest(id = journalId) {
  return new Request(
    `http://localhost/api/accounting/journal-entries/${id}/audit-history`
  );
}

function routeContext(id = journalId) {
  return { params: Promise.resolve({ id }) };
}

function createAuditQuery(rows: AuditFixture[], error: unknown = null) {
  const equals: Array<[string, string]> = [];
  const included: Array<[string, string[]]> = [];
  let orderBy = "";

  const query = {
    select: vi.fn(),
    eq: vi.fn((column: string, value: string) => {
      equals.push([column, value]);
      return query;
    }),
    in: vi.fn((column: string, values: string[]) => {
      included.push([column, values]);
      return query;
    }),
    order: vi.fn((column: string) => {
      orderBy = column;
      return query;
    }),
    limit: vi.fn(async (limit: number) => {
      if (error) return { data: null, error };

      const filtered = rows.filter(
        (row) =>
          equals.every(([column, value]) => row[column as keyof AuditFixture] === value) &&
          included.every(([column, values]) =>
            values.includes(String(row[column as keyof AuditFixture]))
          )
      );

      if (orderBy) {
        filtered.sort((left, right) =>
          String(right[orderBy as keyof AuditFixture]).localeCompare(
            String(left[orderBy as keyof AuditFixture])
          )
        );
      }

      return { data: filtered.slice(0, limit), error: null };
    }),
  };
  query.select.mockReturnValue(query);

  return { query, equals, included };
}

function configureClient({
  entry = { id: journalId, journal_entry_lines: [{ id: lineId }] },
  entryError = null,
  auditRecords = [],
  auditError = null,
}: {
  entry?: { id: string; journal_entry_lines: Array<{ id: string }> } | null;
  entryError?: unknown;
  auditRecords?: AuditFixture[];
  auditError?: unknown;
} = {}) {
  const entryQuery = {
    select: vi.fn(),
    eq: vi.fn(),
    maybeSingle: vi.fn().mockResolvedValue({
      data: entry,
      error: entryError,
    }),
  };
  entryQuery.select.mockReturnValue(entryQuery);
  entryQuery.eq.mockReturnValue(entryQuery);

  const headerAudit = createAuditQuery(auditRecords, auditError);
  const lineAudit = createAuditQuery(auditRecords, auditError);
  const auditQueries = [headerAudit, lineAudit];
  const from = vi.fn((table: string) => {
    if (table === "journal_entries") return entryQuery;
    return auditQueries.shift()?.query;
  });
  createClientMock.mockResolvedValue({ from });

  return { entryQuery, from, headerAudit, lineAudit };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Journal entry audit history API", () => {
  it("retrieves only header and related line audit records for authorized users", async () => {
    const auditRecords: AuditFixture[] = [
      {
        action: "INSERT",
        module: "accounting",
        table_name: "journal_entries",
        record_id: journalId,
        description: "Journal entry created",
        created_at: "2026-12-05T13:00:00Z",
        user_id: "private-user-id",
        old_values: { private: "old" },
        new_values: { private: "new" },
        ip_address: "192.0.2.1",
      },
      {
        action: "INSERT",
        module: "accounting",
        table_name: "journal_entry_lines",
        record_id: lineId,
        description: "Journal line created",
        created_at: "2026-12-05T13:01:00Z",
      },
      {
        action: "UPDATE",
        module: "accounting",
        table_name: "journal_entries",
        record_id: journalId,
        description: "Journal entry submitted",
        created_at: "2026-12-05T13:01:30Z",
      },
      {
        action: "UPDATE",
        module: "accounting",
        table_name: "journal_entry_lines",
        record_id: unrelatedLineId,
        description: "Unrelated journal line",
        created_at: "2026-12-05T13:02:00Z",
      },
      {
        action: "INSERT",
        module: "accounting",
        table_name: "journal_entries",
        record_id: unrelatedJournalId,
        description: "Unrelated journal",
        created_at: "2026-12-05T13:03:00Z",
      },
      {
        action: "UPDATE",
        module: "accounting",
        table_name: "accounting_periods",
        record_id: journalId,
        description: "Unrelated accounting period",
        created_at: "2026-12-05T13:04:00Z",
      },
      {
        action: "UPDATE",
        module: "other",
        table_name: "journal_entry_lines",
        record_id: lineId,
        description: "Unrelated module",
        created_at: "2026-12-05T13:05:00Z",
      },
    ];
    const { from, headerAudit, lineAudit } = configureClient({ auditRecords });

    const response = await GET(createRequest(), routeContext());
    const payload = await response.json();

    expect(requirePermissionMock).toHaveBeenNthCalledWith(
      1,
      "accounting",
      "view"
    );
    expect(requirePermissionMock).toHaveBeenNthCalledWith(2, "audit", "view");
    expect(from).toHaveBeenNthCalledWith(1, "journal_entries");
    expect(from).toHaveBeenNthCalledWith(2, "audit_logs");
    expect(from).toHaveBeenNthCalledWith(3, "audit_logs");
    expect(headerAudit.query.select).toHaveBeenCalledWith(
      "action, table_name, record_id, description, created_at"
    );
    expect(headerAudit.equals).toEqual([
      ["module", "accounting"],
      ["table_name", "journal_entries"],
      ["record_id", journalId],
    ]);
    expect(lineAudit.equals).toEqual([
      ["module", "accounting"],
      ["table_name", "journal_entry_lines"],
    ]);
    expect(lineAudit.included).toEqual([["record_id", [lineId]]]);
    expect(payload).toEqual({
      success: true,
      audit_history: [
        {
          action: "UPDATE",
          table_name: "journal_entries",
          record_id: journalId,
          description: "Journal entry submitted",
          created_at: "2026-12-05T13:01:30Z",
        },
        {
          action: "INSERT",
          table_name: "journal_entry_lines",
          record_id: lineId,
          description: "Journal line created",
          created_at: "2026-12-05T13:01:00Z",
        },
        {
          action: "INSERT",
          table_name: "journal_entries",
          record_id: journalId,
          description: "Journal entry created",
          created_at: "2026-12-05T13:00:00Z",
        },
      ],
      audit_history_available: true,
    });
  });

  it("does not query audit records without audit.view", async () => {
    requirePermissionMock.mockImplementation(
      async (module: string, action: string) =>
        module === "accounting" && action === "view"
    );

    const response = await GET(createRequest(), routeContext());

    expect(requirePermissionMock).toHaveBeenNthCalledWith(2, "audit", "view");
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      audit_history: null,
      audit_history_available: false,
    });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns empty history when the selected journal has no audit records", async () => {
    configureClient({ auditRecords: [] });

    const response = await GET(createRequest(), routeContext());

    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      success: true,
      audit_history: [],
      audit_history_available: true,
    });
  });

  it("returns no audit records for a nonexistent journal", async () => {
    configureClient({ entry: null });

    const response = await GET(createRequest(), routeContext());

    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({
      error: "Journal entry not found.",
    });
  });

  it("sanitizes journal and audit query failures", async () => {
    configureClient({
      entryError: { message: "private journal policy details" },
    });

    const entryResponse = await GET(createRequest(), routeContext());
    const entryPayload = await entryResponse.json();

    expect(entryResponse.status).toBe(500);
    expect(entryPayload).toEqual({
      error: "Unable to retrieve journal audit history.",
    });
    expect(JSON.stringify(entryPayload)).not.toContain("private");

    configureClient({
      auditRecords: [],
      auditError: { message: "private audit policy details" },
    });

    const auditResponse = await GET(createRequest(), routeContext());
    const auditPayload = await auditResponse.json();

    expect(auditResponse.status).toBe(500);
    expect(auditPayload).toEqual({
      error: "Unable to retrieve journal audit history.",
    });
    expect(JSON.stringify(auditPayload)).not.toContain("private");
  });

  it("returns only the approved presentation fields", async () => {
    configureClient({
      auditRecords: [
        {
          action: "INSERT",
          module: "accounting",
          table_name: "journal_entries",
          record_id: journalId,
          description: "Journal entry created",
          created_at: "2026-12-05T13:00:00Z",
          user_id: "private-user-id",
          old_values: { sensitive: "old" },
          new_values: { sensitive: "new" },
          ip_address: "192.0.2.1",
        },
      ],
    });

    const response = await GET(createRequest(), routeContext());
    const payload = await response.json();
    const record = payload.audit_history[0];

    expect(Object.keys(record).sort()).toEqual(
      ["action", "table_name", "record_id", "description", "created_at"].sort()
    );
    expect(JSON.stringify(payload)).not.toContain("private-user-id");
    expect(JSON.stringify(payload)).not.toContain("sensitive");
    expect(JSON.stringify(payload)).not.toContain("192.0.2.1");
  });
});
