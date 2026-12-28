import {describe,expect,it,vi} from "vitest";
import {workspaceDate,workspaceYear} from "./workspace-format";
import {payrollDynamicCopy} from "./payroll-ui-copy";
describe("Presentation display regressions",()=>{
 it("preserves textual historical period IDs and avoids NaN",()=>{
  expect(workspaceYear("UAT-OCT26","KU")).toBe("UAT-OCT26");
  expect(workspaceYear(2026,"EN")).toBe("2026");
  expect(workspaceYear(null,"EN")).toBe("—");
 });
 it("uses ISO rather than English month names when Sorani is unavailable",()=>{
  const spy=vi.spyOn(Intl.DateTimeFormat,"supportedLocalesOf").mockReturnValue([]);
  try{expect(workspaceDate("2026-12-01","KU")).toBe("2026-12-01");}
  finally{spy.mockRestore();}
 });
 it.each(["EN","KU","AR"] as const)("labels all four finance events in %s",language=>{
  const keys=["payroll_accrual","payroll_settlement","payroll_accrual_reversal","payroll_settlement_reversal"];
  const labels=keys.map(key=>payrollDynamicCopy(language,key));
  expect(new Set(labels).size).toBe(4);
  expect(labels).not.toContain(payrollDynamicCopy(language,"unrecognized"));
 });
});
