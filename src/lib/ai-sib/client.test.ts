import { describe,expect,it,vi } from "vitest";
import { aiClientErrorCode,fetchAiAvailability,requestAiAnswer } from "./client";
import { aiCopy } from "./copy";

const actor="synthetic-actor";
const payload={enabled:true,actorId:actor,model:"synthetic-model",capacity:{profile:"free-cloud",user_requests_hour:20,shared_requests_day:80,user_spacing_seconds:10,shared_requests_minute:3},modules:["hr"],dataMode:"synthetic"};

describe("AI capability state and explicit retry",()=>{
 it("distinguishes a temporary failure from disabled and recovers under the identical actor",async()=>{
  const fetcher=vi.fn<typeof fetch>().mockRejectedValueOnce(new TypeError("Failed to fetch")).mockResolvedValueOnce(Response.json(payload));
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toEqual({status:"unavailable"});
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toMatchObject({status:"ready",data:{actorId:actor,modules:["hr"]}});
  expect(fetcher).toHaveBeenCalledTimes(2);
 });
 it("does not interpret service outage, malformed data or a different actor as enabled or explicitly disabled",async()=>{
  const fetcher=vi.fn<typeof fetch>().mockResolvedValueOnce(Response.json({error:"unavailable"},{status:503})).mockResolvedValueOnce(new Response("invalid json")).mockResolvedValueOnce(Response.json({...payload,actorId:"different-actor"})).mockResolvedValueOnce(Response.json({enabled:false}));
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toEqual({status:"unavailable"});
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toEqual({status:"unavailable"});
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toEqual({status:"unavailable"});
  expect(await fetchAiAvailability(actor,undefined,fetcher)).toEqual({status:"disabled"});
 });
});
describe("AI question transport localized errors",()=>{
 it("maps raw fetch and malformed-response failures to localized unavailable messages",async()=>{
  const fetcher=vi.fn<typeof fetch>().mockRejectedValueOnce(new TypeError("Failed to fetch")).mockResolvedValueOnce(new Response("<html>gateway unavailable</html>"));
  for(let i=0;i<2;i++){
   const code=await requestAiAnswer({},undefined,fetcher).then(()=>"unexpected",aiClientErrorCode);
   expect(code).toBe("unavailable");
   expect(aiCopy.AR.errors.unavailable).not.toMatch(/failed to fetch|gateway unavailable/i);
   expect(aiCopy.KU.errors.unavailable).not.toMatch(/failed to fetch|gateway unavailable/i);
   expect(aiCopy.AR.errors.unavailable).not.toEqual(aiCopy.EN.errors.unavailable);
   expect(aiCopy.KU.errors.unavailable).not.toEqual(aiCopy.EN.errors.unavailable);
  }
 });
 it("preserves known localized API errors and maps unexpected error codes to the safe unavailable state",async()=>{
  const fetcher=vi.fn<typeof fetch>().mockResolvedValueOnce(Response.json({error:"ambiguous_date"},{status:400})).mockResolvedValueOnce(Response.json({error:"unexpected raw error"},{status:503}));
  expect(await requestAiAnswer({},undefined,fetcher).then(()=>"unexpected",aiClientErrorCode)).toBe("ambiguous_date");
  expect(await requestAiAnswer({},undefined,fetcher).then(()=>"unexpected",aiClientErrorCode)).toBe("unavailable");
 });
});
