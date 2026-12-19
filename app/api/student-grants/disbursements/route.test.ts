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
});