import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock, fromMock, parentQuery } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
  rpcMock: vi.fn(),
  fromMock: vi.fn(),
  parentQuery: { select: vi.fn(), in: vi.fn() },
}));

vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET } from "./route";

const accountId = "11111111-1111-4111-8111-111111111111";
const parentId = "22222222-2222-4222-8222-222222222222";

function summary() {
  return {
    scope: "posted_journal_lines",
    opening_balance: null,
    opening_balance_available: false,
    opening_balance_note: "Unavailable.",
    debit_total: "10.25",
    credit_total: "10.25",
    transaction_count: 1,
    accounts: [{
      id: accountId,
      account_code: "1000",
      account_name: "Cash",
      account_name_ku: null,
      account_name_ar: null,
      account_type: "asset",
      normal_balance: "debit",
      parent_id: parentId,
      debit_total: "10.25",
      credit_total: "0.00",
      parent_account: null,
      transactions: [],
    }],
  };
}

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
  rpcMock.mockResolvedValue({ data: summary(), error: null });
  parentQuery.select.mockReturnValue(parentQuery);
  parentQuery.in.mockResolvedValue({ data: [{
    id: parentId,
    account_code: "1100",
    account_name: "Current Assets",
    account_name_ku: null,
    account_name_ar: null,
  }], error: null });
  fromMock.mockReturnValue(parentQuery);
  createClientMock.mockResolvedValue({ rpc: rpcMock, from: fromMock });
});

describe("bounded General Ledger API", () => {
  it("denies users without accounting.view before creating a database client", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET(new Request("http://localhost/api/accounting/general-ledger"));
    expect(response.status).toBe(403);
    expect(await response.json()).toMatchObject({ code: "ledger_forbidden" });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns exact database aggregates and enriches parent-account context", async () => {
    const response = await GET(new Request("http://localhost/api/accounting/general-ledger?start_date=2026-03-01&end_date=2026-03-31"));
    const payload = await response.json();
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("get_general_ledger_summary", {
      p_start_date: "2026-03-01",
      p_end_date: "2026-03-31",
    });
    expect(payload.ledger.debit_total).toBe("10.25");
    expect(payload.ledger.accounts[0].transactions).toEqual([]);
    expect(payload.ledger.accounts[0].parent_account).toMatchObject({ id: parentId, account_code: "1100" });
  });

  it("returns a bounded deterministic account page and a has-more indicator", async () => {
    rpcMock.mockResolvedValue({ data: [
      { line_id: "line-1", date: "2026-03-01", journal_entry_id: "je-1", journal_number: "JE-1", journal_description: "First", reference_number: null, line_description: null, debit: "1.00", credit: "0.00" },
      { line_id: "line-2", date: "2026-03-02", journal_entry_id: "je-2", journal_number: "JE-2", journal_description: "Second", reference_number: "R-2", line_description: "line", debit: "2.00", credit: "0.00" },
      { line_id: "line-3", date: "2026-03-03", journal_entry_id: "je-3", journal_number: "JE-3", journal_description: "Third", reference_number: null, line_description: null, debit: "3.00", credit: "0.00" },
    ], error: null });
    const response = await GET(new Request(`http://localhost/api/accounting/general-ledger?account_id=${accountId}&page=2&page_size=2`));
    const payload = await response.json();
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("get_general_ledger_activity_page", {
      p_account_id: accountId,
      p_start_date: null,
      p_end_date: null,
      p_limit: 3,
      p_offset: 2,
    });
    expect(payload.activity).toMatchObject({ account_id: accountId, page: 2, page_size: 2, has_more: true });
    expect(payload.activity.transactions).toHaveLength(2);
    expect(payload.activity.transactions[1].debit).toBe("2.00");
  });

  it.each([
    "page=0", "page=1.5", "page=10001", "page_size=0", "page_size=101",
    "account_id=not-a-uuid",
  ])("rejects invalid bounded-query input (%s) before database access", async (query) => {
    const response = await GET(new Request(`http://localhost/api/accounting/general-ledger?${query}`));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it.each([
    ["start_date=bad", "ledger_invalid_start"],
    ["end_date=bad", "ledger_invalid_end"],
    ["start_date=2026-12-31&end_date=2026-12-01", "ledger_invalid_order"],
    ["page=0", "ledger_invalid_pagination"],
    ["account_id=bad", "ledger_invalid_account"],
  ])("returns a stable localization key (%s)", async (query, code) => {
    const response = await GET(new Request("http://localhost/api/accounting/general-ledger?" + query));
    expect(response.status).toBe(400);
    expect(await response.json()).toMatchObject({ code });
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("returns a sanitized error when the summary RPC fails", async () => {
    rpcMock.mockResolvedValue({ data: null, error: { message: "private sql detail" } });
    const response = await GET(new Request("http://localhost/api/accounting/general-ledger"));
    const payload = await response.json();
    expect(response.status).toBe(500);
    expect(payload.error).not.toContain("private sql detail");
  });

  it("rejects invalid dates before querying the database", async () => {
    const response = await GET(new Request("http://localhost/api/accounting/general-ledger?start_date=2026-02-30"));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });
});
