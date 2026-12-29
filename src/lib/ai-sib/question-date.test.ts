import { describe,expect,it } from "vitest";
import { explicitQuestionDates } from "./question-date";

describe("Explicit institutional effective date",()=>{
 it.each(["2026-12-23","December 23, 2026","23 December 2026","Dec 23rd, 2026","2026/12/23","23/12/2026","٢٣ ديسمبر ٢٠٢٦","۲۳ کانوونی یەکەم ۲۰۲۶"])("recognizes %s",input=>{
  expect(explicitQuestionDates("Policy for "+input)).toEqual({dates:["2026-12-23"],invalid:false});
 });
 it("rejects impossible or ambiguous dates",()=>{
  expect(explicitQuestionDates("February 30, 2026").invalid).toBe(true);
  expect(explicitQuestionDates("12/11/2026").invalid).toBe(true);
  expect(explicitQuestionDates("December 23, 2026 and 2026-12-24").dates).toHaveLength(2);
 });
 it("does not invent a historical date",()=>{
  expect(explicitQuestionDates("What policy is current?")).toEqual({dates:[],invalid:false});
  expect(explicitQuestionDates("December 23, 2026 (2026-12-23)").dates).toEqual(["2026-12-23"]);
 });
});
