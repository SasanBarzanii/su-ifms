
import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClient, requirePermission } = vi.hoisted(() => ({ createClient: vi.fn(), requirePermission: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission }));
import { GET, POST } from "./route";

const id = "12345678-1234-4123-8123-123456789abc";
const context = { params: Promise.resolve({ id }) };
const url = "http://localhost/api/expenses/" + id + "/invoice-matching";
function request(action: unknown, data: unknown) {
 return new Request(url, { method: "POST", body: JSON.stringify({ action, data }) });
}

beforeEach(() => {
 vi.resetAllMocks();
 requirePermission.mockResolvedValue(true);
});

describe("supplier invoice matching API", () => {
 it("does not access matching data without expense view permission", async () => {
   requirePermission.mockResolvedValue(false);
   expect((await GET(new Request(url), context)).status).toBe(403);
   expect(createClient).not.toHaveBeenCalled();
 });
 it("rejects invalid operations or payloads before opening the database connection", async () => {
   expect((await POST(request("approve_invoice", {}), context)).status).toBe(400);
   expect((await POST(request("save_lines", []), context)).status).toBe(400);
   expect(createClient).not.toHaveBeenCalled();
 });
 it("routes historical evidence only through the separate approval capability and RPC", async () => {
   const data={reconciliation_id:id,reference:"SYN-REVIEW"};
   requirePermission.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
   expect((await POST(request("approve_legacy",data),context)).status).toBe(403);
   expect(requirePermission).toHaveBeenCalledWith("procurement","approve_historical_invoice");
   expect(createClient).not.toHaveBeenCalled();
   const rpc=vi.fn().mockResolvedValue({data:{decision:"approved"}});
   createClient.mockResolvedValue({rpc});
   expect((await POST(request("approve_legacy",data),context)).status).toBe(200);
   expect(rpc).toHaveBeenCalledWith("reconcile_historical_invoice",{p_expense:id,p_action:"approve_legacy",p_data:data});
 });
 it("requires the separate invoice variance permission", async () => {
   requirePermission.mockImplementation(async (module: string, action: string) => module === "expenses" && action === "view");
   expect((await POST(request("authorize_variance", { reference: "test", reason: "synthetic" }), context)).status).toBe(403);
   expect(requirePermission).toHaveBeenCalledWith("procurement", "approve_invoice_variance");
   expect(createClient).not.toHaveBeenCalled();
 });
 it("sends exact decimal strings and returns the matching id", async () => {
   const data = { lines: [{ supplier_line: "line", receipt_id: id, order_line_id: id, gross_amount: "9007199254740993.11", quantity: "0.200001" }] };
   const rpc = vi.fn().mockResolvedValue({ data: { id }, error: null });
   createClient.mockResolvedValue({ rpc });
   const response = await POST(request("save_lines", data), context);
   expect(response.status).toBe(200);
   expect(requirePermission).toHaveBeenCalledWith("expenses", "create");
   expect(rpc).toHaveBeenCalledWith("mutate_procurement_invoice_match", { p_expense: id, p_action: "save_lines", p_data: data });
   expect(await response.json()).toEqual({ id });
 });
 it("marks readable matching snapshots as private and uncached", async () => {
   const rpc = vi.fn().mockResolvedValue({ data: { id }, error: null });
   createClient.mockResolvedValue({ rpc });
   const response = await GET(new Request(url), context);
   expect(response.headers.get("cache-control")).toBe("private, no-store");
   expect(rpc).toHaveBeenCalledWith("read_procurement_invoice_match", { p_expense: id });
 });
 it("returns readable domain errors without revealing unrelated database details", async () => {
   const rpc = vi.fn().mockResolvedValueOnce({ error: { code: "23514", message: "expense_invoice_receipt_quantity" } })
     .mockResolvedValueOnce({ error: { code: "XX001", message: "simulated internal details" } });
   createClient.mockResolvedValue({ rpc });
   const rejected = await POST(request("save_lines", { lines: [] }), context);
   expect(rejected.status).toBe(422);
   expect(await rejected.json()).toEqual({ error: "expense_invoice_receipt_quantity" });
   const internal = await GET(new Request(url), context);
   expect(internal.status).toBe(500);
   expect(await internal.json()).toEqual({ error: "expense_invoice_failure" });
 });
});
