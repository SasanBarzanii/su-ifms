import {describe,expect,it} from "vitest";
import {parseStatementCsv,statementNumbers,statementSetups} from "./statement-setup";
import {readRegisterQuery,reportRegisters,registerCell,printRegisterHtml} from "@/src/lib/reporting-workspace";

describe("financial statement input and reporting contracts",()=>{
 it("ships five blank setups with no approved amounts, dates or Yes defaults",()=>{
  expect(statementNumbers).toEqual([2,3,60,62,63]);
  for(const n of statementNumbers){
   const x=statementSetups[n];
   expect(x.template.certified_complete).toBe(false);
   expect(Object.values(x.template).filter(v=>typeof v==="string")).toEqual([]);
   expect(reportRegisters.find(r=>r.n===n)?.columns).toContain("statement_version");
  }
 });
 it("preserves exact financial text, CSV quoted delimiters and UTF-8 headers",()=>{
  expect(parseStatementCsv('\uFEFFaccount_code,line,opening_balance\r\nA-1,"cash, ""main""",900719925474099.01\r\n',
    ["account_code","line","opening_balance"])).toEqual([{account_code:"A-1",line:'cash, "main"',opening_balance:"900719925474099.01"}]);
  expect(()=>parseStatementCsv('a,b\na','ab'.split(''))).toThrow("statement_invalid_csv");
  expect(()=>parseStatementCsv('a,b\n"a"x,b',['a','b'])).toThrow("statement_invalid_csv");
  expect(()=>parseStatementCsv('a,a\na,b',['a','b'])).toThrow("statement_invalid_csv");
 });
 it("pins the authorized report revision and supports exact as-of dates",()=>{
  const base="https://test.invalid/?end_date=2025-06-01";
  expect(readRegisterQuery(base+"&report=2&statement_version=4")?.filters).toEqual({start_date:"2025-06-01",end_date:"2025-06-01",statement_version:"4"});
  expect(readRegisterQuery(base+"&report=3")).toBeNull();
  expect(readRegisterQuery(base+"&start_date=2025-06-01&report=4&statement_version=3")).toBeNull();
  expect(readRegisterQuery(base+"&report=2&statement_version=0")).toBeNull();
  expect(registerCell({section:"liabilities"},"section","AR")).toBe("الالتزامات");
  const report=reportRegisters.find(r=>r.n===2)!;
  const html=printRegisterHtml(report,[],{statement_version:"4"},"EN");
  expect(html).toContain("Approved version: 4");
  expect(html).toContain("Independently approved report version. Not an audited statutory filing.");
 });
});
