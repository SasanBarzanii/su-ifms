import {beforeEach,describe,expect,it,vi} from "vitest";
const {createClientMock,requirePermissionMock}=vi.hoisted(()=>({createClientMock:vi.fn(),requirePermissionMock:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:createClientMock}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:requirePermissionMock}));
import {GET,POST} from "./route";
const valid={student_number:"SU-1",full_name:"Ari Ahmad",admission_date:"2026-09-01",academic_year:"2026-2027",faculty_name:"Science",department_name:"Computer Science",study_level:"Bachelor's",study_mode:"morning",enrollment_start_date:"2026-09-01",is_current:true};
beforeEach(()=>{vi.clearAllMocks();requirePermissionMock.mockResolvedValue(true);});
describe("student finance students API",()=>{
 it("searches stored Sorani and Arabic names without changing the result fields",async()=>{
  const query={
   select:vi.fn().mockReturnThis(),order:vi.fn().mockReturnThis(),range:vi.fn().mockResolvedValue({data:[{...valid,full_name_ku:"ئاری",full_name_ar:"آري"}],error:null,count:30}),
   is:vi.fn().mockReturnThis(),or:vi.fn().mockReturnThis(),
  };
  createClientMock.mockResolvedValue({from:vi.fn().mockReturnValue(query)});
  const url=new URL("http://localhost/api/student-finance/students");url.searchParams.set("q","ئاری");url.searchParams.set("page","2");
  const response=await GET(new Request(url));
  expect(response.status).toBe(200);
  expect(query.or).toHaveBeenCalledWith("student_number.ilike.%ئاری%,full_name.ilike.%ئاری%,full_name_ku.ilike.%ئاری%,full_name_ar.ilike.%ئاری%");
  expect(query.range).toHaveBeenCalledWith(25,49);
  const result=await response.json();expect(result).toMatchObject({count:30,page:2});
  expect(result.students[0]).toMatchObject({full_name:valid.full_name,full_name_ku:"ئاری",full_name_ar:"آري"});
 });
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
