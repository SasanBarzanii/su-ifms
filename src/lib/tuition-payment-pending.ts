export type PaymentEvidence={amount:string;payment_date:string;payment_method:string;reference_number:string};
export type PendingPayment={requestId:string;actor?:string;evidence?:PaymentEvidence};
export type RecoveredReceipt={id:string;receipt_number:string;amount:string;currency:string;payment_date:string;payment_method:string;reference_number:string|null};
const uuid=(v:unknown):v is string=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export function readPendingPayment(raw:string|null):PendingPayment|null{
 if(!raw)return null;
 if(uuid(raw))return {requestId:raw}; // recover pre-upgrade pending request
 try{
  const p=JSON.parse(raw) as PendingPayment;
  if(!uuid(p.requestId)||!uuid(p.actor)||!p.evidence||
     !["amount","payment_date","payment_method","reference_number"].every(k=>typeof p.evidence?.[k as keyof PaymentEvidence]==="string"))return null;
  return p;
 }catch{return null;}
}
export function samePaymentEvidence(a:PaymentEvidence,b:PaymentEvidence){
 return a.amount===b.amount&&a.payment_date===b.payment_date&&a.payment_method===b.payment_method&&a.reference_number.trim()===b.reference_number.trim();
}
