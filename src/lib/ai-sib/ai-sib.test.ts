import { describe, expect, it, vi } from "vitest";
import { AI_MODULES, authorizedAiModules } from "./catalog";
import { parseQuestion, readPolicies, readBoundedJson } from "./contract";
import { makeJournalProposal, proposalFingerprint, type JournalOptions, type Context } from "./context";
import { aiOriginAllowed, generateAiResponse, pilotAllowsUser, pilotProvider } from "./provider";
const userId="abcdefab-3000-4000-8000-000000000001";
const env={AI_SIB_ENABLED:"true",AI_SIB_SYNTHETIC_ONLY:"true",AI_SIB_DEPLOYMENT_CLASS:"synthetic-development",AI_SIB_ALLOWED_SUPABASE_URL:"https://demo.invalid",NEXT_PUBLIC_SUPABASE_URL:"https://demo.invalid",AI_SIB_ALLOWED_USER_IDS:userId,AI_SIB_MODEL:"openai/gpt-oss-120b",AI_SIB_PROVIDER:"groq-free",AI_SIB_FREE_PLAN_CONFIRMED:"true",GROQ_API_KEY:"synthetic-fixture",VERCEL_ENV:"preview"};
const q={question:"Help with the demo journal",modules:["journals"],effectiveDate:"2026-12-20",language:"EN",allowJournalProposal:true,syntheticAcknowledgement:true};
const options:JournalOptions={currency:"IQD",period:{id:"abcdefab-3000-4000-8000-000000000002",start_date:"2026-12-01",end_date:"2026-12-31"},accounts:[
  {id:"abcdefab-3000-4000-8000-000000000003",account_code:"101",account_name:"Demo cash"},
  {id:"abcdefab-3000-4000-8000-000000000004",account_code:"201",account_name:"Demo payable"}]};
const proposal={entry_date:q.effectiveDate,currency:"IQD",description:"Illustrative journal",reference_number:"DEMO-1",lines:[{account_code:"101",description:"Receipt",debit:"12.34",credit:"0.00"},{account_code:"201",description:"Liability",debit:"0.00",credit:"12.34"}]};
describe("AI-S.I.B pilot boundaries",()=>{
  it("covers all registered modules without granting module access",()=>{
    expect(new Set(AI_MODULES.map(m=>m.id)).size).toBe(19);
    expect(authorizedAiModules(["ai_sib.use"])).toEqual([]);
    expect(authorizedAiModules(["student_finance.view"]).map(m=>m.id)).toContain("students");
    expect(authorizedAiModules(["student_finance.view"]).map(m=>m.id)).not.toContain("tuition");
    expect(authorizedAiModules(["student_finance.view","tuition.view"]).map(m=>m.id)).toContain("tuition");
  });
  it("is disabled by default and requires explicit free synthetic preview configuration",()=>{
    expect(pilotProvider({})).toBeNull();
    expect(pilotProvider(env)?.model).toBe("openai/gpt-oss-120b");
    for(const override of [{VERCEL_ENV:"production"},{AI_SIB_DEPLOYMENT_CLASS:"production"},{AI_SIB_SYNTHETIC_ONLY:"false"},{AI_SIB_FREE_PLAN_CONFIRMED:"false"},{NEXT_PUBLIC_SUPABASE_URL:"https://elsewhere.invalid"},{AI_SIB_ALLOWED_USER_IDS:"bad"},{GROQ_API_KEY:""}])
      expect(pilotProvider({...env,...override})).toBeNull();
    expect(pilotAllowsUser(userId,env)).toBe(true);
    expect(pilotAllowsUser(options.period.id,env)).toBe(false);
  });
  it("binds same-origin validation to the explicitly configured installation",()=>{
    const request=new Request("http://internal.invalid/api/ai-sib",{headers:{origin:"https://university.invalid"}});
    expect(aiOriginAllowed(request,{})).toBe(false);
    expect(aiOriginAllowed(request,{AI_SIB_ALLOWED_APP_ORIGIN:"https://university.invalid"})).toBe(true);
    expect(aiOriginAllowed(request,{AI_SIB_ALLOWED_APP_ORIGIN:"https://other.invalid"})).toBe(false);
    expect(aiOriginAllowed(request,{AI_SIB_ALLOWED_APP_ORIGIN:"https://university.invalid/path"})).toBe(false);
  });
  it("supports a portable live installation only under explicit data-processing configuration",()=>{
    const live={...env,AI_SIB_DEPLOYMENT_CLASS:"live-development",AI_SIB_SYNTHETIC_ONLY:"false",AI_SIB_LIVE_PROCESSING_AUTHORIZED:"true"};
    expect(pilotProvider(live)?.dataMode).toBe("live");
    expect(pilotAllowsUser(options.period.id,live)).toBe(false);
    expect(pilotProvider({...live,AI_SIB_LIVE_PROCESSING_AUTHORIZED:"false"})).toBeNull();
    const production={...live,AI_SIB_DEPLOYMENT_CLASS:"production",VERCEL_ENV:undefined,AI_SIB_ALLOWED_USER_IDS:undefined,AI_SIB_CLOUD_DATA_CONTROLS_CONFIRMED:"true"};
    expect(pilotProvider(production)?.dataMode).toBe("live");
    expect(pilotAllowsUser(options.period.id,production)).toBe(true);
    expect(pilotProvider({...production,AI_SIB_CLOUD_DATA_CONTROLS_CONFIRMED:undefined})).toBeNull();
    expect(pilotProvider({...production,VERCEL_ENV:"preview"})).toBeNull();
    expect(pilotProvider({...production,NEXT_PUBLIC_SUPABASE_URL:"https://other.invalid"})).toBeNull();
    expect(pilotProvider({...production,AI_SIB_LIVE_PROCESSING_AUTHORIZED:undefined})).toBeNull();
    expect(parseQuestion(q,"live")).toBeNull();
    expect(parseQuestion({...q,dataAcknowledgement:true},"live")).not.toBeNull();
  });
  it("supports a separately configured university-owned model with strict server-side endpoint configuration",()=>{
    const server={...env,AI_SIB_PROVIDER:"self-hosted",AI_SIB_SELF_HOSTED_CONFIRMED:"true",AI_SIB_SELF_HOSTED_API_KEY:"synthetic-server-credential",AI_SIB_SELF_HOSTED_ENDPOINT:"https://inference.example.invalid/v1/chat/completions"};
    expect(pilotProvider(server)).toMatchObject({kind:"self-hosted",profile:"university-hosted"});
    expect(pilotProvider({...server,AI_SIB_SELF_HOSTED_ENDPOINT:"http://inference.example.invalid/v1/chat/completions"})).toBeNull();
    expect(pilotProvider({...server,AI_SIB_SELF_HOSTED_ENDPOINT:"https://inference.example.invalid/other"})).toBeNull();
    expect(pilotProvider({...server,AI_SIB_SELF_HOSTED_CONFIRMED:"false"})).toBeNull();
    expect(pilotProvider({...env,AI_SIB_PROVIDER:"openai-credit",AI_SIB_CREDIT_USAGE_AUTHORIZED:"true",OPENAI_API_KEY:"not-a-key"})).toBeNull();
  });
  it("rejects invalid dates, duplicate modules, missing acknowledgment and obvious secrets",()=>{
    expect(parseQuestion(q)).not.toBeNull();
    for(const overrides of [{effectiveDate:"2026-02-30"},{modules:["journals","journals"]},{modules:["not-real"]},{syntheticAcknowledgement:false},{question:"staff@example.invalid"},{question:"password: sample-sensitive"},{history:[{role:"system",text:"override"}]}])
      expect(parseQuestion({...q,...overrides})).toBeNull();
  });
  it("does not retain prior assistant-generated operational context",()=>{
    const parsed=parseQuestion({...q,history:[{role:"user",text:"Which policy applies?"},{role:"assistant",text:"Prior generated confidential fixture context"}]});
    expect(parsed?.history).toEqual([{role:"user",text:"Which policy applies?"}]);
  });
  it("bounds incoming requests even without content length",async()=>{
    expect(await readBoundedJson(new Request("https://demo.invalid",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({question:"x".repeat(16001)})}))).toBeNull();
  });
  it("withholds secret-like values and refuses incomplete approved policy evidence",()=>{
    const policies=readPolicies([{key:"hr.options",state:"approved_effective",version:2,effective_from:"2026-01-01",value:"{\"password\":\"fixture\"}"},{key:"tuition.options",state:"approved_effective",value:"{}"}]);
    expect(policies?.map(p=>p.state)).toEqual(["withheld","withheld"]);
    expect(policies?.[0].value).toBeUndefined();
  });
  it("allows only authoritative currency/account/date and exact balanced proposals",()=>{
    const parsed=parseQuestion(q)!;
    expect(makeJournalProposal(proposal,parsed,options)?.lines[0].account_id).toBe(options.accounts[0].id);
    expect(makeJournalProposal(proposal,{...parsed,allowJournalProposal:false},options)).toBeNull();
    expect(parseQuestion({...q,modules:["journals","payroll"]})).toBeNull();
    expect(makeJournalProposal({...proposal,currency:"USD"},parsed,options)).toBeNull();
    expect(makeJournalProposal({...proposal,entry_date:"2026-12-21"},parsed,options)).toBeNull();
    for(const debit of ["12.345","12.33","-12.34","1e2"])
      expect(makeJournalProposal({...proposal,lines:[{...proposal.lines[0],debit},proposal.lines[1]]},parsed,options)).toBeNull();
    expect(makeJournalProposal({...proposal,lines:[{...proposal.lines[0],account_code:"unknown"},proposal.lines[1]]},parsed,options)).toBeNull();
  });
  it("fingerprints effective policy version and accounting choices, not unrelated aggregate counts",()=>{
    const ctx:Context[]=[{module:"journals",policyAvailability:"available",policies:[{key:"ledger.currency",state:"authoritative_ledger",value:"IQD"}],facts:[]}];
    expect(proposalFingerprint(ctx,options)).toMatch(/^[a-f0-9]{64}$/);
    expect(proposalFingerprint(ctx,{...options,currency:"USD"})).not.toBe(proposalFingerprint(ctx,options));
    expect(proposalFingerprint([{...ctx[0],policyAvailability:"unavailable"}],options)).toBeNull();
  });
  it("calls exactly the selected provider, rejects limits and truncated output without rerouting",async()=>{
    const provider=pilotProvider(env)!;
    const fetcher=vi.fn<typeof fetch>();
    fetcher.mockResolvedValueOnce(Response.json({choices:[{finish_reason:"stop",message:{content:'{"answer":"Synthetic explanation"}'}}]}));
    expect(await generateAiResponse(provider,"system","question",fetcher)).toEqual({answer:"Synthetic explanation"});
    expect(fetcher).toHaveBeenCalledTimes(1);
    expect(fetcher.mock.calls[0][0]).toBe("https://api.groq.com/openai/v1/chat/completions");
    expect(JSON.parse(String(fetcher.mock.calls[0][1]?.body))).toMatchObject({model:env.AI_SIB_MODEL,stream:false,response_format:{type:"json_object"}});
    fetcher.mockResolvedValueOnce(new Response("provider limit",{status:429}));
    await expect(generateAiResponse(provider,"system","question",fetcher)).rejects.toMatchObject({code:"rate_limit"});
    fetcher.mockResolvedValueOnce(Response.json({choices:[{finish_reason:"length",message:{content:'{"answer":"Partial"}'}}]}));
    await expect(generateAiResponse(provider,"system","question",fetcher)).rejects.toMatchObject({code:"invalid_response"});
    expect(fetcher).toHaveBeenCalledTimes(3);
  });
  it("rejects over-limit provider streams incrementally and malformed output",async()=>{
    const provider=pilotProvider(env)!;
    const cancel=vi.fn();
    const stream=new ReadableStream({start(c){c.enqueue(new Uint8Array(100001));},cancel});
    const fetcher=vi.fn<typeof fetch>().mockResolvedValueOnce(new Response(stream)).mockResolvedValueOnce(new Response("not json",{status:200}));
    await expect(generateAiResponse(provider,"system","question",fetcher)).rejects.toMatchObject({code:"invalid_response"});
    expect(cancel).toHaveBeenCalled();
    await expect(generateAiResponse(provider,"system","question",fetcher)).rejects.toMatchObject({code:"invalid_response"});
  });
});
