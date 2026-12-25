import {describe,expect,it} from "vitest";
import {readPendingPayment,samePaymentEvidence} from "./tuition-payment-pending";
describe("Pending tuition evidence",()=>{
 const id="11111111-1111-4111-8111-111111111111", actor="22222222-2222-4222-8222-222222222222";
 const evidence={amount:"123456789.01",payment_date:"2026-12-23",payment_method:"test",reference_number:"SYNTHETIC"};
 it("recovers legacy request identity without inventing details",()=>expect(readPendingPayment(id)).toEqual({requestId:id}));
 it("preserves the request actor and exact immutable decimal evidence across reload",()=>{const pending={requestId:id,actor,evidence};expect(readPendingPayment(JSON.stringify(pending))).toEqual(pending);});
 it("rejects malformed storage data",()=>expect(readPendingPayment('{"requestId":"bad"}')).toBeNull());
 it("distinguishes a payment change from an identical retry",()=>{expect(samePaymentEvidence(evidence,{...evidence,reference_number:" SYNTHETIC "})).toBe(true);expect(samePaymentEvidence(evidence,{...evidence,amount:"123456789.02"})).toBe(false);});
});
