import { beforeEach,describe,it,expect,vi } from "vitest";
const { permission,createClient,from,select,eq,order,range }=vi.hoisted(()=>({permission:vi.fn(),createClient:vi.fn(),from:vi.fn(),select:vi.fn(),eq:vi.fn(),order:vi.fn(),range:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:permission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient}));
import {GET} from "./route";
const id="10000000-0000-4000-8000-000000000001";
const request=(detail:string,page:string,batch=id)=>new Request("https://example.invalid/api/attendance/financial-handoffs?detail_batch_id="+batch+"&detail="+detail+"&page="+page);
describe("handoff batch detail paging",()=>{
 beforeEach(()=>{
  vi.resetAllMocks();
  permission.mockResolvedValue(true);createClient.mockResolvedValue({from});from.mockReturnValue({select});select.mockReturnValue({eq});eq.mockReturnValue({order});order.mockReturnValue({order,range});
  range.mockResolvedValue({data:Array.from({length:51},(_,n)=>({id:String(n)})),error:null});
 });
 it("reads only the selected batch and returns one bounded page with lookahead",async()=>{
  const response=await GET(request("items","2"));expect(response.status).toBe(200);expect(from).toHaveBeenCalledWith("attendance_payroll_handoff_items");
  expect(eq).toHaveBeenCalledWith("batch_id",id);expect(range).toHaveBeenCalledWith(50,100);
  const result=await response.json();expect(result.rows).toHaveLength(50);expect(result.has_more).toBe(true);
 });
 it("loads bounded period detail from the separate read model",async()=>{
  expect((await GET(request("periods","1"))).status).toBe(200);
  expect(from).toHaveBeenCalledWith("attendance_payroll_handoff_periods");expect(range).toHaveBeenCalledWith(0,50);
 });
 it("rejects unauthorized and invalid requests before reading",async()=>{
  expect((await GET(request("items","0"))).status).toBe(400);
  expect((await GET(request("items","1","bad"))).status).toBe(400);
  permission.mockResolvedValue(false);expect((await GET(request("items","1"))).status).toBe(403);
  expect(from).not.toHaveBeenCalled();
 });
});
