import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, POST } from "./route";

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

function request(body: unknown) {
  return new Request("http://localhost/api/exchange-rates", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

const rateInput = {
  currency_code: "USD",
  rate_to_iqd: "1310.123456789012",
  rate_type: "treasury reference",
  source: "Synthetic source",
  effective_date: "2026-12-08",
};

describe("Exchange rates API", () => {
  it("denies listing unless the user can view or manage rates", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET();
    expect(requirePermissionMock).toHaveBeenNthCalledWith(1, "exchange_rates", "view");
    expect(requirePermissionMock).toHaveBeenNthCalledWith(2, "exchange_rates", "manage");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("does not treat procurement or accounting permissions as rate access", async () => {
    requirePermissionMock.mockImplementation(async (module: string, action: string) =>
      (module === "procurement" && action === "create") ||
      (module === "accounting" && action === "edit")
    );
    const getResponse = await GET();
    const postResponse = await POST(request(rateInput));
    expect(getResponse.status).toBe(403);
    expect(postResponse.status).toBe(403);
    expect(requirePermissionMock).toHaveBeenCalledWith("exchange_rates", "view");
    expect(requirePermissionMock).toHaveBeenCalledWith("exchange_rates", "manage");
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("allows a manage-only capability to read and returns numeric strings as provided", async () => {
    requirePermissionMock.mockResolvedValueOnce(false).mockResolvedValueOnce(true);
    const currencies = [{ currency_code: "USD", currency_name: "US Dollar" }];
    const rates = [{ id: "rate-id", ...rateInput, created_by: "user-1", created_at: "2026-12-08T00:00:00Z" }];
    const currencyQuery = { select: vi.fn(), order: vi.fn() };
    currencyQuery.select.mockReturnValue(currencyQuery);
    currencyQuery.order.mockResolvedValue({ data: currencies, error: null });
    const rateQuery = { select: vi.fn(), order: vi.fn(), range: vi.fn(),or:vi.fn(),gte:vi.fn(),lte:vi.fn() };
    rateQuery.select.mockReturnValue(rateQuery); rateQuery.order.mockReturnValue(rateQuery);
    rateQuery.range.mockResolvedValue({ data: rates, error: null,count:501 });rateQuery.or.mockReturnValue(rateQuery);rateQuery.gte.mockReturnValue(rateQuery);rateQuery.lte.mockReturnValue(rateQuery);
    const from = vi.fn((table: string) => table === "currencies" ? currencyQuery : rateQuery);
    createClientMock.mockResolvedValue({ from });

    const response = await GET(new Request("http://localhost?page=11&q=source&currency=USD"));
    expect(response.status).toBe(200);
    expect(rateQuery.range).toHaveBeenCalledWith(500,549);expect(rateQuery.or).toHaveBeenCalledTimes(2);
    expect(rateQuery.select).toHaveBeenCalledWith(
      "id, currency_code, target_currency_code, rate_to_iqd::text, conversion_rate::text, rate_type, source, effective_date, created_by, created_at",{count:"exact"}
    );
    expect(rateQuery.order).toHaveBeenNthCalledWith(1, "effective_date", { ascending: false });
    expect(rateQuery.order).toHaveBeenNthCalledWith(2, "created_at", { ascending: false });
    await expect(response.json()).resolves.toEqual({
      success: true, currencies, exchange_rates: rates, pagination:{page:11,page_size:50,total:501,has_more:false},
    });
  });

  it("denies rate creation without exchange_rates.manage", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request(rateInput));
    expect(requirePermissionMock).toHaveBeenCalledWith("exchange_rates", "manage");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("appends only supported fields and preserves the rate string", async () => {
    const result = { id: "rate-id", ...rateInput, created_at: "2026-12-08T00:00:00Z" };
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: result, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request(rateInput));
    expect(response.status).toBe(201);
    expect(query.insert).toHaveBeenCalledWith(rateInput);
    expect(query.select).toHaveBeenCalledWith(
      "id, currency_code, target_currency_code, rate_to_iqd::text, conversion_rate::text, rate_type, source, effective_date, created_at"
    );
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("created_by");
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("created_at");
    await expect(response.json()).resolves.toMatchObject({
      exchange_rate: { rate_to_iqd: "1310.123456789012" },
    });
  });

  it("appends a directional non-IQD pair without writing a legacy IQD amount", async () => {
    const pair={currency_code:"EUR",target_currency_code:"USD",conversion_rate:"1.123456789012",
      source:"Synthetic source",rate_type:"test",effective_date:"2026-12-08"};
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: pair, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    expect((await POST(request({...pair,target_currency_code:"EUR"}))).status).toBe(400);
    expect((await POST(request({...pair,rate_to_iqd:"1.00"}))).status).toBe(400);
    expect((await POST(request(pair))).status).toBe(201);
    expect(query.insert).toHaveBeenCalledExactlyOnceWith(pair);
  });

  it("does not expose raw database errors", async () => {
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: null, error: { code: "42501", message: "private RLS detail" } });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request(rateInput));
    expect(response.status).toBe(400);
    expect(JSON.stringify(await response.json())).not.toContain("private RLS");
  });
});
