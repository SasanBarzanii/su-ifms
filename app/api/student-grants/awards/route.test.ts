import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });
describe("Student grant award API",()=>{
 it("denies award creation without award permission",async()=>{
  requirePermissionMock.mockResolvedValue(false);
  const r=await POST(new Request("http://localhost/api/student-grants/awards",{method:"POST",body:"{}"}));
  expect(r.status).toBe(403); expect(createClientMock).not.toHaveBeenCalled();
 });
 it("rejects missing approval and eligibility references before database access",async()=>{
  const r=await POST(new Request("http://localhost/api/student-grants/awards",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({})}));
  expect(r.status).toBe(400); expect(createClientMock).not.toHaveBeenCalled();
 });
  it("passes approved award amounts as exact decimal strings", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: "award-id", error: null });
    createClientMock.mockResolvedValue({ rpc });
    const body = { program_id: "11111111-1111-4111-8111-111111111111", student_id: "22222222-2222-4222-8222-222222222222",
      enrollment_id: null, award_amount: "75000.25", currency: "EUR", start_date: "2026-09-01", end_date: "2027-06-30", eligibility_category: "Residence tier A",
      eligibility_reference: "ELIG-1", approval_reference: "APPROVAL-1" };
    const r = await POST(new Request("http://localhost/api/student-grants/awards", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) }));
    expect(r.status).toBe(201);
    expect(rpc).toHaveBeenCalledWith("create_student_grant_award", expect.objectContaining({ p_award_amount: "75000.25" }));
  });
});
