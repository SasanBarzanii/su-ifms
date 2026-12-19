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
});