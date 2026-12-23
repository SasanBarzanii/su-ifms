import {describe,expect,it} from "vitest";
import {grantPaymentPayload} from "./student-grant-payment";
describe("grant payment form transport",()=>{
 it("attaches the explicit selected award and preserves decimal/evidence fields during retries",()=>{
  const form={period_start:"",period_end:"",amount:"10.12",currency:"IQD",payment_date:"2026-10-14",
   payer_type:"configured",payment_channel:"configured",payment_reference:"EVID-01",source_reference:"BANK-01"};
  const id="33333333-3333-4333-8333-333333333333";
  const payload=grantPaymentPayload(id,form);
  expect(payload).toEqual({...form,award_id:id,period_start:null,period_end:null});
  expect(grantPaymentPayload(id,form)).toEqual(payload);
  expect(grantPaymentPayload("44444444-4444-4444-8444-444444444444",form).award_id).not.toBe(id);
 });
});
