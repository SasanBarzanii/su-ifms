import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
  rpcMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { POST } from "./route";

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
