import { describe,expect,it } from "vitest";
import { explicitQuestionDates,resolveQuestionDate } from "./question-date";

describe("Explicit institutional effective date",()=>{
 it.each([
  "2026-12-23","December 23, 2026","23 December 2026","Dec 23rd, 2026","2026/12/23","23/12/2026",
  "٢٣ ديسمبر ٢٠٢٦","۲۳ کانوونی یەکەم ۲۰۲۶",
  "23-12-2026","12-23-2026","23.12.2026","2026.12.23","2026 - 12 - 23",
  "Dec. 23, 2026","23rd of December, 2026","December, 23, 2026","2026 December 23",
  "٢٣ من ديسمبر، ٢٠٢٦","٢٣ من شهر كانون الأول، ٢٠٢٦","۲۳ی کانوونی یەکەمی ۲۰۲۶",
  "\u200f٢٣/١٢/٢٠٢٦\u200f","2026‑12‑23"
 ])("recognizes %s",input=>{
  expect(explicitQuestionDates("Policy for "+input)).toEqual({dates:["2026-12-23"],invalid:false});
  expect(resolveQuestionDate("Policy for "+input,"2026-12-29")).toBe("2026-12-23");
 });
 it.each([
  "February 30, 2026","2026/12-23","2026-13-23","12/11/2026","12-11-2026","12.11.2026",
  "23/12/26","23 December","December 2026","December 23","2026-12","on 23/12","in 2026",
  "yesterday","tomorrow","on 23–24 December 2026","December 23-24, 2026","2026-12-23T10:00",
  "December 23, 2026 and December 24","December 23, 2026 or yesterday",
  "2026-12-23 to 25","2026-12-23–25","2026-12-23-25","2026-12-23 to 12/25",
  "25 to 2026-12-23","23 December 2026 through 25th","December 23, 2026 and 25",
  "٢٣ ديسمبر ٢٠٢٦ إلى ٢٥","۲۳ کانوونی یەکەم ۲۰۲۶ تا ۲۵","2026-12-23 حتى 25"
 ])("rejects unresolved or impossible date %s instead of falling back",input=>{
  expect(explicitQuestionDates("Policy for "+input).invalid).toBe(true);
  expect(()=>resolveQuestionDate("Policy for "+input,"2026-12-29")).toThrow("ambiguous_date");
 });
 it("rejects more than one distinct date",()=>{
  expect(explicitQuestionDates("December 23, 2026 and 2026-12-24").dates).toHaveLength(2);
  expect(()=>resolveQuestionDate("December 23, 2026 and 2026-12-24","2026-12-29")).toThrow("ambiguous_date");
 });
 it.each(["What about that same date?","What applied on that day?","ما السياسة في نفس التاريخ؟","سیاسەت لە هەمان بەروار چییە؟"])("resolves an immediate explicit same-date follow-up or asks for clarification: %s",question=>{
  expect(resolveQuestionDate(question,"2026-12-29",["HR policy on 23 December 2026?"])).toBe("2026-12-23");
  expect(()=>resolveQuestionDate(question,"2026-12-29",[])).toThrow("ambiguous_date");
  expect(()=>resolveQuestionDate(question,"2026-12-29",["HR policy on 23 December 2026?","What about leave?"])).toThrow("ambiguous_date");
  expect(()=>resolveQuestionDate(question,"2026-12-29",["Which policy on 12/11/2026?"])).toThrow("ambiguous_date");
 });
 it("does not carry a prior date into a new undated question",()=>{
  expect(resolveQuestionDate("Which policy applies now?","2026-12-29",["HR policy on 23 December 2026?"])).toBe("2026-12-29");
 });
 it("does not invent a historical date or interpret a date-shaped record identifier",()=>{
  expect(explicitQuestionDates("What policy is current?")).toEqual({dates:[],invalid:false});
  expect(resolveQuestionDate("What policy is current?","2026-12-29")).toBe("2026-12-29");
  expect(explicitQuestionDates("December 23, 2026 (2026-12-23)").dates).toEqual(["2026-12-23"]);
  expect(explicitQuestionDates("Show purchase order PO-2026-12-23")).toEqual({dates:[],invalid:false});
  expect(explicitQuestionDates("May I create a purchase order?")).toEqual({dates:[],invalid:false});
 });
});
