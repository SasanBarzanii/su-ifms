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
    expect(rpc).toHaveBeenCalledWith("record_student_grant_disbursement", expect.objectContaining({ p_amount: "75000.25",p_award_id:body.award_id }));
  });

 it.each([
  [{code:"22023",message:"GRANT_PAYMENT_FUTURE_DATE"},400,"GRANT_PAYMENT_FUTURE_DATE"],
  [{code:"23505",message:"GRANT_PAYMENT_REFERENCE_CONFLICT"},409,"GRANT_PAYMENT_REFERENCE_CONFLICT"],
  [{code:"23514",message:"GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED"},409,"GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED"],
  [{code:"40001",message:"serialization"},409,"GRANT_PAYMENT_RETRY"],
 ])("returns stable payment evidence errors",async(error,status,code)=>{
  const rpc=vi.fn().mockResolvedValue({data:null,error});createClientMock.mockResolvedValue({rpc});
  const body={award_id:"33333333-3333-4333-8333-333333333333",period_start:null,period_end:null,
   amount:"10.12",currency:"IQD",payment_date:"2026-10-31",payer_type:"configured",payment_channel:"configured",
   payment_reference:"REF",source_reference:"BANK"};
  const r=await POST(new Request("http://localhost/api/student-grants/disbursements",{method:"POST",body:JSON.stringify(body)}));
  expect(r.status).toBe(status);
  expect(await r.json()).toEqual({error:code});
 });
});
