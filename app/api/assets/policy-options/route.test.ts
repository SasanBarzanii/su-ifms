import { beforeEach, describe, expect, it, vi } from "vitest";
const {createClientMock,requirePermissionMock}=vi.hoisted(()=>({createClientMock:vi.fn(),requirePermissionMock:vi.fn()}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:createClientMock}));
vi.mock("@/src/lib/authorization",()=>({requirePermission:requirePermissionMock}));
import {GET} from "./route";
beforeEach(()=>{vi.clearAllMocks();requirePermissionMock.mockResolvedValue(false);});
describe("Fixed asset policy options API",()=>{
 it("requires an asset read, create, or edit permission",async()=>{
  const response=await GET(new Request("http://localhost/api/assets/policy-options?date=2026-12-20"));
  expect(response.status).toBe(403);expect(createClientMock).not.toHaveBeenCalled();
 });
 it("returns effective options for a valid acquisition date",async()=>{
  requirePermissionMock.mockResolvedValueOnce(true);
  const rpc=vi.fn().mockResolvedValue({data:{categories:[],currencies:[],useful_life_months:[]},error:null});
  createClientMock.mockResolvedValue({rpc});
  const response=await GET(new Request("http://localhost/api/assets/policy-options?date=2026-12-20"));
  expect(response.status).toBe(200);
  expect(rpc).toHaveBeenCalledWith("asset_policy_options",{p_on_date:"2026-12-20"});
 });
 it("rejects invalid effective dates before database access",async()=>{
  requirePermissionMock.mockResolvedValueOnce(true);
  const response=await GET(new Request("http://localhost/api/assets/policy-options?date=2026-02-30"));
  expect(response.status).toBe(400);expect(createClientMock).not.toHaveBeenCalled();
 });
});
