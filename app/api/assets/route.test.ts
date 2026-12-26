import { beforeEach, describe, expect, it, vi } from "vitest";
import { createClient } from "@supabase/supabase-js";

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
  acquisition_cost: "1500.00", residual_value: "100.00", useful_life_months: 60,
  currency_code: "EUR", location: "Main building", custodian_name: "IT Store", supporting_document_reference:"DOC-100",
};
const req = (method: string, body?: unknown, url = "http://localhost/api/assets") => new Request(url, {
  method, headers: { "content-type": "application/json" }, body: body === undefined ? undefined : JSON.stringify(body),
});

beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });

describe("Fixed assets API", () => {
  it("requires assets.view and uses the database depreciation register", async () => {
    const range = vi.fn().mockResolvedValue({ data: [], error: null, count: 0 });
    const order = vi.fn().mockReturnValue({ order: vi.fn().mockReturnValue({ range }) });
    const rpc = vi.fn().mockReturnValue({ order });
    createClientMock.mockResolvedValue({ rpc });
    const response = await GET(req("GET"));
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("list_fixed_asset_register", { p_as_of_date: expect.any(String) }, {count:"exact"});
    expect(range).toHaveBeenCalledWith(0,49);
    expect((await response.json()).pagination).toEqual({page:1,page_size:50,total:0,has_more:false});
    requirePermissionMock.mockResolvedValue(false);
    expect((await GET(req("GET"))).status).toBe(403);
  });

  it("fetches the page beyond the 1,000-row API limit with exact count and stable ordering", async () => {
    // Real Supabase JS filter builder; only the PostgREST transport is synthetic.
    const http = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = new URL(String(input));
      expect(url.pathname).toBe("/rest/v1/rpc/list_fixed_asset_register");
      expect(url.searchParams.get("order")).toBe("asset_tag.asc,id.asc");
      expect(url.searchParams.get("offset")).toBe("1000");
      expect(url.searchParams.get("limit")).toBe("50");
      expect(url.searchParams.get("or")).toBe('(asset_tag.imatch."***=TEST",asset_name.imatch."***=TEST")');
      expect(new Headers(init?.headers).get("prefer")).toContain("count=exact");
      expect(JSON.parse(String(init?.body))).toEqual({p_as_of_date:"2026-02-28"});
      return new Response(JSON.stringify([{id:"asset-1001",asset_tag:"TEST-1001",net_book_value:"123.45"}]), {
        status: 206, headers:{"content-type":"application/json","content-range":"1000-1000/1001"},
      });
    });
    const client = createClient("https://synthetic.example.invalid", "synthetic-public-key", {global:{fetch:http},auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
    createClientMock.mockResolvedValue(client);
    const result = await GET(req("GET",undefined,"http://localhost/api/assets?as_of_date=2026-02-28&page=21&q=TEST"));
    expect(result.status).toBe(200);
    expect(await result.json()).toEqual({success:true,as_of_date:"2026-02-28",assets:[{id:"asset-1001",asset_tag:"TEST-1001",net_book_value:"123.45"}],pagination:{page:21,page_size:50,total:1001,has_more:false}});
    expect(http).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["LAB_0042", "LAB_0042"],
    ["lab", "lab"],
    ["LAB%0042*", "LAB%0042*"],
    ["LAB (Room 2),.:", "LAB (Room 2),.:"],
    ['LAB"\\0042', 'LAB\\"\\\\0042'],
    ["  ئاری  ٠٤٢  ", "ئاری  ٠٤٢"],
    ["🧪".repeat(50), "🧪".repeat(50)],
    ["a".repeat(199)+"z", "a".repeat(199)+"z"],
  ])("preserves the literal asset tag/name search %s in the serialized PostgREST filter", async (term, escapedTerm) => {
    const http = vi.fn(async (input: RequestInfo | URL) => {
      const url = new URL(String(input));
      expect(url.searchParams.get("or")).toBe(`(asset_tag.imatch."***=${escapedTerm}",asset_name.imatch."***=${escapedTerm}")`);
      expect(url.searchParams.get("offset")).toBe("0");
      expect(url.searchParams.get("limit")).toBe("50");
      return new Response(JSON.stringify([{id:"asset-matching",asset_tag:term.trim()}]), {
        status: 200, headers:{"content-type":"application/json","content-range":"0-0/1"},
      });
    });
    const client = createClient("https://synthetic.example.invalid", "synthetic-public-key", {global:{fetch:http},auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
    createClientMock.mockResolvedValue(client);
    const params = new URLSearchParams({as_of_date:"2026-02-28", q:term});
    const result = await GET(req("GET",undefined,`http://localhost/api/assets?${params}`));
    expect(result.status).toBe(200);
    expect((await result.json()).assets).toEqual([{id:"asset-matching",asset_tag:term.trim()}]);
    expect(http).toHaveBeenCalledTimes(1);
  });

  it("treats a blank search as unfiltered and rejects an invalid null byte", async () => {
    const http = vi.fn(async (input: RequestInfo | URL) => {
      expect(new URL(String(input)).searchParams.has("or")).toBe(false);
      return new Response("[]", {status:200, headers:{"content-type":"application/json","content-range":"*/0"}});
    });
    const client = createClient("https://synthetic.example.invalid", "synthetic-public-key", {global:{fetch:http},auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
    createClientMock.mockResolvedValue(client);
    expect((await GET(req("GET",undefined,"http://localhost/api/assets?q=%20%20"))).status).toBe(200);
    expect((await GET(req("GET",undefined,"http://localhost/api/assets?q=LAB%000042"))).status).toBe(400);
    expect((await GET(req("GET",undefined,"http://localhost/api/assets?q="+"a".repeat(201)))).status).toBe(400);
    expect(http).toHaveBeenCalledTimes(1);
  });

  it("rejects invalid page and dates before reaching the database", async () => {
    for(const params of ["page=0", "page=99999999", "as_of_date=2026-02-30"]) {
      expect((await GET(req("GET",undefined,`http://localhost/api/assets?${params}`))).status).toBe(400);
    }
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("fails closed rather than presenting a missing count as the complete register", async () => {
    const range = vi.fn().mockResolvedValue({data: [], error: null, count: null});
    createClientMock.mockResolvedValue({rpc:vi.fn().mockReturnValue({order:vi.fn().mockReturnValue({order:vi.fn().mockReturnValue({range})})})});
    expect((await GET(req("GET"))).status).toBe(500);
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
