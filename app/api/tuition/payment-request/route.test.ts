import {beforeEach,describe,expect,it,vi} from "vitest";
const {permission,rpc,client}=vi.hoisted(()=>({permission:vi.fn(),rpc:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import {GET} from "./route";
const inst="11111111-1111-4111-8111-111111111111",key="22222222-2222-4222-8222-222222222222";
const req=()=>new Request("https://example.invalid/api/tuition/payment-request?installment_id="+inst+"&request_id="+key);
beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({rpc});});
describe("Tuition request reconciliation",()=>{
 it("returns exact recorded receipt identity under cashier scope",async()=>{
  const data={actor:key,receipt:{id:inst,amount:"540000.00",receipt_number:"SYNTHETIC-1"}};
  rpc.mockResolvedValue({data,error:null});const r=await GET(req());
  expect(r.status).toBe(200);expect(r.headers.get("cache-control")).toContain("no-store");expect(await r.json()).toEqual(data);
  expect(rpc).toHaveBeenCalledWith("get_tuition_payment_request",{p_installment:inst,p_request_id:key});
 });
 it("denies missing permission without invoking database",async()=>{permission.mockResolvedValue(false);expect((await GET(req())).status).toBe(403);expect(rpc).not.toHaveBeenCalled();});
 it("denies another operator and never exposes details",async()=>{rpc.mockResolvedValue({data:null,error:{code:"42501",message:"private"}});const r=await GET(req());expect(r.status).toBe(403);expect(await r.text()).not.toContain("private");});
 it("keeps absence distinct from a lookup failure",async()=>{rpc.mockResolvedValueOnce({data:{actor:key,receipt:null},error:null});expect((await (await GET(req())).json()).receipt).toBeNull();rpc.mockResolvedValueOnce({data:null,error:{code:"XX000"}});expect((await GET(req())).status).toBe(500);});
});
