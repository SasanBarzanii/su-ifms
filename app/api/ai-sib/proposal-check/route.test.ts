import { beforeEach, describe, expect, it, vi } from "vitest";
const {auth,context,options}=vi.hoisted(()=>({auth:vi.fn(),context:vi.fn(),options:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({getUserAuthorization:auth}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:async()=>({})}));
vi.mock("@/src/lib/ai-sib/context",async(importOriginal)=>{
 const actual=await importOriginal<typeof import("@/src/lib/ai-sib/context")>();
 return {...actual,getContext:context,getJournalOptions:options};
});
import { POST } from "./route";
import { proposalFingerprint } from "@/src/lib/ai-sib/context";
const actorId="abcdefab-3000-4000-8000-000000000001";
const actor={userId:actorId,permissions:["ai_sib.use","accounting.view","accounting.create"]};
const currentContext=[{module:"journals" as const,policyAvailability:"available" as const,policies:[{key:"ledger.currency",state:"authoritative_ledger" as const,value:"IQD"}],facts:[]}];
const currentOptions={currency:"IQD",accounts:[],period:{id:"abcdefab-3000-4000-8000-000000000002",start_date:"2026-12-01",end_date:"2026-12-31"}};
const body={actorId,modules:["journals"],effectiveDate:"2026-12-20",fingerprint:proposalFingerprint(currentContext,currentOptions)};
const request=(payload:unknown=body,origin="https://demo.invalid")=>new Request("https://demo.invalid/api/ai-sib/proposal-check",{method:"POST",headers:{"Content-Type":"application/json",origin},body:JSON.stringify(payload)});
beforeEach(()=>{
 vi.resetAllMocks();vi.unstubAllEnvs();
 for(const [k,v] of Object.entries({AI_SIB_ENABLED:"true",AI_SIB_SYNTHETIC_ONLY:"true",AI_SIB_DEPLOYMENT_CLASS:"synthetic-development",AI_SIB_ALLOWED_SUPABASE_URL:"https://demo.invalid",NEXT_PUBLIC_SUPABASE_URL:"https://demo.invalid",AI_SIB_ALLOWED_USER_IDS:actorId,AI_SIB_MODEL:"openai/gpt-oss-120b",AI_SIB_PROVIDER:"groq-free",AI_SIB_FREE_PLAN_CONFIRMED:"true",GROQ_API_KEY:"fixture-key",VERCEL_ENV:"preview"}))vi.stubEnv(k,v);
 auth.mockResolvedValue(actor);context.mockResolvedValue(currentContext);options.mockResolvedValue(currentOptions);
});
describe("Human journal proposal review",()=>{
 it("blocks a different actor, origin or missing creator authority",async()=>{
  expect((await POST(request(body,"https://other.invalid"))).status).toBe(403);
  expect((await POST(request({...body,actorId:"abcdefab-3000-4000-8000-000000000003"}))).status).toBe(403);
  auth.mockResolvedValueOnce({...actor,permissions:["ai_sib.use","accounting.view"]});
  expect((await POST(request())).status).toBe(403);
  expect(context).not.toHaveBeenCalled();
 });
 it("returns current only for the exact unchanged authoritative context",async()=>{
  expect(await(await POST(request())).json()).toEqual({current:true});
  options.mockResolvedValueOnce({...currentOptions,currency:"USD"});
  expect(await(await POST(request())).json()).toEqual({current:false});
  context.mockResolvedValueOnce([{...currentContext[0],policyAvailability:"unavailable"}]);
  expect(await(await POST(request())).json()).toEqual({current:false});
 });
});

it("denies a proposal check if the actor's creation permission is removed during review",async()=>{
 auth.mockResolvedValueOnce(actor).mockResolvedValueOnce({...actor,permissions:["ai_sib.use","accounting.view"]});
 expect((await POST(request())).status).toBe(403);
});
