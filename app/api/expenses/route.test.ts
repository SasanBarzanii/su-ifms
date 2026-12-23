import { describe,it,expect,vi,beforeEach } from "vitest";
const {authorization,client,permission}=vi.hoisted(()=>({authorization:vi.fn(),client:vi.fn(),permission:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({getUserAuthorization:authorization,requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:client}));
import { GET } from "./route";
import { GET as auditGet } from "./[id]/audit-history/route";
beforeEach(()=>{vi.clearAllMocks();authorization.mockResolvedValue({userId:"maker",permissions:["expenses.view","expenses.confirm_payment"]});permission.mockResolvedValue(true)});
function query(rows:unknown[],count:number){
 const builder={select:vi.fn(),order:vi.fn(),or:vi.fn(),eq:vi.fn(),range:vi.fn()};
 builder.select.mockReturnValue(builder);builder.order.mockReturnValue(builder);builder.or.mockReturnValue(builder);builder.eq.mockReturnValue(builder);builder.range.mockResolvedValue({data:rows,error:null,count});
 client.mockResolvedValue({from:vi.fn().mockReturnValue(builder)});return builder;
}
describe("expense and audit register pages",()=>{
 it("requires view permission and rejects malformed pages before selecting data",async()=>{authorization.mockResolvedValueOnce({permissions:[]});expect((await GET()).status).toBe(403);expect((await GET(new Request("http://localhost?page=0"))).status).toBe(400);expect(client).not.toHaveBeenCalled();});
 it("returns older expenses with stable ordering, exact count, filter and existing settlement decisions",async()=>{
 const builder=query([{id:"older",expense_payments:[{id:"pay1",recorded_by:"other",expense_payment_decisions:[]}]}],501);
 const response=await GET(new Request("http://localhost?page=11&q=older&status=approved"));expect(response.status).toBe(200);expect(builder.range).toHaveBeenCalledWith(500,549);expect(builder.order).toHaveBeenNthCalledWith(2,"id",{ascending:true});expect(builder.eq).toHaveBeenCalledWith("status","approved");expect(builder.or).toHaveBeenCalled();expect(await response.json()).toMatchObject({pagination:{page:11,page_size:50,total:501,has_more:false},expenses:[{id:"older",expense_payments:[{id:"pay1",settlement:null,can_decide:true}]}]});
 });
 it("retains both audit permissions and pages a specific expense's immutable metadata",async()=>{
 const id="11111111-1111-4111-8111-111111111111";const builder=query([{action:"created",description:"test",created_at:"2026-01-01"}],51);const req=new Request("http://localhost?page=2");
 const response=await auditGet(req,{params:Promise.resolve({id})});expect(response.status).toBe(200);expect(builder.range).toHaveBeenCalledWith(50,99);expect(builder.eq).toHaveBeenNthCalledWith(1,"module","expenses");expect(builder.eq).toHaveBeenNthCalledWith(2,"record_id",id);expect(await response.json()).toMatchObject({audit_history_available:true,pagination:{page:2,total:51,has_more:false}});
 permission.mockImplementation(async(_module:string,action:string)=>action!=="view_audit");const denied=await auditGet(req,{params:Promise.resolve({id})});expect(await denied.json()).toMatchObject({audit_history_available:false,audit_history:null});
 });
});
