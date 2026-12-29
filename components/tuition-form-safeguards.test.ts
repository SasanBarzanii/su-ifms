import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

// Source-level regression guards; these do not replace interactive browser tests.
const installments = readFileSync(resolve(process.cwd(), "components/tuition-installments-panel.tsx"), "utf8");
const corrections = readFileSync(resolve(process.cwd(), "components/tuition-payment-corrections-panel.tsx"), "utf8");

describe("Tuition financial form safeguards", () => {
  it("keeps annual fee input as decimal text and rejects unsupported precision before submitting", () => {
    expect(installments).toContain('type="text" inputMode="decimal" dir="ltr" value={scheduleForm.annual_fee}');
    expect(installments).toContain('if(!isValidTuitionFeeAmount(scheduleForm.annual_fee)){setError(');
  });
  it("opens each payment with blank amount, method and reference", () => {
    expect(installments).toContain('setPayRow(r);setPayment({amount:"",payment_date:today(),payment_method:"",reference_number:""})');
  });
  it("keeps decimal payment/adjustment fields editable and avoids mixing dated form contexts",()=>{
    expect(installments).toContain('type={type==="number"?"text":type} inputMode={type==="number"?"decimal":undefined}');
    expect(installments).toContain('setAdjustRow(null);setPayRow(r)');
    expect(installments).toContain('setPayRow(null);setRecovered(null);setAdjustRow(r)');
    expect(installments).toContain('!canSelectAcademics||payRow||adjustRow');
  });
  it("opens each adjustment without previous financial values", () => {
    expect(installments).toContain('setAdjustRow(r);setAdjust({type:"",calculation:"",rate:"",effective_from:r.due_date,effective_to:r.due_date,reason:"",policy_reference:""})');
  });
  it("requires explicit selection rather than defaulting to the first configured option", () => {
    expect(installments).toContain('types.includes(adjust.type)?adjust.type:""');
    expect(installments).toContain('calculations.includes(adjust.calculation)?adjust.calculation:""');
  });
  it("clears correction details when switching receipts", () => {
    expect(corrections).toContain('setSelected(e.target.value);setType("");setAmount("");setMethod("");setReasonCode("");setDetails("");setPolicyReference("");setDocumentReference("");');
  });
  it("clears correction details when switching correction types", () => {
    expect(corrections).toContain('setType(e.target.value);setReasonCode("");setAmount("");setMethod("");setDetails("");setPolicyReference("");setDocumentReference("");');
  });
  it("isolates decision references and rejection reasons across requests", () => {
    expect(corrections).toContain('reviewId===x.id?decisionReference:""');
    expect(corrections).toContain('if(reviewId!==x.id)setRejectionReason("");setReviewId(x.id);setDecisionReference(v);');
    expect(corrections).toContain('if(reviewId!==x.id)setDecisionReference("");setReviewId(x.id);setRejectionReason(e.target.value);');
  });
});
