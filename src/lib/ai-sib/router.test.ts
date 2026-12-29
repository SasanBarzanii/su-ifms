import { describe, expect, it, vi } from "vitest";
import { resolveAutoQuestion } from "./router";
import { authorizedAiModules } from "./catalog";
import { parseAutoQuestion } from "./contract";
import type { AiProvider } from "./provider";
const provider:AiProvider={kind:"groq",profile:"free-cloud",model:"openai/gpt-oss-120b",apiKey:"synthetic",endpoint:"https://api.groq.com/openai/v1/chat/completions"};
const base={autoRoute:true,question:"Which policy applies to fictional HR leave on 2026-12-23?",effectiveDate:"2026-12-29",language:"EN",syntheticAcknowledgement:true};
describe("Automatic authorized AI context",()=>{
 it("uses no departmental scope for a simple creator question",async()=>{
  const generate=vi.fn();
  const r=await resolveAutoQuestion(provider,parseAutoQuestion({...base,question:"Who made this system?"})!,authorizedAiModules(["hr.view"]),generate);
  expect(r.modules).toEqual([]);expect(r.routingMethod).toBe("identity");expect(generate).not.toHaveBeenCalled();
 });
 it("routes mixed creator plus attendance questions at the written historical date",async()=>{
  const question="Who created SU-IFMS, and what is the approved attendance policy for December 23, 2026?";
  const generate=vi.fn().mockResolvedValue({modules:[],effectiveDate:null,intent:"general"});
  const r=await resolveAutoQuestion(provider,parseAutoQuestion({...base,question})!,authorizedAiModules(["attendance.view","policy_settings.view"]),generate);
  expect(r).toMatchObject({modules:["attendance"],effectiveDate:"2026-12-23",identityRequested:true,routingMethod:"local",allowJournalProposal:false});
  expect(generate).toHaveBeenCalledTimes(1);
 });
 it("preserves authorized operational subjects of a mixed question across other modules",async()=>{
  const generate=vi.fn().mockResolvedValue({modules:["settings"],effectiveDate:null,intent:"guidance"});
  const question="Who created SU-IFMS, and what payroll and attendance policy applies on 23 December 2026?";
  const r=await resolveAutoQuestion(provider,parseAutoQuestion({...base,question})!,authorizedAiModules(["payroll.view","attendance.view","policy_settings.view"]),generate);
  expect(r.modules).toEqual(expect.arrayContaining(["payroll","attendance"]));
  expect(r.effectiveDate).toBe("2026-12-23");
 });
 it("never adds an unauthorized operational subject even to a mixed question",async()=>{
  const generate=vi.fn().mockResolvedValue({modules:[],intent:"general"});
  const question="Who created SU-IFMS, and what payroll policy applies on December 23, 2026?";
  const r=await resolveAutoQuestion(provider,parseAutoQuestion({...base,question})!,authorizedAiModules(["hr.view"]),generate);
  expect(r.modules).not.toContain("payroll");
  expect(r.identityRequested).toBe(true);
 });
 it("ignores caller scope and lets the real routing model identify relevant authorized modules",async()=>{
  const q=parseAutoQuestion({...base,modules:["payroll"],allowJournalProposal:true})!;
  expect(q).not.toHaveProperty("modules");
  const generate=vi.fn().mockResolvedValue({modules:["hr"],effectiveDate:"2026-12-23",intent:"guidance"});
  const r=await resolveAutoQuestion(provider,q,authorizedAiModules(["hr.view","accounting.view"]),generate);
  expect(r).toMatchObject({modules:["hr"],allowJournalProposal:false,effectiveDate:"2026-12-23",routingMethod:"model"});
  expect(generate.mock.calls[0][0].model).toBe("openai/gpt-oss-20b");
  expect(generate.mock.calls[0][2]).not.toContain('"id":"payroll"');
 });
 it("never accepts an unauthorized model-selected scope; it uses only permitted retrieval",async()=>{
  const generate=vi.fn().mockResolvedValue({modules:["payroll"],effectiveDate:"2025-01-01",intent:"manual_journal_proposal"});
  const r=await resolveAutoQuestion(provider,parseAutoQuestion(base)!,authorizedAiModules(["hr.view"]),generate);
  expect(r).toMatchObject({modules:["hr"],allowJournalProposal:false,effectiveDate:"2026-12-23"});
 });
 it("automatically allows only an explicit unsaved manual journal request, never a source-module workaround",async()=>{
  const generate=vi.fn().mockResolvedValue({modules:["journals"],effectiveDate:null,intent:"manual_journal_proposal"});
  const allowed=authorizedAiModules(["accounting.view","tuition.view","student_finance.view"]);
  const good=parseAutoQuestion({...base,question:"Prepare an unsaved manual journal draft for a fictional bank-to-cash transfer of 1000 IQD."})!;
  expect((await resolveAutoQuestion(provider,good,allowed,generate)).allowJournalProposal).toBe(true);
  const wrong=parseAutoQuestion({...base,question:"Prepare a manual journal draft to bypass the tuition receipt workflow."})!;
  expect((await resolveAutoQuestion(provider,wrong,allowed,generate)).allowJournalProposal).toBe(false);
 });
 it("uses bounded local retrieval if routing is unavailable; it does not enable manual proposals",async()=>{
  const r=await resolveAutoQuestion(provider,parseAutoQuestion({...base,question:"كيف أحسب الرواتب والحضور؟"})!,authorizedAiModules(["payroll.view","attendance.view","hr.view"]),vi.fn().mockRejectedValue(Error("quota")));
  expect(r.modules).toEqual(expect.arrayContaining(["payroll","attendance"]));expect(r.allowJournalProposal).toBe(false);
 });
});
