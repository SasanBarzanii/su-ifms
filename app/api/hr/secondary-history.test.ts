import {describe,expect,it,vi,beforeEach} from "vitest";
const mocks=vi.hoisted(()=>({permission:vi.fn(),client:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:mocks.permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:mocks.client}));
import {GET as assignments} from "./assignments/route";
import {GET as professional} from "./professional-records/route";
import {GET as leave} from "./leave-requests/route";
import {GET as performance} from "./performance-reviews/route";
import {GET as separations} from "./separations/route";
import {GET as balances} from "./leave-balances/route";
import {GET as units} from "./organisational-units/route";
const id="11111111-1111-4111-8111-111111111111";
const req=(params:string)=>new Request("https://su-ifms.example.invalid/api/hr?"+params);
const fixture=Array.from({length:51},(_,i)=>({id:String(i),employee_id:id,employee:{id,employee_number:"E-1200"},created_by:id,decisions:i===0?[{decision:"approved"}]:[]}));
let query:Record<string,ReturnType<typeof vi.fn>>;
let rpc:ReturnType<typeof vi.fn>;
beforeEach(()=>{
 vi.resetAllMocks();mocks.permission.mockResolvedValue(true);
 query={};for(const k of ["select","order","range","eq","is","limit","in"])query[k]=vi.fn(()=>query);
 Object.assign(query,{then:(resolve:(v:unknown)=>void)=>resolve({data:query.is.mock.calls.some(([column,value])=>column==="decisions"&&value===null)?fixture.map(row=>({...row,decisions:[]})):fixture,error:null})});
 rpc=vi.fn().mockResolvedValue({data:{units:[],rows:[],has_more:true},error:null});
 mocks.client.mockResolvedValue({from:vi.fn(()=>query),rpc,auth:{getUser:async()=>({data:{user:{id}}})}});
});
describe("secondary HR server paging",()=>{
 for(const [name,handler,key,decisions] of [
  ["assignment",assignments,"assignments",false],["professional",professional,"records",false],["leave",leave,"requests",true],
  ["performance",performance,"reviews",true],["separation",separations,"separations",true],
 ] as const) it("scopes "+name+" history to the requested employee and page",async()=>{
  const response=await handler(req("page=23&employee="+id+(decisions?"&pending=1":"")));
  expect(response.status).toBe(200);const body=await response.json();
  expect(body[key]).toHaveLength(50);expect(body.has_more).toBe(true);
  expect(query.range).toHaveBeenCalledWith(1100,1150);expect(query.eq).toHaveBeenCalledWith("employee_id",id);
  expect(body[key][0].employee.employee_number).toBe("E-1200");
  if(decisions){expect(query.is).toHaveBeenCalledWith("decisions",null);expect(body[key][0].status).toBe("pending");}
 });
 it("uses exact ordered bounded embedded leave decisions",async()=>{
  await leave(req("page=1"));
  expect(query.order).toHaveBeenCalledWith("decided_at",{referencedTable:"decisions",ascending:false});
  expect(query.limit).toHaveBeenCalledWith(1,{referencedTable:"decisions"});
 });
 it("rejects invalid filters and unauthorized calls before querying",async()=>{
  expect((await performance(req("page=-1"))).status).toBe(400);
  mocks.permission.mockResolvedValue(false);
  expect((await separations(req(""))).status).toBe(403);expect(query.range).not.toHaveBeenCalled();
 });
 it("requests exact native aggregate pages rather than downloading capped ledgers",async()=>{
  const response=await balances(req("section=adjustments&employee="+id+"&page=21&pending=1"));
  expect(response.status).toBe(200);expect(rpc).toHaveBeenCalledExactlyOnceWith("hr_leave_history_page",{p_section:"adjustments",p_offset:1000,p_limit:50,p_employee:id,p_pending:true});
 });
 it("requests searchable and selected organisation options",async()=>{
  expect((await units(req("page=2&active=1&q=Unit&selected="+id))).status).toBe(200);
  expect(rpc).toHaveBeenCalledExactlyOnceWith("hr_organisational_unit_page",{p_search:"Unit",p_offset:50,p_limit:50,p_active:true,p_selected:id});
 });
});
