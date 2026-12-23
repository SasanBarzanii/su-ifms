import {beforeEach,describe,expect,it,vi} from "vitest";
const {client,permission,rpc}=vi.hoisted(()=>({client:vi.fn(),permission:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
import {GET} from "./route";
const student="11111111-1111-4111-8111-111111111111";
const context={params:Promise.resolve({id:student})};
describe("Student audit page",()=>{
 beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({rpc});});
 it("uses the scoped RPC to page student audit metadata",async()=>{
  rpc.mockResolvedValue({data:{rows:[{action:"STUDENT_CREATED",description:"Student record created",created_at:"2026-01-01"}],count:30},error:null});
  const response=await GET(new Request("http://localhost/audit-history?page=2"),context);
  expect(rpc).toHaveBeenCalledWith("student_finance_audit_page",{p_student:student,p_offset:25,p_limit:25});
  expect(await response.json()).toMatchObject({count:30,page:2});
 });
 it("requires both Student Finance and general audit permissions",async()=>{
  permission.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  expect((await GET(new Request("http://localhost/audit-history"),context)).status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();
 });
});
