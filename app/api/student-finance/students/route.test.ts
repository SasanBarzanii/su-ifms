import {beforeEach,describe,expect,it,vi} from "vitest";
const {createClientMock,requirePermissionMock}=vi.hoisted(()=>({createClientMock:vi.fn(),requirePermissionMock:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:createClientMock}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:requirePermissionMock}));
import {POST} from "./route";
const valid={student_number:"SU-1",full_name:"Ari Ahmad",admission_date:"2026-09-01",academic_year:"2026-2027",faculty_name:"Science",department_name:"Computer Science",study_level:"Bachelor's",study_mode:"morning",enrollment_start_date:"2026-09-01",is_current:true};
beforeEach(()=>{vi.clearAllMocks();requirePermissionMock.mockResolvedValue(true);});
describe("student finance students API",()=>{
 it("requires both student creation and enrollment permissions",async()=>{
  requirePermissionMock.mockResolvedValueOnce(false);
  const r=await POST(new Request("http://localhost/api/student-finance/students",{method:"POST",body:JSON.stringify(valid)}));
  expect(r.status).toBe(403);expect(createClientMock).not.toHaveBeenCalled();
 });
 it("rejects invalid student data before database access",async()=>{
  const r=await POST(new Request("http://localhost/api/student-finance/students",{method:"POST",body:JSON.stringify({...valid,academic_year:"2026-2028"})}));
  expect(r.status).toBe(400);expect(createClientMock).not.toHaveBeenCalled();
 });
 it("creates the student and initial enrollment through the database transaction",async()=>{
  const rpc=vi.fn().mockResolvedValue({data:"11111111-1111-4111-8111-111111111111",error:null});
  createClientMock.mockResolvedValue({rpc});
  const r=await POST(new Request("http://localhost/api/student-finance/students",{method:"POST",body:JSON.stringify(valid)}));
  expect(r.status).toBe(201);expect(rpc).toHaveBeenCalledWith("create_student_record",expect.objectContaining({p_student_number:"SU-1",p_academic_year:"2026-2027"}));
 });
 it("maps duplicate student numbers to a conflict",async()=>{
  createClientMock.mockResolvedValue({rpc:vi.fn().mockResolvedValue({data:null,error:{code:"23505"}})});
  const r=await POST(new Request("http://localhost/api/student-finance/students",{method:"POST",body:JSON.stringify(valid)}));
  expect(r.status).toBe(409);
 });
});
