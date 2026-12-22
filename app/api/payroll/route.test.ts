import { beforeEach, describe, expect, it, vi } from "vitest";

const { authorize, createClient, rpc } = vi.hoisted(() => ({
  authorize: vi.fn(), createClient: vi.fn(), rpc: vi.fn(),
}));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: authorize }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient }));
import { GET, POST } from "./route";

const unit = "10000000-0000-4000-8000-000000000001";
const period = "10000000-0000-4000-8000-000000000002";
const commandId = "10000000-0000-4000-8000-000000000003";
const runId = "10000000-0000-4000-8000-000000000004";
const employee = "10000000-0000-4000-8000-000000000005";
const url = "https://example.test/api/payroll";
const post = (action: string, payload: Record<string, unknown>) => new Request(url, {
  method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ action, org_unit_id: unit, payload: { request_id: commandId, ...payload } }),
});

describe("payroll workspace API", () => {
  beforeEach(() => {
    vi.resetAllMocks();
    authorize.mockResolvedValue(true);
    createClient.mockResolvedValue({ rpc });
    rpc.mockResolvedValue({ data: { units: [] }, error: null });
  });

  it("reads only the selected scope with session permissions and prevents caching", async () => {
    const response = await GET(new Request(url + "?unit=" + unit + "&period=" + period));
    expect(authorize).toHaveBeenCalledWith("payroll", "view");
    expect(rpc).toHaveBeenCalledExactlyOnceWith("payroll_workspace", { p_org_unit_id: unit, p_period_id: period });
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    expect(await response.json()).toEqual({ units: [] });
  });

  it("rejects a period without its unit and denies unauthorized reads without calling the database", async () => {
    expect((await GET(new Request(url + "?period=" + period))).status).toBe(422);
    authorize.mockResolvedValue(false);
    expect((await GET(new Request(url))).status).toBe(403);
    expect(createClient).not.toHaveBeenCalled();
  });

  it("requires the exact independent approval capability before invoking the database", async () => {
    authorize.mockResolvedValue(false);
    const response = await POST(post("approve_run", { run_id: runId }));
    expect(authorize).toHaveBeenCalledExactlyOnceWith("payroll", "approve");
    expect(response.status).toBe(403);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("preserves exact decimal text and the client command ID for idempotent execution", async () => {
    const amount = "900719925474099.012345";
    const payload = { run_id: runId, employee_id: employee, component_code: "adjustment",
      amount, effective_on: "2026-11-08", reference: "isolated-fixture" };
    const response = await POST(post("add_input", payload));
    expect(response.status).toBe(200);
    expect(authorize).toHaveBeenCalledExactlyOnceWith("payroll", "prepare");
    expect(rpc).toHaveBeenCalledExactlyOnceWith("payroll_workflow", { p_org_unit_id: unit, p_action: "add_input", p_payload: { request_id: commandId, ...payload } });
  });

  it("rejects an ambiguous input containing both a fixed amount and quantity", async () => {
    const response = await POST(post("add_input", { run_id: runId, employee_id: employee, component_code: "adjustment",
      amount: "5", quantity: "1", effective_on: "2026-11-08", reference: "fixture" }));
    expect(response.status).toBe(422);
    expect(rpc).not.toHaveBeenCalled();
  });

  it("does not disclose unexpected database exception details", async () => {
    rpc.mockResolvedValue({ data: null, error: { code: "42501", message: "private employee evidence" } });
    const response = await GET(new Request(url + "?unit=" + unit));
    expect(response.status).toBe(403);
    expect(await response.json()).toEqual({ error: "payroll_forbidden" });
  });

  it("reports controlled domain errors and detects missing deployed RPCs", async () => {
    rpc.mockResolvedValue({ data: null, error: { code: "23514", message: "payroll_policy_missing" } });
    const response = await POST(post("calculate_run", { run_id: runId }));
    expect(await response.json()).toEqual({ error: "payroll_policy_missing" });
    rpc.mockResolvedValue({ data: null, error: { code: "PGRST202", message: "schema cache" } });
    expect((await GET(new Request(url))).status).toBe(503);
  });

  it("rejects outside-workflow or empty request bodies before scope lookup", async () => {
    expect((await POST(post("invalid-command", { run_id: runId }))).status).toBe(422);
    const response = await POST(new Request(url, { method: "POST", body: "{}" }));
    expect(response.status).toBe(422);
    expect(rpc).not.toHaveBeenCalled();
  });
});
