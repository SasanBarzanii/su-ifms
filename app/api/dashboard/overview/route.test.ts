import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET } from "./route";

const { authorize, createClient, rpc, from } = vi.hoisted(() => ({
  authorize: vi.fn(), createClient: vi.fn(), rpc: vi.fn(), from: vi.fn(),
}));
vi.mock("@/src/lib/authorization", () => ({ getUserAuthorization: authorize }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient }));

const actor = "e8bf9490-3c09-4dd7-bb36-a1e243e7bcbb";
const allScopes = [
  "dashboard.view", "budget.view", "reports.view_budget", "reports.view", "accounting.view",
  "accounting.approve", "reports.view_accounting", "expenses.view", "expenses.approve", "expenses.approve_high",
];
const auth = (permissions: string[]) => authorize.mockResolvedValue({ userId: actor, permissions });
const request = (query = "year=2026&as_of=2026-10-31") => new Request("http://localhost/api/dashboard/overview?" + query);

function countQuery(count: number | null, error: object | null = null) {
  const query = {
    select: vi.fn(), eq: vi.fn(), neq: vi.fn(), or: vi.fn(),
    then: (resolve: (result: { count: number | null; error: object | null }) => void) => Promise.resolve({ count, error }).then(resolve),
  };
  query.select.mockReturnValue(query); query.eq.mockReturnValue(query);
  query.neq.mockReturnValue(query); query.or.mockReturnValue(query);
  return query;
}
const page = (rows: unknown[], version?: number) => ({ data: { rows, count: rows.length, version }, error: null });

describe("Executive overview", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    auth(allScopes);
    createClient.mockResolvedValue({ rpc, from });
    from.mockImplementation(() => countQuery(0));
    rpc.mockImplementation((name: string) => name === "get_approved_statement_page" ? page([], 1) : page([]));
  });

  it("denies unauthenticated users and dashboard users without access before touching data", async () => {
    authorize.mockResolvedValueOnce(null);
    expect((await GET(request())).status).toBe(401);
    auth(["accounting.view"]);
    expect((await GET(request())).status).toBe(403);
    expect(createClient).not.toHaveBeenCalled();
  });

  it("validates user-selected year and exact as-of day", async () => {
    for (const query of ["year=9999", "year=2026.1", "year=0000", "as_of=2026-02-30", "as_of=invalid"]) {
      expect((await GET(request(query))).status).toBe(400);
    }
    expect(createClient).not.toHaveBeenCalled();
  });

  it("never requests underlying data with dashboard permission alone", async () => {
    auth(["dashboard.view", "budget.view", "accounting.approve", "expenses.view", "expenses.approve"]);
    const response = await GET(request());
    expect(await response.json()).toEqual({
      budget: { state: "hidden" }, obligations: { state: "hidden" },
      approvals: { journals: { state: "hidden" }, expenses: { state: "hidden" } },
    });
    expect(response.headers.get("Cache-Control")).toMatch(/no-store/);
    expect(rpc).not.toHaveBeenCalled();
    expect(from).not.toHaveBeenCalled();
  });

  it("does not assume institutional year or an approved date while showing review counts", async () => {
    const response = await GET(request(""));
    expect(await response.json()).toEqual({
      budget: { state: "select_filter" }, obligations: { state: "select_filter" },
      approvals: { journals: { state: "ready", count: 0 }, expenses: { state: "ready", count: 0 } },
    });
    expect(rpc).not.toHaveBeenCalled();
  });

  it("sums exact decimals only within currency and excludes all row-level details", async () => {
    rpc.mockImplementation((name: string) => name === "get_approved_statement_page" ? page([
      { currency: "IQD", outstanding_amount: "100.24", category: "sensitive raw value" },
      { currency: "USD", outstanding_amount: "9.00" },
      { currency: "IQD", outstanding_amount: "0.01" },
    ], 4) : page([
      { currency: "USD", allocated: "20.05", spent: "11.01", organization: "sensitive raw value" },
      { currency: "IQD", allocated: "9007199254740993.22", spent: "20.10" },
      { currency: "IQD", allocated: "0.15", spent: "-0.09" },
    ]));
    const payload = await (await GET(request())).json();
    expect(payload.budget.totals).toEqual([
      { currency: "IQD", allocated: "9007199254740993.37", spent: "20.01" },
      { currency: "USD", allocated: "20.05", spent: "11.01" },
    ]);
    expect(payload.obligations).toEqual({ state: "ready", version: 4, totals: [
      { currency: "IQD", outstanding_amount: "100.25" }, { currency: "USD", outstanding_amount: "9.00" },
    ] });
    expect(JSON.stringify(payload)).not.toContain("sensitive raw value");
    expect(rpc).toHaveBeenCalledWith("get_operational_report_page", {
      p_number: 34, p_filters: { financial_year: "2026" }, p_limit: 100, p_offset: 0,
    });
    expect(rpc).toHaveBeenCalledWith("get_approved_statement_page", {
      n: 62, p_filters: { start_date: "2026-10-31", end_date: "2026-10-31" }, p_limit: 100, p_offset: 0, p_format: "view",
    });
  });

  it("does not infer zero from missing approval, failing source, or partial report rows", async () => {
    rpc.mockImplementation((name: string) => name === "get_approved_statement_page"
      ? { data: null, error: { code: "23514", message: "statement_approved_package_required" } }
      : { data: { count: 101, rows: [] }, error: null });
    const payload = await (await GET(request())).json();
    expect(payload.obligations).toEqual({ state: "not_approved" });
    expect(payload.budget).toEqual({ state: "use_report" });
    rpc.mockImplementation((name: string) => name === "get_approved_statement_page" ? page([], 2)
      : { data: { count: 2, rows: [] }, error: null });
    const inconsistent = await (await GET(request())).json();
    expect(inconsistent.budget).toEqual({ state: "unavailable" });
    expect(inconsistent.obligations).toEqual({ state: "ready", version: 2, totals: [] });
  });

  it("uses authenticated count-only queries and excludes the current maker or submitter", async () => {
    const journal = countQuery(3), expense = countQuery(8);
    from.mockImplementation((table: string) => table === "journal_entries" ? journal : expense);
    const payload = await (await GET(request())).json();
    expect(payload.approvals).toEqual({ journals: { state: "ready", count: 3 }, expenses: { state: "ready", count: 8 } });
    for (const client of [journal, expense]) {
      expect(client.select).toHaveBeenCalledWith("id", { count: "exact", head: true });
      expect(client.eq).toHaveBeenCalledWith("status", "submitted");
      expect(client.neq).toHaveBeenCalledWith("created_by", actor);
    }
    expect(expense.or).toHaveBeenCalledWith("submitted_by.is.null,submitted_by.neq." + actor);
    expect(journal.or).not.toHaveBeenCalled();
  });

  it("keeps independent source failures independent and honors source-level denial", async () => {
    const journal = countQuery(null, { code: "503" }), expense = countQuery(null, { code: "42501" });
    from.mockImplementation((table: string) => table === "journal_entries" ? journal : expense);
    rpc.mockImplementation((name: string) => {
      if (name === "get_operational_report_page") throw Error("network");
      return page([{ currency: "EUR", outstanding_amount: "1.00" }], 2);
    });
    const p = await (await GET(request())).json();
    expect(p.budget).toEqual({ state: "unavailable" });
    expect(p.obligations).toEqual({ state: "ready", totals: [{ currency: "EUR", outstanding_amount: "1.00" }], version: 2 });
    expect(p.approvals).toEqual({ journals: { state: "unavailable" }, expenses: { state: "hidden" } });
  });
});
