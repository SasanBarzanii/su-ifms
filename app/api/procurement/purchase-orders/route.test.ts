import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, POST } from "./route";

beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });
const supplierId = "11111111-1111-4111-8111-111111111111";
function request(body: unknown) {
  return new Request("http://localhost/api/procurement/purchase-orders", {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
  });
}
const validOrder = { po_number: "PO-1", supplier_id: supplierId, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods" };

describe("Procurement purchase orders API", () => {
  it("requires procurement.view for listing", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET();
    expect(requirePermissionMock).toHaveBeenCalledWith("procurement", "view");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("lists orders", async () => {
    const rows = [{ id: "id", ...validOrder, status: "draft", description: null }];
    const query = { select: vi.fn(), order: vi.fn(), range: vi.fn(), eq:vi.fn(), or:vi.fn(), gte:vi.fn(), lte:vi.fn() };
    query.select.mockReturnValue(query); query.order.mockReturnValue(query);
    query.range.mockResolvedValue({ data: rows, error: null, count: 601 });query.eq.mockReturnValue(query);query.or.mockReturnValue(query);query.gte.mockReturnValue(query);query.lte.mockReturnValue(query);
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await GET(new Request("http://localhost?status=submitted&q=PO-1&page=13"));
    expect(response.status).toBe(200);
    expect(query.range).toHaveBeenCalledWith(600,649);
    expect(query.or).toHaveBeenCalled();
    expect(query.eq).toHaveBeenCalled();
    await expect(response.json()).resolves.toEqual({ success: true, purchase_orders: rows, pagination:{page:13,page_size:50,total:601,has_more:false} });
    expect(query.order).toHaveBeenNthCalledWith(1, "order_date", { ascending: false });
    expect(query.order).toHaveBeenNthCalledWith(2, "po_number", { ascending: true });
  });

  it("pages eligible purchase-order options for the chosen supplier and currency", async () => {
    const query = {select:vi.fn(), order:vi.fn(), range:vi.fn(), eq:vi.fn(), in:vi.fn(), or:vi.fn()};
    for(const m of [query.select,query.order,query.eq,query.in,query.or])m.mockReturnValue(query);
    query.range.mockResolvedValue({data:[{id:"old-order",po_number:"PO-old"}],error:null,count:551});
    createClientMock.mockResolvedValue({from:vi.fn().mockReturnValue(query)});
    const response=await GET(new Request("http://localhost?status=eligible&supplier_id="+supplierId+"&currency=IQD&q=PO-old&page=12"));
    expect(response.status).toBe(200);
    expect(query.in).toHaveBeenCalledWith("status",["approved","completed"]);
    expect(query.eq).toHaveBeenCalledWith("supplier_id",supplierId);
    expect(query.eq).toHaveBeenCalledWith("currency_code","IQD");
    expect(query.range).toHaveBeenCalledWith(550,599);
    expect((await response.json()).pagination.total).toBe(551);
  });

  it("requires procurement.create for creation", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request(validOrder));
    expect(requirePermissionMock).toHaveBeenCalledWith("procurement", "create");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects any client status before database access", async () => {
    const response = await POST(request({ ...validOrder, status: "approved" }));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("creates a PO without status so the DB default sets draft", async () => {
    const order = { id: "id", ...validOrder, status: "draft", description: null };
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: order, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request(validOrder));
    expect(response.status).toBe(201);
    expect(query.insert).toHaveBeenCalledWith({ ...validOrder, description: null });
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("status");
    await expect(response.json()).resolves.toEqual({ success: true, purchase_order: order });
  });

  it("creates a USD draft without amount or exchange-rate snapshot fields", async () => {
    const order = { id: "id", ...validOrder, currency_code: "USD", status: "draft", description: null };
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: order, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request({ ...validOrder, currency_code: "USD" }));
    expect(response.status).toBe(201);
    expect(query.insert).toHaveBeenCalledWith({ ...validOrder, currency_code: "USD", description: null });
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("rate_to_iqd");
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("status");
  });

  it("maps duplicate PO numbers and unavailable suppliers safely", async () => {
    for (const [code, status] of [["23505", 409], ["23503", 400]] as const) {
      const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
      query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
      query.single.mockResolvedValue({ data: null, error: { code, message: "private database detail" } });
      createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
      const response = await POST(request(validOrder));
      expect(response.status).toBe(status);
      expect(JSON.stringify(await response.json())).not.toContain("private database");
    }
  });
});
