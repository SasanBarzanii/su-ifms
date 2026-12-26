import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
  rpcMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { GET, POST } from "./route";

const planId = "11111111-1111-4111-8111-111111111111";
const requestId = "22222222-2222-4222-8222-222222222222";
const accountId = "33333333-3333-4333-8333-333333333333";
const installmentId = "44444444-4444-4444-8444-444444444444";
const request = (body: unknown) =>
  new Request("http://localhost/api/tuition", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
  rpcMock.mockResolvedValue({ data: null, error: null });
  createClientMock.mockResolvedValue({ rpc: rpcMock });
});

describe("Tuition installment plan approval API", () => {
  it("requires the independent approve_plans permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "activate_plan",
      id: planId,
      approval_reference: "PLAN-APPROVAL-001",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "approve_plans");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("requires an approval reference before calling the database", async () => {
    const response = await POST(request({ action: "activate_plan", id: planId }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("activates a plan through the independent approval RPC", async () => {
    const response = await POST(request({
      action: "activate_plan",
      id: planId,
      approval_reference: " PLAN-APPROVAL-001 ",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("activate_tuition_installment_plan", {
      p_id: planId,
      p_approval_reference: "PLAN-APPROVAL-001",
    });
  });
});


describe("Tuition adjustment maker-checker API", () => {
  it("creates an adjustment request without applying it directly", async () => {
    const response = await POST(request({
      action: "adjust",
      account_id: accountId,
      installment_id: installmentId,
      type: "discount",
      calculation: "percentage",
      rate: "10",
      effective_from: "2026-09-01",
      effective_to: "",
      reason: "Approved student discount request",
      policy_reference: "POLICY-REF",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "adjust");
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("request_tuition_adjustment", {
      p_account: accountId,
      p_installment: installmentId,
      p_type: "discount",
      p_calc: "percentage",
      p_rate: "10",
      p_from: "2026-09-01",
      p_to: null,
      p_reason: "Approved student discount request",
      p_policy: "POLICY-REF",
    });
  });

  it("requires the independent adjustment approval permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "approve_adjustment",
      id: requestId,
      approval_reference: "ADJUSTMENT-APPROVAL-001",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "approve_adjustments");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("approves an adjustment request through the separate approval RPC", async () => {
    const response = await POST(request({
      action: "approve_adjustment",
      id: requestId,
      approval_reference: "ADJUSTMENT-APPROVAL-001",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("approve_tuition_adjustment_request", {
      p_request: requestId,
      p_approval_reference: "ADJUSTMENT-APPROVAL-001",
    });
  });


  it("cancels a pending adjustment request through the requester RPC", async () => {
    const response = await POST(request({
      action: "cancel_adjustment",
      id: requestId,
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("cancel_tuition_adjustment_request", {
      p_request: requestId,
    });
  });

  it("rejects an adjustment request with a recorded reason", async () => {
    const response = await POST(request({
      action: "reject_adjustment",
      id: requestId,
      rejection_reason: "Required evidence was not supplied",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("reject_tuition_adjustment_request", {
      p_request: requestId,
      p_rejection_reason: "Required evidence was not supplied",
    });
  });
});


describe("Tuition payment-correction API", () => {
  it("requires the separate payment-correction request permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "request_payment_correction",
      payment_id: planId,
      type: "receipt_void",
      reason_code: "incorrect_receipt",
      reason_details: "Receipt was issued with an incorrect student reference",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "request_payment_corrections");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("submits a refund request through the immutable maker-checker RPC", async () => {
    const response = await POST(request({
      action: "request_payment_correction",
      payment_id: planId,
      type: "refund",
      amount: "25.50",
      refund_method: "configured_method",
      reason_code: "configured_reason",
      reason_details: "Refund requested with supporting evidence",
      policy_reference: "POLICY-REF",
      supporting_document_reference: "DOC-REF",
      settlement_evidence_reference: "SETTLEMENT-REF",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("request_tuition_payment_correction", {
      p_payment: planId,
      p_type: "refund",
      p_amount: "25.50",
      p_refund_method: "configured_method",
      p_reason_code: "configured_reason",
      p_reason_details: "Refund requested with supporting evidence",
      p_policy_reference: "POLICY-REF",
      p_supporting_document_reference: "DOC-REF",
      p_settlement_evidence_reference: "SETTLEMENT-REF",
    });
  });

  it("does not accept an amount or refund method for receipt voids", async () => {
    const response = await POST(request({
      action: "request_payment_correction",
      payment_id: planId,
      type: "receipt_void",
      amount: "10",
      refund_method: "cash",
      reason_code: "incorrect_receipt",
      reason_details: "Receipt was issued incorrectly",
    }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("requires independent approval permission before applying a correction", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "approve_payment_correction",
      id: requestId,
      approval_reference: "CORRECTION-APPROVAL-001",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "approve_payment_corrections");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("approves a correction through the independent approval RPC", async () => {
    const response = await POST(request({
      action: "approve_payment_correction",
      id: requestId,
      approval_reference: "CORRECTION-APPROVAL-001",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("approve_tuition_payment_correction", {
      p_request: requestId,
      p_approval_reference: "CORRECTION-APPROVAL-001",
    });
  });

  it("requires both decision reference and reason to reject a correction", async () => {
    const response = await POST(request({
      action: "reject_payment_correction",
      id: requestId,
      decision_reference: "DECISION-001",
      rejection_reason: "No evidence",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("reject_tuition_payment_correction", {
      p_request: requestId,
      p_decision_reference: "DECISION-001",
      p_reason: "No evidence",
    });
  });
  it("requires the separate permission to record correction execution", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "record_payment_correction_execution",
      correction_event_id: planId,
      execution_reference: "EXEC-001",
      executed_at: "2026-12-22T12:00:00.000Z",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "record_payment_correction_execution");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("records execution with its external reference and timestamp", async () => {
    const response = await POST(request({
      action: "record_payment_correction_execution",
      correction_event_id: planId,
      execution_reference: "EXEC-001",
      execution_evidence_reference: "BANK-TRANSFER-REF",
      executed_at: "2026-12-22T12:00:00.000Z",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("record_tuition_payment_correction_execution", {
      p_correction_event: planId,
      p_execution_reference: "EXEC-001",
      p_evidence_reference: "BANK-TRANSFER-REF",
      p_executed_at: "2026-12-22T12:00:00.000Z",
    });
  });

  it("requires independent settlement-confirmation permission", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({
      action: "confirm_payment_correction_settlement",
      execution_event_id: requestId,
      outcome: "confirmed",
      decision_reference: "SETTLEMENT-DECISION-001",
    }));
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "confirm_payment_correction_settlement");
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });

  it("confirms or fails settlement through the immutable decision RPC", async () => {
    const response = await POST(request({
      action: "confirm_payment_correction_settlement",
      execution_event_id: requestId,
      outcome: "confirmed",
      decision_reference: "SETTLEMENT-DECISION-001",
      settlement_evidence_reference: "BANK-SETTLEMENT-EVIDENCE",
    }));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("confirm_tuition_payment_correction_settlement", {
      p_execution_event: requestId,
      p_outcome: "confirmed",
      p_decision_reference: "SETTLEMENT-DECISION-001",
      p_evidence_reference: "BANK-SETTLEMENT-EVIDENCE",
    });
  });

  it("rejects invalid settlement outcomes before calling the database", async () => {
    const response = await POST(request({
      action: "confirm_payment_correction_settlement",
      execution_event_id: requestId,
      outcome: "maybe",
      decision_reference: "SETTLEMENT-DECISION-001",
    }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });

});

// Synthetic API fixtures only: institutional policy is configured and validated by the database.
describe("Tuition remaining workflow API contracts", () => {
  it("forwards schedule to its configured database workflow", async () => {
    const response = await POST(request({"action":"schedule","academic_year":"TEST-YEAR","faculty_name":"Fixture faculty","department_name":"Fixture department","study_level":"Fixture level","study_mode":"Fixture mode","annual_fee":"123","currency":"TEST","effective_from":"2026-01-01","source_reference":"TEST"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "manage_schedules");
    expect(rpcMock).toHaveBeenCalledWith("create_tuition_fee_schedule", {"p_year":"TEST-YEAR","p_faculty":"Fixture faculty","p_department":"Fixture department","p_level":"Fixture level","p_mode":"Fixture mode","p_fee":"123","p_currency":"TEST","p_effective":"2026-01-01","p_effective_to":null,"p_source":"TEST"});
  });
  it.each(["123.456", "123.450", "0", "0.00", "-1", "1e3", "Infinity", "NaN", "10000000000000000.00", "", 123.45, null])("rejects unsupported annual fee %s before any database call", async annual_fee => {
    const response = await POST(request({action:"schedule",annual_fee}));
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({error:"Enter a positive annual fee with at most 16 integral digits and two decimal places."});
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it.each(["0.01", "90071992547409.93", "9999999999999999.99"])("forwards annual fee %s as an exact string", async annual_fee => {
    const response = await POST(request({action:"schedule",annual_fee}));
    expect(response.status).toBe(200);
    expect(rpcMock).toHaveBeenCalledWith("create_tuition_fee_schedule",expect.objectContaining({p_fee:annual_fee}));
  });
  it("denies unauthorized schedule", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"schedule","academic_year":"TEST-YEAR","faculty_name":"Fixture faculty","department_name":"Fixture department","study_level":"Fixture level","study_mode":"Fixture mode","annual_fee":"123","currency":"TEST","effective_from":"2026-01-01","source_reference":"TEST"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("forwards activate_schedule to its configured database workflow", async () => {
    const response = await POST(request({"action":"activate_schedule","id":"11111111-1111-4111-8111-111111111111","approval_reference":"TEST"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "approve_schedules");
    expect(rpcMock).toHaveBeenCalledWith("activate_tuition_fee_schedule", {"p_id":"11111111-1111-4111-8111-111111111111","p_approval_reference":"TEST"});
  });
  it("denies unauthorized activate_schedule", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"activate_schedule","id":"11111111-1111-4111-8111-111111111111","approval_reference":"TEST"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("forwards assess to its configured database workflow", async () => {
    const response = await POST(request({"action":"assess","student_id":"33333333-3333-4333-8333-333333333333","schedule_id":"22222222-2222-4222-8222-222222222222","plan_id":"11111111-1111-4111-8111-111111111111"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "create_accounts");
    expect(rpcMock).toHaveBeenCalledWith("assess_student_tuition", {"p_student":"33333333-3333-4333-8333-333333333333","p_schedule":"22222222-2222-4222-8222-222222222222","p_plan":"11111111-1111-4111-8111-111111111111"});
  });
  it("denies unauthorized assess", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"assess","student_id":"33333333-3333-4333-8333-333333333333","schedule_id":"22222222-2222-4222-8222-222222222222","plan_id":"11111111-1111-4111-8111-111111111111"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("forwards payment to its configured database workflow", async () => {
    const response = await POST(request({"action":"payment","request_id":requestId,"installment_id":"44444444-4444-4444-8444-444444444444","amount":"12.34","payment_date":"2026-01-01","payment_method":"fixture-method"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "record_payments");
    expect(rpcMock).toHaveBeenCalledWith("record_tuition_payment", {"p_installment":"44444444-4444-4444-8444-444444444444","p_amount":"12.34","p_date":"2026-01-01","p_method":"fixture-method","p_reference":null,"p_request_id":requestId});
  });
  it("prevents a pending payment from being posted after the cashier changes",async()=>{
    createClientMock.mockResolvedValue({rpc:rpcMock,auth:{getUser:vi.fn().mockResolvedValue({data:{user:{id:accountId}},error:null})}});
    const response=await POST(request({action:"payment",request_id:requestId,request_actor:planId,installment_id:installmentId,amount:"10.00",payment_date:"2026-01-01",payment_method:"fixture-method"}));
    expect(response.status).toBe(403);expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects imprecise amounts and missing payment request identity without writing", async () => {
    const payment={action:"payment", installment_id:installmentId, amount:"10.005", payment_date:"2026-01-01", payment_method:"fixture-method"};
    expect((await POST(request({...payment,request_id:requestId}))).status).toBe(400);
    expect((await POST(request({...payment,amount:"10.00"}))).status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("identifies a payment request reused with changed details", async () => {
    rpcMock.mockResolvedValueOnce({data:null,error:{code:"23505"}});
    const response=await POST(request({action:"payment",request_id:requestId,installment_id:installmentId,amount:"10.00",payment_date:"2026-01-01",payment_method:"fixture-method"}));
    expect(response.status).toBe(409);
    expect((await response.json()).error).toContain("Check the receipt register");
  });
  it("surfaces the actionable date guard from the receipt RPC", async()=>{
    rpcMock.mockResolvedValueOnce({data:null,error:{code:"PA003"}});
    const response=await POST(request({action:"payment",request_id:requestId,installment_id:installmentId,amount:"10.00",payment_date:"2999-01-01",payment_method:"fixture-method"}));
    expect(response.status).toBe(400);
    expect((await response.json()).error).toBe("Actual tuition receipts cannot be dated in the future.");
  });
  it("denies unauthorized payment", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"payment","request_id":requestId,"installment_id":"44444444-4444-4444-8444-444444444444","amount":"12.34","payment_date":"2026-01-01","payment_method":"fixture-method"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("forwards cancel_payment_correction to its configured database workflow", async () => {
    const response = await POST(request({"action":"cancel_payment_correction","id":"22222222-2222-4222-8222-222222222222"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "request_payment_corrections");
    expect(rpcMock).toHaveBeenCalledWith("cancel_tuition_payment_correction", {"p_request":"22222222-2222-4222-8222-222222222222"});
  });
  it("denies unauthorized cancel_payment_correction", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"cancel_payment_correction","id":"22222222-2222-4222-8222-222222222222"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("forwards plan to its configured database workflow", async () => {
    const lines=[{percentage:"100.0000",due_date:"2026-01-02",label:"Fixture"}];
    const response = await POST(request({"action":"plan","name":"Fixture plan","academic_year":"TEST-YEAR","source_reference":"TEST","lines":lines,"effective_from":"2026-01-01"}));
    expect(response.status).toBe(200);
    expect(requirePermissionMock).toHaveBeenCalledWith("tuition", "manage_schedules");
    expect(rpcMock).toHaveBeenCalledWith("create_tuition_installment_plan_version", {"p_name":"Fixture plan","p_year":"TEST-YEAR","p_source":"TEST","p_lines":lines,"p_effective_from":"2026-01-01","p_effective_to":null,"p_revision_of_plan_id":null});
  });
  it("denies unauthorized plan", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await POST(request({"action":"plan","name":"Fixture plan","academic_year":"TEST-YEAR","source_reference":"TEST","lines":[],"effective_from":"2026-01-01"}));
    expect(response.status).toBe(403);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects incomplete activate_schedule before RPC", async () => {
    const response = await POST(request({ action: "activate_schedule" }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects incomplete assess before RPC", async () => {
    const response = await POST(request({ action: "assess" }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects incomplete payment before RPC", async () => {
    const response = await POST(request({ action: "payment" }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects incomplete cancel_payment_correction before RPC", async () => {
    const response = await POST(request({ action: "cancel_payment_correction" }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
  it("rejects incomplete plan before RPC", async () => {
    const response = await POST(request({ action: "plan" }));
    expect(response.status).toBe(400);
    expect(rpcMock).not.toHaveBeenCalled();
  });
});


describe("Tuition paged register and assessment options",()=>{
 it("resolves effective choices using a separate authorized RPC and requests the actual second page",async()=>{
  rpcMock.mockResolvedValueOnce({data:{schedule:{id:requestId},plans:[{id:planId}],plan_count:40},error:null});
  const response=await GET(new Request("http://localhost/api/tuition?selection_student_id="+accountId+"&choice_page=2"));
  expect(requirePermissionMock).toHaveBeenCalledWith("tuition","create_accounts");
  expect(rpcMock).toHaveBeenCalledWith("get_tuition_assessment_choices",{p_student:accountId,p_plan_offset:25,p_plan_limit:25});
  expect(await response.json()).toMatchObject({count:40,schedule:{id:requestId}});
 });

 it("uses independent receipt and installment pages without clipping counts",async()=>{
  const query={select:vi.fn().mockReturnThis(),is:vi.fn().mockReturnThis(),eq:vi.fn().mockReturnThis(),order:vi.fn().mockReturnThis(),or:vi.fn().mockReturnThis(),range:vi.fn().mockResolvedValue({data:[],error:null,count:51})};
  createClientMock.mockResolvedValueOnce({from:vi.fn().mockReturnValue(query),rpc:rpcMock});
  rpcMock.mockImplementation(async name=>({data:name.endsWith("_page")?{rows:[{}],count:52}:null,error:null}));
  const response=await GET(new Request("http://localhost/api/tuition?installment_page=2&receipt_page=3&receipt_q=receipt-1&plan_page=4"));
  expect(rpcMock).toHaveBeenCalledWith("get_tuition_register_page",expect.objectContaining({p_offset:25,p_limit:25}));
  expect(rpcMock).toHaveBeenCalledWith("get_tuition_receipt_register_page",expect.objectContaining({p_offset:50,p_limit:25,p_query:"receipt-1"}));
  expect(query.range).toHaveBeenCalledWith(75,99);
  expect(await response.json()).toMatchObject({counts:{installments:52,students:51,schedules:51,plans:51,receipts:52}});
 });
});

describe("Independent legacy receipt evidence reviews",()=>{
 it("checks all request permissions and forwards trimmed documentary evidence",async()=>{
  const response=await POST(request({action:"request_receipt_evidence_review",payment_id:accountId,evidence_reference:" DOC-1 ",reason:" Confirm original evidence "}));
  expect(response.status).toBe(200);
  expect(requirePermissionMock).toHaveBeenCalledWith("tuition","request_payment_corrections");
  expect(requirePermissionMock).toHaveBeenCalledWith("tuition","view");
  expect(requirePermissionMock).toHaveBeenCalledWith("student_finance","view");
  expect(rpcMock).toHaveBeenCalledWith("request_tuition_receipt_evidence_review",{p_payment:accountId,p_evidence_reference:"DOC-1",p_reason:"Confirm original evidence"});
 });
 it("requires decision permission",async()=>{
  requirePermissionMock.mockResolvedValue(false);
  const response=await POST(request({action:"decide_receipt_evidence_review",id:requestId,decision:"approved",decision_reference:"DOC-2"}));
  expect(response.status).toBe(403);
  expect(rpcMock).not.toHaveBeenCalled();
 });
 it("rejects unsupported decision before database mutation",async()=>{
  const response=await POST(request({action:"decide_receipt_evidence_review",id:requestId,decision:"cancelled",decision_reference:"DOC-2"}));
  expect(response.status).toBe(400);
  expect(rpcMock).not.toHaveBeenCalled();
 });
 it("does not disguise an overpayment conflict as successful verification",async()=>{
  rpcMock.mockResolvedValueOnce({data:null,error:{code:"PA005"}});
  const response=await POST(request({action:"decide_receipt_evidence_review",id:requestId,decision:"approved",decision_reference:"DOC-2"}));
  expect(response.status).toBe(400);
  expect(rpcMock).toHaveBeenCalledWith("decide_tuition_receipt_evidence_review",{p_review:requestId,p_decision:"approved",p_decision_reference:"DOC-2"});
 });
});

describe("Exact tuition plan and schedule amounts at the API boundary",()=>{
 it.each([["99.9999"],["50.0001","50.0000"],["50.00001","49.99999"],["0","100"],["100",""],[100]])("rejects malformed or inexact submitted percentages %s",async(...percentages)=>{
  const response=await POST(request({action:"plan",name:"Synthetic",academic_year:"2026-2027",effective_from:"2026-01-01",lines:percentages.map((percentage,index)=>({percentage,due_date:"2026-01-02",label:"Fixture "+index}))}));
  expect(response.status).toBe(400);
  expect(rpcMock).not.toHaveBeenCalled();
 });
 it("passes exactly 100.0000 percent as the original decimal strings",async()=>{
  const lines=["33.3333","33.3333","33.3334"].map((percentage,index)=>({percentage,due_date:"2026-01-02",label:"Fixture "+index}));
  const response=await POST(request({action:"plan",name:"Synthetic",academic_year:"2026-2027",effective_from:"2026-01-01",lines}));
  expect(response.status).toBe(200);
  expect(rpcMock).toHaveBeenCalledWith("create_tuition_installment_plan_version",expect.objectContaining({p_lines:lines}));
 });
 it("requests decimal values as text from PostgREST before JS JSON decoding",async()=>{
  const query={select:vi.fn().mockReturnThis(),is:vi.fn().mockReturnThis(),eq:vi.fn().mockReturnThis(),order:vi.fn().mockReturnThis(),or:vi.fn().mockReturnThis(),range:vi.fn().mockResolvedValue({data:[],error:null,count:0})};
  const schedules={...query,select:vi.fn().mockReturnThis(),range:vi.fn().mockResolvedValue({data:[{annual_fee:"9999999999999999.99",currency:"IQD"}],error:null,count:1})};
  const plans={...query,select:vi.fn().mockReturnThis(),range:vi.fn().mockResolvedValue({data:[{tuition_installment_plan_lines:[{percentage:"100.0000"}]}],error:null,count:1})};
  createClientMock.mockResolvedValueOnce({from:vi.fn((name:string)=>name==="tuition_fee_schedules"?schedules:name==="tuition_installment_plans"?plans:query),rpc:rpcMock});
  const response=await GET(new Request("http://localhost/api/tuition"));
  expect(schedules.select).toHaveBeenCalledWith(expect.stringContaining("annual_fee::text"),{count:"exact"});
  expect(plans.select).toHaveBeenCalledWith(expect.stringContaining("percentage::text"),{count:"exact"});
  expect(await response.json()).toMatchObject({schedules:[{annual_fee:"9999999999999999.99",currency:"IQD"}],plans:[{tuition_installment_plan_lines:[{percentage:"100.0000"}]}]});
 });
});
