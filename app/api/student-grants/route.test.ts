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
});