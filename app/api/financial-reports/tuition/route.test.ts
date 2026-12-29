import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET } from "./route";

const { permission,rpc }=vi.hoisted(()=>({permission:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:async()=>({rpc})}));
const request=(params:string)=>new Request("https://test.invalid/api/financial-reports/tuition?"+params);

describe("Tuition report authorization and snapshot completeness",()=>{
 beforeEach(()=>{
  vi.resetAllMocks();
  permission.mockResolvedValue(true);
  rpc.mockImplementation(async (name:string)=>({error:null,data:name==="get_tuition_financial_report_page"?{rows:[{full_name:"<Student>"}],count:1}:null}));
 });

 it("enforces export permission before generating a printable report",async()=>{
  permission.mockImplementation(async (_module:string,action:string)=>action!=="export_student_finance");
  expect((await GET(request("report=23&format=pdf"))).status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();
 });

 it("returns a paged view with a total row count",async()=>{
  rpc.mockResolvedValueOnce({error:null,data:{rows:[{full_name:"Second-page student"}],count:101}});
  const response=await GET(request("report=19&page=2"));
  expect(response.status).toBe(200);
  expect(rpc).toHaveBeenCalledWith("get_tuition_financial_report_page",expect.objectContaining({p_limit:100,p_offset:100}));
  expect(rpc).toHaveBeenCalledWith("record_financial_report_request",expect.objectContaining({p_output_format:"view"}));
  expect(await response.json()).toMatchObject({page:2,count:101,rows:[{full_name:"Second-page student"}]});
 });

 it("rejects incomplete printable output instead of truncating the report",async()=>{
  rpc.mockResolvedValueOnce({error:null,data:{rows:[{}],count:501}});
  expect((await GET(request("report=19&format=pdf"))).status).toBe(422);
  expect(rpc).not.toHaveBeenCalledWith("record_financial_report_request",expect.anything());
 });

 it("fails closed without an export audit and escapes localized print output when logged",async()=>{
  rpc.mockImplementationOnce(async()=>({error:null,data:{rows:[{full_name:"<Student>"}],count:1}}));
  rpc.mockResolvedValueOnce({error:{code:"42501"},data:null});
  expect((await GET(request("report=23&format=pdf&language=KU"))).status).toBe(503);
  const response=await GET(request("report=23&format=pdf&language=KU"));
  expect(response.status).toBe(200);
  expect(rpc).toHaveBeenCalledWith("record_financial_report_request",expect.objectContaining({p_report_id:"financial-23-tuition",p_output_format:"pdf"}));
  const html=await response.text();
  expect(html).toContain('dir="rtl"');
  expect(html).toContain("&lt;Student&gt;");
  expect(html).not.toContain("<Student>");
 });
});
