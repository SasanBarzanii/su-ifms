import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });
describe("Student grant disbursement API",()=>{
 it("denies callers without disbursement permission",async()=>{
  requirePermissionMock.mockResolvedValue(false);
  const r=await POST(new Request("http://localhost/api/student-grants/disbursements",{method:"POST",body:"{}"}));
  expect(r.status).toBe(403); expect(createClientMock).not.toHaveBeenCalled();
 });
 it("rejects invalid payment evidence before database access",async()=>{
  const r=await POST(new Request("http://localhost/api/student-grants/disbursements",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({amount:0})}));
  expect(r.status).toBe(400); expect(createClientMock).not.toHaveBeenCalled();
 });
  it("passes disbursement amounts as exact decimal strings", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: "payment-id", error: null });
    createClientMock.mockResolvedValue({ rpc });
    const body = { award_id: "33333333-3333-4333-8333-333333333333", period_start: "2026-09-01", period_end: "2026-09-30",
      amount: "75000.25", currency: "EUR", payment_date: "2026-09-30", payer_type: "institution_defined_payer",
      payment_channel: "institution_defined_channel", payment_reference: "PAY-1", source_reference: "BANK-REF-1" };
    const r = await POST(new Request("http://localhost/api/student-grants/disbursements", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) }));
    expect(r.status).toBe(201);
    expect(rpc).toHaveBeenCalledWith("record_student_grant_disbursement", expect.objectContaining({ p_amount: "75000.25" }));
  });
});
