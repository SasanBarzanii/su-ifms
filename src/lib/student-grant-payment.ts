/** The selected award is independent of the editable evidence; never infer it from another row. */
export type GrantPaymentEvidenceInput = {
 period_start:string; period_end:string; amount:string; currency:string;
 payment_date:string; payer_type:string; payment_channel:string;
 payment_reference:string; source_reference:string;
};
export function grantPaymentPayload(awardId:string,form:GrantPaymentEvidenceInput) {
 return {...form,award_id:awardId,period_start:form.period_start||null,period_end:form.period_end||null};
}
