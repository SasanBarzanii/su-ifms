import {describe,expect,it} from "vitest";
import {renderToStaticMarkup} from "react-dom/server";
import HumanResourcesPanel from "./human-resources-panel";
import AttendanceSchedulingPanel from "./attendance-scheduling-panel";
import TuitionInstallmentsPanel from "./tuition-installments-panel";
import TuitionPaymentCorrectionsPanel from "./tuition-payment-corrections-panel";
import { correctionMessages } from "./tuition-payment-correction-messages";
import StudentGrantsPanel from "./student-grants-panel";
import WorkforceEmployeePicker from "./workforce-employee-picker";
import HrProfessionalRecordsPanel from "./hr-professional-records-panel";
import HrLeaveAdministrationPanel from "./hr-leave-administration-panel";
import HrLeaveBalancesPanel from "./hr-leave-balances-panel";
import PurchaseRequisitionsPanel from "./purchase-requisitions-panel";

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
  expect(html).not.toContain("No effective approved payment-correction policy is configured");
  expect(html).not.toContain("There are no pending adjustment requests.");
  const visibleText=html.replace(/<[^>]*>/g,"");
  expect(visibleText).not.toMatch(/0–0\s*\/\s*0/);
  expect(html).not.toMatch(/Tuition &amp; Installments · (?:<[^>]*>)*0/);
  expect(html).toContain("Loading approved payment-correction policy");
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


describe("Nested register loading states",()=>{
 it.each(["EN","KU","AR"] as const)("employee picker distinguishes pending and no matches in %s",language=>{
  const html=renderToStaticMarkup(<WorkforceEmployeePicker language={language} value="" onChange={()=>{}}/>);
  expect(html).toContain('role="status"');
  expect(html).not.toMatch(/No matching employees|هیچ کارمەندێک نەدۆزرایەوە|لا يوجد موظفون مطابقون/);
 });
 it("professional records and leave requests do not report missing policy before data arrives",()=>{
  const professional=renderToStaticMarkup(<HrProfessionalRecordsPanel language="EN" permissions={["hr.view","hr.view_professional_records","hr.manage_professional_records"]}/>);
  const leave=renderToStaticMarkup(<HrLeaveAdministrationPanel language="EN" permissions={["hr.view","hr.view_leave_requests","hr.manage_leave_requests"]}/>);
  expect(professional).not.toContain("Configure and approve qualification_types");
  expect(leave).not.toContain("Configure and approve leave_types");
 });
 it("leave ledger and purchase requisitions show loading, not false empty",()=>{
  const balances=renderToStaticMarkup(<HrLeaveBalancesPanel language="EN" permissions={["hr.view_leave_balances"]}/>);
  const reqs=renderToStaticMarkup(<PurchaseRequisitionsPanel language="EN" permissions={["purchase_requisitions.view_own"]}/>);
  expect(balances).toContain("Loading balances");
  expect(balances).not.toContain("No posted balance entries.");
  expect(reqs).toContain("Loading requisitions");
  expect(reqs).not.toContain("No requisitions found.");
 });
});


describe("Tuition correction request policy readiness",()=>{
 it.each(["EN","KU","AR"] as const)("distinguishes pending, unavailable, missing and genuinely empty in %s",language=>{
   const base={language,receipts:[],canRequest:true,canApprove:false,canExecute:false,canConfirm:false,onRefresh:()=>{}};
   const copy=correctionMessages[language];
   const pending=renderToStaticMarkup(<TuitionPaymentCorrectionsPanel {...base} registerState="loading"/>);
   const unavailable=renderToStaticMarkup(<TuitionPaymentCorrectionsPanel {...base} registerState="failed"/>);
   const missing=renderToStaticMarkup(<TuitionPaymentCorrectionsPanel {...base} registerState="ready"/>);
   const empty=renderToStaticMarkup(<TuitionPaymentCorrectionsPanel {...base} registerState="ready" policySettingId="synthetic" options={{request_types:["receipt_void"],receipt_void_reasons:["synthetic"],require_policy_reference:true,require_supporting_document:true,allow_receipt_void_after_period_close:false}}/>);
   expect(pending).toContain(copy.policyLoading);
   expect(unavailable).toContain(copy.policyUnavailable);
   expect(missing).toContain(copy.missing);
   expect(empty).toContain(copy.noReceipts);
   for(const html of [pending,unavailable]){expect(html).not.toContain(copy.missing);expect(html).not.toContain(copy.noReceipts);expect(html).not.toContain(copy.submit);}
 });
});
