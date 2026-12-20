import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, PATCH, POST } from "./route";

const id = "11111111-1111-4111-8111-111111111111";
const valid = {
  asset_tag: "SU-IT-0001", asset_name: "Computer", category: "IT equipment",
  description: "Office computer", serial_number: "SN-1",
  acquisition_date: "2026-01-01", depreciation_start_date: "2026-02-01",
  acquisition_cost: "1500.00", residual_value: "100.00", useful_life_months: 60, supporting_document_reference:"DOC-100",
  currency_code: "EUR", location: "Main building", custodian_name: "IT Store", supporting_document_reference:"DOC-100",
};
const req = (method: string, body?: unknown, url = "http://localhost/api/assets") => new Request(url, {
  method, headers: { "content-type": "application/json" }, body: body === undefined ? undefined : JSON.stringify(body),
});

beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });

describe("Fixed assets API", () => {
  it("requires assets.view and uses the database depreciation register", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [], error: null });
    createClientMock.mockResolvedValue({ rpc });
    const response = await GET(req("GET"));
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("list_fixed_asset_register", { p_as_of_date: expect.any(String) });
    requirePermissionMock.mockResolvedValue(false);
    expect((await GET(req("GET"))).status).toBe(403);
  });

  it("creates exact cost and residual strings without floating point conversion", async () => {
    const insert = vi.fn().mockResolvedValue({ error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({ insert }) });
    const response = await POST(req("POST", valid));
    expect(response.status).toBe(201);
    expect(insert).toHaveBeenCalledWith(expect.objectContaining({
      acquisition_cost: "1500.00", residual_value: "100.00", useful_life_months: 60,
    }));
  });

  it("rejects inconsistent dates, cost/residual, and invalid precision", async () => {
    for (const body of [
      { ...valid, depreciation_start_date: "2025-12-01" },
      { ...valid, residual_value: "1501.00" },
      { ...valid, acquisition_cost: "1.001" },
      { ...valid, useful_life_months: 0 },
      { ...valid, acquisition_date: "2026-02-30" },
    ]) expect((await POST(req("POST", body))).status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("updates only descriptive fields and handles missing records", async () => {
    const maybeSingle = vi.fn().mockResolvedValue({ data: { id }, error: null });
    const select = vi.fn().mockReturnValue({ maybeSingle });
    const eqStatus = vi.fn().mockReturnValue({ select });
    const eqId = vi.fn().mockReturnValue({ eq: eqStatus });
    const update = vi.fn().mockReturnValue({ eq: eqId });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue({ update }) });
    const body = { id, asset_name: "Updated computer", category: "IT", description: null, serial_number: null, location: null, custodian_name: null };
    expect((await PATCH(req("PATCH", body))).status).toBe(200);
    expect(update).toHaveBeenCalledWith(expect.objectContaining({ asset_name: "Updated computer" }));
    maybeSingle.mockResolvedValueOnce({ data: null, error: null });
    expect((await PATCH(req("PATCH", body))).status).toBe(404);
  });
});
