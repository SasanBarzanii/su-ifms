import {beforeEach,describe,expect,it,vi} from "vitest";
const {permission,rpc,client}=vi.hoisted(()=>({permission:vi.fn(),rpc:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import {GET} from "./route";
const id="11111111-1111-4111-8111-111111111111";
const get=()=>GET(new Request("https://example.invalid"),{params:Promise.resolve({id})});
beforeEach(()=>{vi.resetAllMocks();permission.mockResolvedValue(true);client.mockResolvedValue({rpc});});
describe("Audited receipt document",()=>{
 it("uses the audited print RPC under the existing cashier view permissions",async()=>{rpc.mockResolvedValue({data:{receipt_number:"SYN",amount:"123.45"},error:null});const response=await get();expect(response.status).toBe(200);expect(response.headers.get("cache-control")).toContain("no-store");expect(rpc).toHaveBeenCalledWith("get_tuition_receipt_for_print",{p_payment:id});expect(permission).toHaveBeenCalledWith("tuition","view");expect(permission).toHaveBeenCalledWith("student_finance","view");});
 it("fails closed on an audit or database error",async()=>{rpc.mockResolvedValue({data:null,error:{code:"XX000"}});expect((await get()).status).toBe(500);});
 it("rejects unauthorized requests before retrieving the document",async()=>{permission.mockResolvedValue(false);expect((await get()).status).toBe(403);expect(rpc).not.toHaveBeenCalled();});
});
