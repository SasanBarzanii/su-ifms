import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(), requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET, POST } from "./route";
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); });
describe("Student grant programme API",()=>{
 it("denies register access without both grant and student finance view permissions",async()=>{
  requirePermissionMock.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  const r=await GET();
  expect(r.status).toBe(403); expect(createClientMock).not.toHaveBeenCalled();
 });
 it("rejects malformed programme details before database access",async()=>{
  const r=await POST(new Request("http://localhost/api/student-grants",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({program_code:"",name:""})}));
  expect(r.status).toBe(400); expect(createClientMock).not.toHaveBeenCalled();
 });
  it("passes monetary defaults as exact decimal strings", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: "program-id", error: null });
    createClientMock.mockResolvedValue({ rpc });
    const body = {
      program_code: "DARMALLA-2026", name: "Government student grant", name_ku: "", name_ar: "",
      grant_type: "custom_grant", funding_source: "local_funder", funding_organization: "Local funder",
      administration_mode: "custom_admin", academic_year: "2026-2027",
      payment_frequency: "every_10_days", default_amount: "100000.25", currency: "EUR",
      effective_from: "2026-09-01", effective_to: "2027-06-30", source_reference: "Circular REF-2026",
    };
    const r = await POST(new Request("http://localhost/api/student-grants", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) }));
    expect(r.status).toBe(201);
    expect(rpc).toHaveBeenCalledWith("create_student_grant_program", expect.objectContaining({ p_default_amount: "100000.25" }));
  });
});
