import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock, rpc }=vi.hoisted(()=>({createClientMock:vi.fn(),requirePermissionMock:vi.fn(),rpc:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:createClientMock}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:requirePermissionMock}));
import { GET } from "./route";
const id="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", next={at:"2026-12-05T12:00:00.000001+00:00",id:"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"};
const context=(value=id)=>({params:Promise.resolve({id:value})});
const request=(query="")=>new Request("http://localhost/audit-history"+query);
beforeEach(()=>{vi.clearAllMocks();createClientMock.mockResolvedValue({rpc});requirePermissionMock.mockResolvedValue(true);rpc.mockResolvedValue({data:{records:[],next_cursor:null},error:null});});
describe("Scoped accounting audit pagination",()=>{
 it("denies users without accounting.view",async()=>{requirePermissionMock.mockResolvedValue(false);expect((await GET(request(),context())).status).toBe(403);expect(createClientMock).not.toHaveBeenCalled();});
 it("does not retrieve audit data without audit.view",async()=>{requirePermissionMock.mockImplementation(async(m:string)=>m==="accounting");expect(await (await GET(request(),context())).json()).toEqual({success:true,audit_history:null,audit_history_available:false});expect(rpc).not.toHaveBeenCalled();});
 it("rejects malformed cursor or ID",async()=>{expect((await GET(request("?before_at=invalid"),context())).status).toBe(400);expect((await GET(request(),context("invalid"))).status).toBe(400);expect(rpc).not.toHaveBeenCalled();});
 it("passes exact cursor and returns approved metadata only",async()=>{rpc.mockResolvedValue({data:{records:[{action:"DELETE",table_name:"journal_entry_lines",record_id:id,description:"Deleted",created_at:next.at,old_values:{secret:"private"},user_id:"private"}],next_cursor:next},error:null});const response=await GET(request("?"+new URLSearchParams({before_at:next.at,before_id:next.id})),context());expect(response.status).toBe(200);expect(rpc).toHaveBeenCalledWith("accounting_record_audit_page",{p_kind:"journal",p_record_id:id,p_before_at:next.at,p_before_id:next.id});const data=await response.json();expect(data.next_cursor).toEqual(next);expect(data.audit_history[0].action).toBe("DELETE");expect(JSON.stringify(data)).not.toContain("private");});
 it("returns an empty page",async()=>{expect(await (await GET(request(),context())).json()).toEqual({success:true,audit_history:[],audit_history_available:true,next_cursor:null});});
 it("maps not found, forbidden and sanitizes query errors",async()=>{for(const [code,status] of [["P0002",404],["42501",403],["XX000",500]] as const){rpc.mockResolvedValue({data:null,error:{code,message:"private SQL"}});const res=await GET(request(),context());expect(res.status).toBe(status);expect(JSON.stringify(await res.json())).not.toContain("private");}});
});
