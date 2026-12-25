import { beforeEach, describe, expect, it, vi } from "vitest";

const { authorize, createClient, rpc } = vi.hoisted(() => ({
  authorize: vi.fn(), createClient: vi.fn(), rpc: vi.fn(),
}));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: authorize }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient }));
import { GET } from "./route";

const unit = "10000000-0000-4000-8000-000000000001";
const period = "10000000-0000-4000-8000-000000000002";
const run = "10000000-0000-4000-8000-000000000003";
const otherRun = "10000000-0000-4000-8000-000000000004";
const employee = "10000000-0000-4000-8000-000000000005";
const otherEmployee = "10000000-0000-4000-8000-000000000006";
const result = {
  run_id: run, employee_id: employee, employee_name: "=Employee <Payroll>", employee_number: "SYNTHETIC-1",
  gross_pay: "900719925474099.01", deductions: "0.01", net_pay: "900719925474099.00", employer_contributions: "0.00",
  lines: [{ component_code: "BASE", amount: "900719925474099.01", component_kind: "earning" }],
};
function workspace(status: string) {
  return {
    units: [{ id: unit, name: "Synthetic business unit" }],
    periods: [{ id: period, name: "Synthetic payroll", starts_on: "2026-11-01", ends_on: "2026-11-30" }],
    runs: [{ id: run, period_id: period, status, currency_code: "ZZA", kind: "corrective", replaces_run_id: otherRun }],
    results: [result, { ...result, run_id: otherRun, employee_id: otherEmployee, employee_name: "Not in selected run" }],
  };
}
const req = (format: string, who = "") => new Request(
  "https://example.test/api/payroll/export?unit=" + unit + "&period=" + period + "&run=" + run + "&format=" + format + "&lang=KU" + (who ? "&employee=" + who : ""));

describe("payroll reports", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    createClient.mockResolvedValue({ rpc });
    authorize.mockResolvedValue(true);
    rpc.mockResolvedValue({ data: workspace("finalized"), error: null });
  });
  it("requires independent export permission before any data retrieval", async () => {
    authorize.mockImplementation((_, action) => Promise.resolve(action === "view"));
    const response = await GET(req("csv"));
    expect(response.status).toBe(403);
    expect(authorize).toHaveBeenCalledWith("payroll", "export");
    expect(rpc).not.toHaveBeenCalled();
  });

  it("does not export calculated drafts", async () => {
    rpc.mockResolvedValue({ data: workspace("calculated"), error: null });
    const response = await GET(req("csv"));
    expect(response.status).toBe(422);
    expect(await response.json()).toEqual({ error: "payroll_export_not_final" });
  });

  it("exports the selected finalized run only, neutralizes spreadsheet formulas and preserves exact text", async () => {
    const response = await GET(req("csv"));
    expect(rpc).toHaveBeenCalledExactlyOnceWith("payroll_export_document", { p_org_unit_id: unit, p_period_id: period, p_run_id: run, p_format: "csv", p_employee_id: null });
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toContain("text/csv");
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    const body = await response.text();
    expect(body).toContain('"\'=Employee <Payroll>"');
    expect(body).toContain('"900719925474099.01"');
    expect(body).not.toContain("Not in selected run");
  });

  it("fails closed when the audited export RPC cannot authorize or complete the audit", async () => {
    rpc.mockResolvedValue({ data: null, error: { code: "42501", message: "payroll_forbidden" } });
    expect((await GET(req("csv"))).status).toBe(403);
    rpc.mockResolvedValue({ data: null, error: { code: "XX000" } });
    expect((await GET(req("print", employee))).status).toBe(500);
    expect(rpc).toHaveBeenLastCalledWith("payroll_export_document", {
      p_org_unit_id: unit, p_period_id: period, p_run_id: run, p_format: "print", p_employee_id: employee,
    });
  });

  it("includes period, run, historical status and lineage in CSV", async () => {
    rpc.mockResolvedValue({ data: workspace("reversed"), error: null });
    const response = await GET(req("csv"));
    expect(response.status).toBe(200);
    const body = await response.text();
    expect(body).toContain(`"${run}","Synthetic payroll","2026-11-01","2026-11-30","reversed","corrective","${otherRun}"`);
  });

  it("generates a localized RTL, escaped, non-cacheable payslip for the selected employee", async () => {
    const response = await GET(req("print", employee));
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Security-Policy")).toContain("default-src 'none'");
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    const body = await response.text();
    expect(body).toContain('lang="ckb" dir="rtl"');
    expect(body).toContain("=Employee &lt;Payroll&gt;");
    expect(body).toContain("پسوولەی مووچە");
    expect(body).toContain("/brand/soran-university.png");
    expect(body).toContain("/brand/saen.png");
    expect(body).toContain("<bdi>SYNTHETIC-1</bdi>");
    expect(body).toContain("<bdi>900719925474099.01</bdi>");
    expect(body).toContain("BASE</bdi></td><td>داهات</td>");
    expect(body).toContain(otherRun);
    expect(body).not.toContain("Not in selected run");
  });

  it("cannot print another run’s employee or omit the required employee selection", async () => {
    expect((await GET(req("print", otherEmployee))).status).toBe(404);
    expect((await GET(req("print"))).status).toBe(422);
  });
});
