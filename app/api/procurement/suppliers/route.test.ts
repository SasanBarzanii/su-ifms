import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, POST } from "./route";

beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });
function request(body: unknown) {
  return new Request("http://localhost/api/procurement/suppliers", {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
  });
}

describe("Procurement suppliers API", () => {
  it("requires procurement.view for listing", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await GET();
    expect(requirePermissionMock).toHaveBeenCalledWith("procurement", "view");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("lists a limited set of supplier fields", async () => {
    const rows = [{ id: "supplier", supplier_code: "S1", supplier_name: "Supplier", is_active: true }];
    const query = { select: vi.fn(), order: vi.fn(), range: vi.fn(), eq:vi.fn(), or:vi.fn(), gte:vi.fn(), lte:vi.fn() };
    query.select.mockReturnValue(query); query.order.mockReturnValue(query);
    query.range.mockResolvedValue({ data: rows, error: null, count: 601 });query.eq.mockReturnValue(query);query.or.mockReturnValue(query);query.gte.mockReturnValue(query);query.lte.mockReturnValue(query);
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await GET(new Request("http://localhost?state=active&q=Supplier&page=13"));
    expect(response.status).toBe(200);
    expect(query.range).toHaveBeenCalledWith(600,649);
    expect(query.or).toHaveBeenCalled();
    expect(query.eq).toHaveBeenCalled();
    await expect(response.json()).resolves.toEqual({ success: true, suppliers: rows, pagination:{page:13,page_size:50,total:601,has_more:false} });
    expect(query.select).toHaveBeenCalledWith("id, supplier_code, supplier_name, is_active", {count:"exact"});
    expect(query.order).toHaveBeenNthCalledWith(1, "supplier_name", { ascending: true });
    expect(query.order).toHaveBeenNthCalledWith(2, "supplier_code", { ascending: true });
  });

  it("requires procurement.create for creation", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({ supplier_code: "S", supplier_name: "Supplier" }));
    expect(requirePermissionMock).toHaveBeenCalledWith("procurement", "create");
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("creates a supplier with allowlisted fields", async () => {
    const supplier = { id: "id", supplier_code: "S", supplier_name: "Supplier", is_active: true };
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: supplier, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request({ supplier_code: " S ", supplier_name: " Supplier ", created_by: "forged" }));
    expect(response.status).toBe(400);
    expect(query.insert).not.toHaveBeenCalled();
  });

  it("creates a supplier and never trusts client ownership fields", async () => {
    const supplier = { id: "id", supplier_code: "S", supplier_name: "Supplier", is_active: true };
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: supplier, error: null });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request({ supplier_code: "S", supplier_name: "Supplier" }));
    expect(response.status).toBe(201);
    expect(query.insert).toHaveBeenCalledWith({
      supplier_code: "S", supplier_name: "Supplier", contact_person: null,
      email: null, phone: null, address: null, tax_id: null,
    });
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("created_by");
  });

  it("explains when approved supplier policy configuration or required details block creation", async () => {
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: null, error: { code: "42501", message: "private database policy detail" } });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request({ supplier_code: "S2", supplier_name: "Supplier Two" }));
    expect(response.status).toBe(400);
    await expect(response.json()).resolves.toEqual({
      error: "Supplier could not be created. Verify that the effective approved Procurement supplier requirements are fully configured and provide every required supplier detail.",
    });
  });

  it("inserts only validated business fields and maps duplicate codes", async () => {
    const query = { insert: vi.fn(), select: vi.fn(), single: vi.fn() };
    query.insert.mockReturnValue(query); query.select.mockReturnValue(query);
    query.single.mockResolvedValue({ data: null, error: { code: "23505", message: "private" } });
    createClientMock.mockResolvedValue({ from: vi.fn().mockReturnValue(query) });
    const response = await POST(request({ supplier_code: " S ", supplier_name: " Supplier " }));
    expect(response.status).toBe(409);
    expect(query.insert).toHaveBeenCalledWith(expect.objectContaining({ supplier_code: "S", supplier_name: "Supplier" }));
    expect(query.insert.mock.calls[0][0]).not.toHaveProperty("created_by");
  });
});
