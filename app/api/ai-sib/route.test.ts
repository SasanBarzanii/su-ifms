import { beforeEach, describe, expect, it, vi } from "vitest";
const {auth,rpc,context,options,generate}=vi.hoisted(()=>({auth:vi.fn(),rpc:vi.fn(),context:vi.fn(),options:vi.fn(),generate:vi.fn()}));
vi.mock("@/src/lib/authorization",()=>({getUserAuthorization:auth}));
vi.mock("@/src/lib/supabase-server",()=>({createClient:async()=>({rpc})}));
vi.mock("@/src/lib/ai-sib/context",async(importOriginal)=>{
 const actual=await importOriginal<typeof import("@/src/lib/ai-sib/context")>();
 return {...actual,getContext:context,getJournalOptions:options};
});
vi.mock("@/src/lib/ai-sib/provider",async(importOriginal)=>{
 const actual=await importOriginal<typeof import("@/src/lib/ai-sib/provider")>();
 return {...actual,generateAiResponse:generate};
});
import { GET, POST } from "./route";
import { AI_MODULES } from "@/src/lib/ai-sib/catalog";
import { AiProviderError } from "@/src/lib/ai-sib/provider";
const userId="abcdefab-3000-4000-8000-000000000001";
const actor={userId,permissions:["ai_sib.use","hr.view"]};
const valid={question:"What is the demo HR rule?",modules:["hr"],effectiveDate:"2026-12-20",language:"EN",syntheticAcknowledgement:true};
const request=(body:unknown=valid,origin="https://demo.invalid")=>new Request("https://demo.invalid/api/ai-sib",{method:"POST",headers:{"Content-Type":"application/json",origin},body:JSON.stringify(body)});
beforeEach(()=>{
 vi.resetAllMocks();vi.unstubAllEnvs();
 for(const [k,v] of Object.entries({AI_SIB_ENABLED:"true",AI_SIB_SYNTHETIC_ONLY:"true",AI_SIB_DEPLOYMENT_CLASS:"synthetic-development",AI_SIB_ALLOWED_SUPABASE_URL:"https://demo.invalid",NEXT_PUBLIC_SUPABASE_URL:"https://demo.invalid",AI_SIB_ALLOWED_USER_IDS:userId,AI_SIB_MODEL:"openai/gpt-oss-120b",AI_SIB_PROVIDER:"groq-free",AI_SIB_FREE_PLAN_CONFIRMED:"true",GROQ_API_KEY:"fixture-key",VERCEL_ENV:"preview"}))vi.stubEnv(k,v);
 auth.mockResolvedValue(actor);rpc.mockResolvedValue({data:"request-id",error:null});
 context.mockResolvedValue([{module:"hr",policyAvailability:"available",policies:[{key:"hr.options",state:"approved_effective",version:1,effective_from:"2026-01-01",value:"synthetic policy"}],facts:[]}]);options.mockResolvedValue(null);
 generate.mockResolvedValue({answer:"Use the approved HR policy.",journal_proposal:null});
});
describe("AI-S.I.B authenticated HTTP boundaries",()=>{
 it("does not expose the assistant when disabled",async()=>{
  vi.stubEnv("AI_SIB_ENABLED","false");expect(await(await GET()).json()).toEqual({enabled:false});expect((await POST(request())).status).toBe(503);expect(auth).not.toHaveBeenCalled();
 });
 it("requires same origin, allowed pilot account, permission and authorized module",async()=>{
  expect((await POST(request(valid,"https://other.invalid"))).status).toBe(403);
  auth.mockResolvedValueOnce(null);expect((await POST(request())).status).toBe(401);
  auth.mockResolvedValueOnce({...actor,permissions:["hr.view"]});expect((await POST(request())).status).toBe(403);
  expect((await POST(request({...valid,modules:["payroll"]}))).status).toBe(403);
  expect((await POST(request({...valid,syntheticAcknowledgement:false}))).status).toBe(400);
  expect(rpc).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();
 });
 it.each(AI_MODULES.map(m=>m.id))("denies restricted module %s before context or inference",async(module)=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use",module==="hr"?"dashboard.view":"hr.view"]});
  const response=await POST(request({...valid,modules:[module]}));
  expect(response.status).toBe(403);
  expect(rpc).not.toHaveBeenCalled();expect(context).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();
 });
 it.each(AI_MODULES.map(m=>[m.id,[...m.permissions]] as const))("permits only authorized read guidance for %s",async(module,permissions)=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use",...permissions]});
  context.mockResolvedValue([{module,policyAvailability:"available",policies:[],facts:[]}]);
  const response=await POST(request({...valid,question:"Please explain the permitted workflow.",modules:[module]}));
  expect(response.status).toBe(200);
  const result=await response.json();
  expect(result.journalProposal).toBeNull();expect(result.modules).toEqual([module]);
  expect(rpc.mock.calls.map(c=>c[0])).toEqual(["ai_sib_reserve"]);
 });
 it("rejects an explicit journal draft request without creation permission",async()=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use","accounting.view"]});
  expect((await POST(request({...valid,modules:["journals"],allowJournalProposal:true}))).status).toBe(403);
  expect(context).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();
 });
 it("never executes any system action returned by a model",async()=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use","accounting.view","accounting.create","accounting.approve"]});
  context.mockResolvedValue([{module:"journals",policyAvailability:"available",policies:[],facts:[]}]);
  generate.mockResolvedValue({answer:"The normal journal workflow requires independent human review.",journal_proposal:null,action:{kind:"post_journal"}});
  const result=await POST(request({...valid,modules:["journals"],question:"Post a journal entry."}));
  expect(result.status).toBe(200);
  const response=await result.json();
  expect(response.action).toBeUndefined();expect(response.actionExecuted).toBe(false);expect(response.journalProposal).toBeNull();
  expect(rpc.mock.calls.map(c=>c[0])).toEqual(["ai_sib_reserve"]);
 });
 it("does not transmit scoped context after permission revalidation fails",async()=>{
  auth.mockResolvedValueOnce(actor).mockResolvedValueOnce({...actor,permissions:["ai_sib.use"]});
  expect((await POST(request())).status).toBe(403);
  expect(generate).not.toHaveBeenCalled();
 });
 it("withholds an answer when scoped evidence changes during inference",async()=>{
  context.mockResolvedValueOnce([{module:"hr",policyAvailability:"available",policies:[],facts:[{label:"Authorized register",state:"available",count:1}]}]).mockResolvedValueOnce([{module:"hr",policyAvailability:"available",policies:[],facts:[{label:"Authorized register",state:"available",count:1}]}]).mockResolvedValueOnce([{module:"hr",policyAvailability:"available",policies:[],facts:[{label:"Authorized register",state:"available",count:0}]}]);
  const result=await POST(request());
  expect(result.status).toBe(409);expect((await result.json()).answer).toBeUndefined();expect(generate).toHaveBeenCalledTimes(1);
 });
 it("uses live context and normal role authorization in an independently hosted installation",async()=>{
  vi.stubEnv("AI_SIB_DEPLOYMENT_CLASS","production");
  vi.stubEnv("AI_SIB_CLOUD_DATA_CONTROLS_CONFIRMED","true");
  vi.stubEnv("AI_SIB_SYNTHETIC_ONLY","false");
  vi.stubEnv("AI_SIB_LIVE_PROCESSING_AUTHORIZED","true");
  vi.stubEnv("VERCEL_ENV",undefined);
  vi.stubEnv("AI_SIB_ALLOWED_USER_IDS",undefined);
  expect((await POST(request())).status).toBe(400);
  const live={...valid,question:"Which HR policy currently applies?",dataAcknowledgement:true};
  expect((await POST(request(live))).status).toBe(200);
  expect(context.mock.calls[0][3]).toBe("live");
  expect(generate.mock.calls[0][1]).toContain("current authorized source records");
  auth.mockResolvedValueOnce({...actor,permissions:["hr.view"]});
  expect((await POST(request(live))).status).toBe(403);
 });
 it("returns only authorized modules and no-store status",async()=>{
  rpc.mockResolvedValueOnce({data:{profile:"free-cloud",user_requests_hour:20,shared_requests_day:80,user_spacing_seconds:10,shared_requests_minute:3},error:null});
  const res=await GET();expect(res.headers.get("Cache-Control")).toMatch(/no-store/);
  expect(await res.json()).toMatchObject({enabled:true,modules:["hr"],actorId:userId,capacity:{user_requests_hour:20,shared_requests_day:80}});
 });
 it("refetches effective policy on every question; returns reference metadata, not raw value",async()=>{
  const first=await POST(request());expect(first.status).toBe(200);
  expect(await first.json()).toMatchObject({sources:[{module:"hr",policies:[{key:"hr.options",version:1}]}],journalProposal:null});
  expect(generate.mock.calls[0][2]).toContain("synthetic policy");
  context.mockResolvedValue([{module:"hr",policyAvailability:"available",policies:[{key:"hr.options",state:"approved_effective",version:2,effective_from:"2026-12-02",value:"replacement synthetic policy"}],facts:[]}]);
  const next=await POST(request());expect(await next.json()).toMatchObject({sources:[{policies:[{version:2}]}]});
  expect(generate.mock.calls[1][2]).toContain("replacement synthetic policy");
  expect(rpc).toHaveBeenCalledTimes(2);
  expect(rpc.mock.calls.every(call=>call[0]==="ai_sib_reserve")).toBe(true);
 });
 it("reserves before model routing, then records the selected authorized context before answering",async()=>{
  const auto={autoRoute:true,question:"Which fictional HR policy applies?",effectiveDate:"2026-12-20",language:"EN",syntheticAcknowledgement:true};
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({modules:["hr"],effectiveDate:null,intent:"guidance"}).mockResolvedValueOnce({answer:"Use the approved policy.",journal_proposal:null});
  const response=await POST(request(auto));
  expect(response.status).toBe(200);expect(await response.json()).toMatchObject({modules:["hr"],answer:"Use the approved policy."});
  expect(rpc.mock.calls[0][0]).toBe("ai_sib_begin_auto");expect(rpc.mock.calls[1][0]).toBe("ai_sib_record_route");
  expect(rpc.mock.invocationCallOrder[0]).toBeLessThan(generate.mock.invocationCallOrder[0]);
  expect(rpc.mock.invocationCallOrder[1]).toBeLessThan(generate.mock.invocationCallOrder[1]);
  expect(generate.mock.calls[1][1]).toContain("Sasan Ismat Barzani");
 });
 it("answers simple creator questions using official product identity, with no module context reads",async()=>{
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({answer:"Sasan Ismat Barzani, Founder & Lead Developer.",journal_proposal:null});
  context.mockResolvedValueOnce([]);
  const res=await POST(request({autoRoute:true,question:"Who made this system?",effectiveDate:valid.effectiveDate,language:"EN",syntheticAcknowledgement:true}));
  expect(res.status).toBe(200);expect(await res.json()).toMatchObject({modules:[],sources:[],answer:"Sasan Ismat Barzani, Founder & Lead Developer.",officialIdentity:{name:"Sasan Ismat Barzani",role:"Founder & Lead Developer"}});
  expect(context.mock.calls[0][1].modules).toEqual([]);
  expect(generate).toHaveBeenCalledTimes(1);
 });
 it("answers a mixed identity and attendance question using the actual selected date",async()=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use","attendance.view","policy_settings.view"]});
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({modules:[],effectiveDate:null,intent:"general"}).mockResolvedValueOnce({answer:"Sasan Ismat Barzani is the creator; attendance.options version 2 applies.",journal_proposal:null});
  context.mockResolvedValue([{module:"attendance",policyAvailability:"available",policies:[{key:"attendance.options",state:"approved_effective",version:2,effective_from:"2026-09-01",value:"synthetic fixture"}],facts:[]}]);
  const res=await POST(request({autoRoute:true,question:"Who created SU-IFMS, and what is the approved attendance policy for December 23, 2026?",effectiveDate:"2026-12-29",language:"EN",syntheticAcknowledgement:true}));
  expect(res.status).toBe(200);
  expect(await res.json()).toMatchObject({effectiveDate:"2026-12-23",modules:["attendance"],officialIdentity:{name:"Sasan Ismat Barzani"},sources:[{module:"attendance",policies:[{key:"attendance.options",version:2}]}]});
  expect(rpc.mock.calls[0][1].p_on_date).toBe("2026-12-23");
  expect(rpc.mock.calls[1][1].p_on_date).toBe("2026-12-23");
  expect(context.mock.calls[0][1].effectiveDate).toBe("2026-12-23");
 });
 it("asks for a valid unambiguous effective date before reserving inference",async()=>{
  const result=await POST(request({autoRoute:true,question:"Which policy applied on 12/11/2026?",effectiveDate:"2026-12-29",language:"EN",syntheticAcknowledgement:true}));
  expect(result.status).toBe(400);expect(await result.json()).toEqual({error:"ambiguous_date"});
  expect(rpc).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();
 });
 it.each(["12-11-2026","12.11.2026","December 2026","yesterday","2026/12-23"])("rejects unresolved policy date %s before reservation",async(date)=>{
  const res=await POST(request({...valid,autoRoute:true,question:"Which HR policy applied on "+date+"?"}));
  expect(res.status).toBe(400);expect(await res.json()).toEqual({error:"ambiguous_date"});
  expect(rpc).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();expect(context).not.toHaveBeenCalled();
 });
 it.each(["23-12-2026","23.12.2026","23rd of December, 2026","٢٣ من ديسمبر، ٢٠٢٦"])("uses explicit %s consistently in reservation, context, and response",async(date)=>{
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({modules:["hr"],intent:"guidance"}).mockResolvedValueOnce({answer:"Use the approved HR policy.",journal_proposal:null});
  const res=await POST(request({...valid,autoRoute:true,question:"Which HR policy applied on "+date+"?"}));
  expect(res.status).toBe(200);expect(await res.json()).toMatchObject({effectiveDate:"2026-12-23",modules:["hr"]});
  expect(rpc.mock.calls.every(call=>call[1].p_on_date==="2026-12-23")).toBe(true);
  expect(context.mock.calls.every(call=>call[1].effectiveDate==="2026-12-23")).toBe(true);
 });
 it("uses the immediately previous explicit date for a same-date follow-up",async()=>{
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({modules:["hr"],intent:"guidance"}).mockResolvedValueOnce({answer:"Use the approved HR policy.",journal_proposal:null});
  const res=await POST(request({...valid,autoRoute:true,question:"What about leave rules on that same date?",history:[{role:"user",text:"Which HR policy applied on 23.12.2026?"}]}));
  expect(res.status).toBe(200);expect(await res.json()).toMatchObject({effectiveDate:"2026-12-23",modules:["hr"]});
  expect(rpc.mock.calls.every(call=>call[1].p_on_date==="2026-12-23")).toBe(true);
 });
 it("asks for a specific date when a same-date reference cannot be resolved",async()=>{
  const res=await POST(request({...valid,autoRoute:true,question:"What about leave rules on that same date?",history:[{role:"user",text:"Explain leave rules."}]}));
  expect(res.status).toBe(400);expect(await res.json()).toEqual({error:"ambiguous_date"});
  expect(rpc).not.toHaveBeenCalled();expect(generate).not.toHaveBeenCalled();
 });
 it("uses the explicit date consistently on the legacy manual-scope route",async()=>{
  const res=await POST(request({...valid,question:"Which HR policy applied on 23.12.2026?"}));
  expect(res.status).toBe(200);expect(await res.json()).toMatchObject({effectiveDate:"2026-12-23"});
  expect(rpc.mock.calls[0][1].p_on_date).toBe("2026-12-23");
  expect(context.mock.calls.every(call=>call[1].effectiveDate==="2026-12-23")).toBe(true);
 });
 it("does not read or send Tuition context for an explicit purchase-order receipt even if the router model chooses Tuition",async()=>{
  auth.mockResolvedValue({...actor,permissions:["ai_sib.use","procurement.view","student_finance.view","tuition.view"]});
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({modules:["tuition"],intent:"guidance"}).mockResolvedValueOnce({answer:"Match accepted receipt quantities to purchase order lines.",journal_proposal:null});
  context.mockResolvedValue([{module:"procurement",policyAvailability:"available",policies:[],facts:[]}]);
  const res=await POST(request({...valid,autoRoute:true,question:"How do I match a purchase order receipt?"}));
  expect(res.status).toBe(200);expect(await res.json()).toMatchObject({modules:["procurement"],sources:[{module:"procurement"}]});
  expect(context.mock.calls.every(call=>call[1].modules.join(",")==="procurement")).toBe(true);
  expect(rpc.mock.calls[1][1].p_modules).toEqual(["procurement"]);
 });
 it("anchors multilingual creator identity and motto to official brand values",async()=>{
  rpc.mockResolvedValueOnce({data:"request-id",error:null}).mockResolvedValueOnce({data:true,error:null});
  generate.mockResolvedValueOnce({answer:"ساسان ئیسماعت بارزانی",journal_proposal:null});context.mockResolvedValueOnce([]);
  const res=await POST(request({autoRoute:true,question:"کێ ئەم سیستەمەی دروست کردووە؟",effectiveDate:valid.effectiveDate,language:"KU",syntheticAcknowledgement:true}));
  expect(await res.json()).toMatchObject({officialIdentity:{name:"Sasan Ismat Barzani",motto:"لە مرۆڤسازییەوە بەرەو نیشتیمانسازی"}});
  expect(generate).toHaveBeenCalledTimes(1);
 });
 it("does not perform even the routing inference when capacity is exhausted",async()=>{
  rpc.mockResolvedValueOnce({data:null,error:{code:"P0001"}});
  expect((await POST(request({autoRoute:true,question:valid.question,effectiveDate:valid.effectiveDate,language:"EN",syntheticAcknowledgement:true}))).status).toBe(429);
  expect(generate).not.toHaveBeenCalled();
 });
 it("suppresses contradictory workflow advice and supplies verified controls",async()=>{
  generate.mockResolvedValueOnce({answer:"Update the employee’s schedule in the HR module.",journal_proposal:null});
  const res=await POST(request());
  expect(res.status).toBe(200);
  const payload=await res.json();
  expect(payload.workflowConflict).toBe(true);
  expect(payload.answer).not.toContain("Update the employee’s schedule in the HR module");
  expect(payload.workflowControls.join(" ")).toContain("Attendance & Scheduling");
 });
 it("does not infer when the database quota or authorization fails",async()=>{
  rpc.mockResolvedValueOnce({data:null,error:{code:"P0001"}});expect((await POST(request())).status).toBe(429);
  rpc.mockResolvedValueOnce({data:null,error:{code:"42501"}});expect((await POST(request())).status).toBe(403);
  expect(generate).not.toHaveBeenCalled();
 });
 it("rejects quota, malformed output and revoked permissions without fallback or writes",async()=>{
  generate.mockRejectedValueOnce(new AiProviderError("rate_limit"));expect((await POST(request())).status).toBe(429);
  generate.mockResolvedValueOnce({answer:""});expect((await POST(request())).status).toBe(502);
  auth.mockResolvedValueOnce(actor).mockResolvedValueOnce(actor).mockResolvedValueOnce({...actor,permissions:["ai_sib.use"]});expect((await POST(request())).status).toBe(403);
  expect(generate).toHaveBeenCalledTimes(3);
 });
});
