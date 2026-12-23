import {describe,expect,it} from "vitest";
import {renderTuitionReceipt,tuitionReceiptStatus} from "./tuition-receipt-print";
const receipt={receipt_number:"<script>fake</script>",currency:"USD",amount:"100.00",refunded_amount:"25.00",reversed_amount:"0.00",net_amount:"75.00",receipt_status:"partially_refunded"};
describe("Official receipt print status and accounting evidence",()=>{
 for(const lang of ["EN","KU","AR"]){
  it(`prints a correction-aware historical copy in ${lang}`,()=>{
   const html=renderTuitionReceipt(receipt,lang,"https://example.invalid","Cash");
   expect(html).toContain(tuitionReceiptStatus("partially_refunded",lang));
   for(const sum of ["100.00","25.00","0.00","75.00"])expect(html).toContain(sum+" USD");
   expect(html).not.toContain("<div class=\"sign\">");
   expect(html).not.toContain("<script>fake</script>");
   expect(html).toContain("&lt;script&gt;fake&lt;/script&gt;");
   expect(html).toContain(lang==="EN"?'dir="ltr"':'dir="rtl"');
  });
  it(`never presents held evidence as a payable or valid receipt in ${lang}`,()=>{
   const html=renderTuitionReceipt({...receipt,refunded_amount:"0.00",net_amount:null,evidence_review_required:true,receipt_status:"future_dated"},lang,"https://example.invalid","Cash");
   expect(html).toContain(tuitionReceiptStatus("future_dated",lang));
   expect(html).toContain("100.00 USD");
   expect(html).not.toContain("<bdi>0.00 USD</bdi>");
   expect(html).not.toContain("<div class=\"sign\">");
  });
 }
 it("does not issue an official signed print copy if correction evidence is unavailable",()=>{
  expect(renderTuitionReceipt({...receipt,receipt_status:"valid",refunded_amount:null},"EN","https://example.invalid","Cash")).not.toContain("<div class=\"sign\">");
 });
 it("permits a valid receipt with exact financial values without changing decimal strings",()=>{
  const html=renderTuitionReceipt({...receipt,receipt_status:"valid",refunded_amount:"0.00",net_amount:"100.00"},"EN","https://example.invalid","Cash");
  expect(html).toContain("Official Tuition Payment Receipt");
  expect(html).toContain("<div class=\"sign\">");
 });
});
