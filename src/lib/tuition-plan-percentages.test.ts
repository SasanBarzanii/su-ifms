import {describe,expect,it} from "vitest";
import {installmentPlanPercentageSummary,installmentPercentageUnits} from "./tuition-plan-percentages";

describe("exact installment plan percentages",()=>{
 it.each([["33.3333","33.3333","33.3334"],["99.9999","0.0001"],["25","75"],["100.0000"]])("accepts exactly 100.0000 percent (%s)",(...lines)=>{
  expect(installmentPlanPercentageSummary(lines)).toEqual({display:"100.0000%",complete:true});
 });
 it.each([["99.9999"],["50.0001","50.0000"],["33.3333","33.3333","33.3333"]])("does not round near totals to 100%% (%s)",(...lines)=>{
  const result=installmentPlanPercentageSummary(lines);
  expect(result.complete).toBe(false);expect(result.display).not.toBe("100.0000%");
 });
 it.each(["0","-0.0001","1.00001","1e2","NaN","Infinity","101","",100,null])("rejects unsupported input %s",value=>expect(installmentPercentageUnits(value)).toBeNull());
 it("requires at least one and at most 24 lines",()=>{
  expect(installmentPlanPercentageSummary([])).toEqual({display:"0.0000%",complete:false});
  expect(installmentPlanPercentageSummary(Array(25).fill("4"))).toEqual({display:"100.0000%",complete:false});
 });
});
