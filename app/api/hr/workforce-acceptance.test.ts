import { beforeEach, describe, expect, it, vi } from "vitest";

const { rpc, from, insert, permission, client } = vi.hoisted(() => ({
  rpc: vi.fn(), from: vi.fn(), insert: vi.fn(), permission: vi.fn(), client: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: client }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: permission }));

import { GET as getPicker } from "./employee-picker/route";
import { GET as getPolicies } from "./policy-options/route";
import { POST as accrue } from "./leave-accrual-batches/route";
import { POST as carryForward } from "./leave-carry-forward-batches/route";
import { POST as adjust } from "./leave-balance-adjustments/route";
import { GET as attendanceRegister } from "../attendance/records/route";

const id = "22222222-2222-4222-8222-222222222222";
const date = "2026-09-01";
const end = "2026-09-30";
const root = "https://su-ifms.example.invalid/api/";
function request(path: string, body?: unknown) {
  return new Request(root + path, body === undefined ? {} : { method: "POST", body: JSON.stringify(body) });
}

beforeEach(() => {
  vi.resetAllMocks();
  permission.mockResolvedValue(true);
  rpc.mockResolvedValue({ data: id, error: null });
  insert.mockReturnValue({ select: () => ({ single: async () => ({ data: { id }, error: null }) }) });
  from.mockReturnValue({ insert });
  client.mockResolvedValue({ rpc, from, auth: { getUser: async () => ({ data: { user: { id } } }) } });
});

describe("HR date validation and bounded workforce history", () => {
  it("loads HR institutional settings for a valid ISO date", async () => {
    expect((await getPolicies(request("hr/policy-options?date=" + date))).status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("hr_policy_options", { p_on_date: date });
  });
  it.each([[accrue, "hr_leave_accrual_batch_create"], [carryForward, "hr_leave_carry_forward_batch_create"]] as const)(
    "passes real period dates to the approved leave workflow", async (handler, operation) => {
      const body = { leave_type: "synthetic", measurement_unit: "synthetic-day", period_start: date, period_end: end };
      expect((await handler(request("hr/test", body))).status).toBe(201);
      expect(rpc).toHaveBeenCalledWith(operation, expect.objectContaining({ p_period_start: date, p_period_end: end }));
      rpc.mockClear();
      expect((await handler(request("hr/test", { ...body, period_end: "2026-09-31" }))).status).toBe(400);
      expect(rpc).not.toHaveBeenCalled();
    },
  );
  it("passes a valid effective date to leave-balance adjustments and rejects nonexistent dates", async () => {
    const body = { employee_id: id, leave_type: "synthetic", measurement_unit: "synthetic-day",
      adjustment_type: "manual_credit", reason: "Synthetic test credit", units: 1.25 };
    expect((await adjust(request("hr/leave-balance-adjustments", { ...body, effective_date: date }))).status).toBe(201);
    expect(insert).toHaveBeenCalledWith(expect.objectContaining({ effective_date: date, units: 1.25 }));
    insert.mockClear();
    expect((await adjust(request("hr/leave-balance-adjustments", { ...body, effective_date: "2026-02-29" }))).status).toBe(400);
    expect(insert).not.toHaveBeenCalled();
  });
  it("uses a scoped, bounded employee picker rather than downloading an entire directory", async () => {
    rpc.mockResolvedValue({ data: { employees: [], has_more: true, selected: null }, error: null });
    const response = await getPicker(request("hr/employee-picker?q=SYN&page=32&date=" + date + "&unseparated=1&selected=" + id));
    expect(response.status).toBe(200);
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    expect(rpc).toHaveBeenCalledWith("workforce_employee_picker", {
      p_search: "SYN", p_offset: 1240, p_limit: 40, p_on_date: date, p_exclude_separated: true,
      p_include_archived: false, p_selected: id,
    });
  });
  it("rejects unscoped employee picker calls before accessing data", async () => {
    permission.mockResolvedValue(false);
    expect((await getPicker(request("hr/employee-picker"))).status).toBe(403);
    expect(rpc).not.toHaveBeenCalled();
  });
  it("requests attendance decisions for the authoritative register page without independently capping them", async () => {
    rpc.mockResolvedValue({ data: { records: [{ id, status: "approved" }], has_more: true }, error: null });
    const result = await attendanceRegister(request("attendance/records?page=4&date=" + date + "&employee=" + id));
    expect(result.status).toBe(200);
    expect(await result.json()).toMatchObject({ records: [{ id, status: "approved" }], has_more: true });
    expect(rpc).toHaveBeenCalledWith("attendance_daily_register_page", { p_offset: 150, p_limit: 50, p_employee: id, p_on: date });
    expect(from).not.toHaveBeenCalled();
  });
});
