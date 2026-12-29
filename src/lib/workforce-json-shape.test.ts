import {beforeEach,describe,expect,it,vi} from "vitest";
const {requirePermission,createClient}=vi.hoisted(()=>({requirePermission:vi.fn(),createClient:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({requirePermission}));
vi.mock("@/src/lib/supabase-server",()=>({createClient}));
import {POST as holidayDecision} from "@/app/api/attendance/holiday-decisions/route";
import {POST as holidayCalendar} from "@/app/api/attendance/holiday-calendars/route";
import {POST as leaveRequest} from "@/app/api/hr/leave-requests/route";
import {POST as leaveAdjustment} from "@/app/api/hr/leave-balance-adjustments/route";

beforeEach(()=>{requirePermission.mockReset().mockResolvedValue(true);createClient.mockReset()});
describe("Workforce request body shape",()=>{
 for(const [name,handler] of [["holiday decision",holidayDecision],["holiday calendar",holidayCalendar],["leave request",leaveRequest],["leave adjustment",leaveAdjustment]] as const){
  it.each(["null","[]","0",'"text"',"true"])(name+" returns 400 for JSON %s",async body=>{
   const response=await handler(new Request("http://localhost/api/test",{method:"POST",headers:{"content-type":"application/json"},body}));
   expect(response.status).toBe(400);
   expect(createClient).not.toHaveBeenCalled();
  });
 }
});
