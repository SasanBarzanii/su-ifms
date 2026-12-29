import {describe,expect,it} from "vitest";
import {contradictsWorkflow,workflowControls} from "./workflow-guardrails";
describe("Verified SU-IFMS workflow controls",()=>{
 it("detects actual unsafe guidance observed during live reasoning",()=>{
  expect(contradictsWorkflow("Update the employee’s schedule in the HR module using the approved HR options.",["hr","attendance"])).toBe(true);
  expect(contradictsWorkflow("The approved attendance record now generates a financial-impact handoff.",["attendance","payroll"])).toBe(true);
  expect(contradictsWorkflow("Approval updates the attendance financial-impact period records.",["attendance"])).toBe(true);
  expect(contradictsWorkflow("The mapping policy is withheld, so the mapping check will block finalization.",["payroll"])).toBe(true);
  expect(contradictsWorkflow("The system shows 0 records for the selected date, so a new record must be added. You should create an attendance record.",["attendance"])).toBe(true);
 });
 it("does not reject correct negative guidance",()=>{
  expect(contradictsWorkflow("Do not update the working schedule in the HR module. Use Attendance & Scheduling.",["hr","attendance"])).toBe(false);
  expect(contradictsWorkflow("Never use a manual journal as a workaround for missing mapping. Payroll periods are distinct.",["payroll"])).toBe(false);
 });
 it("only provides verified application safeguards for relevant scopes, in all languages",()=>{
  expect(workflowControls([],"EN")).toEqual([]);
  const en=workflowControls(["hr","attendance","payroll"],"EN");
  expect(en.join(" ")).toContain("Daily attendance approval is not financial-impact approval");
  expect(en.join(" ")).toContain("Payroll periods and accounting periods are separate");
  expect(workflowControls(["hr","attendance","payroll"],"KU")).toHaveLength(en.length);
  expect(workflowControls(["hr","attendance","payroll"],"AR")).toHaveLength(en.length);
 });
});
