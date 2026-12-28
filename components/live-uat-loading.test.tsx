import {describe,expect,it} from "vitest";
import {renderToStaticMarkup} from "react-dom/server";
import HumanResourcesPanel from "./human-resources-panel";
import AttendanceSchedulingPanel from "./attendance-scheduling-panel";
import TuitionInstallmentsPanel from "./tuition-installments-panel";
import StudentGrantsPanel from "./student-grants-panel";

describe("Live presentation loading state regressions",()=>{
 it("does not claim HR configuration is missing before the read finishes",()=>{
  const html=renderToStaticMarkup(<HumanResourcesPanel permissions={["hr.view","hr.create","hr.manage_employment"]} language="EN"/>);
  expect(html).not.toContain("HR policy is not configured");
  expect(html).toContain("Loading");
 });
 it("does not claim attendance configuration or schedules are missing while loading",()=>{
  const html=renderToStaticMarkup(<AttendanceSchedulingPanel permissions={["attendance.view","attendance.manage_schedules"]} language="EN"/>);
  expect(html).not.toContain("Attendance policy is not configured");
  expect(html).not.toContain("No work schedules recorded.");
  expect(html).toContain("Loading");
 });
 it("does not claim that tuition installments or configuration are missing during loading",()=>{
  const html=renderToStaticMarkup(<TuitionInstallmentsPanel language="EN" canView canManageSchedules canApproveSchedules canApprovePlans canApproveAdjustments canAssess canAdjust canPay canRequestPaymentCorrections canApprovePaymentCorrections canExecutePaymentCorrections canConfirmPaymentCorrectionSettlement/>);
  expect(html).not.toContain("No tuition installments match these filters.");
  expect(html).not.toContain("Approved Tuition currency and payment-method options are not configured");
  expect(html).toContain("Loading");
 });
 it("does not claim grants records are empty before the read finishes",()=>{
  const html=renderToStaticMarkup(<StudentGrantsPanel language="EN" canView canManagePrograms canAward canRecordDisbursements/>);
  expect(html).not.toContain("No programmes recorded.");
  expect(html).not.toContain("No student awards recorded.");
  expect(html).not.toContain("No payment records recorded.");
  expect(html).toContain("Loading");
 });
});
