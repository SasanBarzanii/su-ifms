export type ExpenseType = "direct" | "supplier_invoice" | "reimbursement";
export type ExpenseInsert = {
 reference_number:string; expense_type:ExpenseType; category:string; description:string;
 expense_date:string; due_date:string|null; amount:string; currency_code:string;
 supplier_id:string|null; purchase_order_id:string|null; budget_allocation_id?:string|null; supplier_invoice_number:string|null; supporting_reference:string|null;
};
type Result<T>={data?:T;error?:string};
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE=/^\d{4}-\d{2}-\d{2}$/;
const MONEY=/^(?:0|[1-9]\d{0,17})(?:\.\d{1,2})?$/;
function isRecord(v:unknown):v is Record<string,unknown>{return Boolean(v)&&typeof v==="object"&&!Array.isArray(v);}
function validDate(v:unknown):v is string{if(typeof v!=="string"||!DATE.test(v))return false;const d=new Date(v+"T00:00:00Z");return !Number.isNaN(d.getTime())&&d.toISOString().slice(0,10)===v;}
function optionalText(b:Record<string,unknown>,k:string,max:number):Result<string|null>{const v=b[k];if(v===undefined||v===null||v==="")return{data:null};if(typeof v!=="string"||v.length>max)return{error:k+" must be text with at most "+max+" characters."};return{data:v.trim()||null};}
function validMoney(v:unknown):v is string{return typeof v==="string"&&MONEY.test(v)&&!/^0(?:\.0{1,2})?$/.test(v);}
export function validateExpenseInsert(body:unknown):Result<ExpenseInsert>{
 if(!isRecord(body))return{error:"Invalid expense request."};
 const allowed=new Set(["reference_number","expense_type","category","description","expense_date","due_date","amount","currency_code","supplier_id","purchase_order_id","supplier_invoice_number","supporting_reference","budget_allocation_id"]);
 if(Object.keys(body).some(k=>!allowed.has(k)))return{error:"Unsupported expense field."};
 if(typeof body.reference_number!=="string"||!body.reference_number.trim()||body.reference_number.length>50)return{error:"A reference number (maximum 50 characters) is required."};
 if(body.expense_type!=="direct"&&body.expense_type!=="supplier_invoice"&&body.expense_type!=="reimbursement")return{error:"Select a valid expense type."};
 if(typeof body.category!=="string"||!body.category.trim()||body.category.length>100)return{error:"An expense category (maximum 100 characters) is required."};
 if(typeof body.description!=="string"||!body.description.trim()||body.description.length>2000)return{error:"A description (maximum 2,000 characters) is required."};
 if(!validDate(body.expense_date))return{error:"A valid expense date is required."};
 if(body.due_date!==undefined&&body.due_date!==null&&body.due_date!==""&&(!validDate(body.due_date)||body.due_date<body.expense_date))return{error:"Due date must be valid and cannot precede expense date."};
 if(!validMoney(body.amount))return{error:"Enter a positive amount with no more than two decimal places."};
 if(typeof body.currency_code!=="string"||!/^[A-Z]{3}$/.test(body.currency_code))return{error:"Select a valid three-letter currency code."};
 for(const k of ["supplier_id","purchase_order_id","budget_allocation_id"]){const v=body[k];if(v!==undefined&&v!==null&&(typeof v!=="string"||!UUID.test(v)))return{error:"A valid "+k.replace("_"," ")+" is required."};}
 const invoice=optionalText(body,"supplier_invoice_number",100),support=optionalText(body,"supporting_reference",200);
 if(invoice.error||support.error)return{error:invoice.error??support.error};
 const supplier=typeof body.supplier_id==="string"?body.supplier_id.toLowerCase():null;
 const po=typeof body.purchase_order_id==="string"?body.purchase_order_id.toLowerCase():null;
 if(body.expense_type==="supplier_invoice"&&(!supplier||!invoice.data))return{error:"Supplier and supplier invoice number are required."};
 if(body.expense_type==="reimbursement"&&(supplier||po||invoice.data))return{error:"Reimbursements cannot be linked to suppliers or purchase orders."};
 if(body.expense_type==="direct"&&invoice.data)return{error:"Invoice number is only used for supplier invoices."};
 return{data:{reference_number:body.reference_number.trim(),expense_type:body.expense_type,category:body.category.trim(),description:body.description.trim(),expense_date:body.expense_date,due_date:typeof body.due_date==="string"&&body.due_date?body.due_date:null,amount:body.amount,currency_code:body.currency_code,supplier_id:supplier,purchase_order_id:po,...(body.budget_allocation_id!==undefined?{budget_allocation_id:typeof body.budget_allocation_id==="string"?body.budget_allocation_id.toLowerCase():null}:{}),supplier_invoice_number:invoice.data??null,supporting_reference:support.data??null}};
}
export function validateExpenseTransition(body:unknown):Result<{action:"submit"|"approve"|"reject"|"cancel";reason:string|null}>{
 if(!isRecord(body)||Object.keys(body).some(k=>!["action","reason"].includes(k)))return{error:"Invalid expense action."};
 if(body.action!=="submit"&&body.action!=="approve"&&body.action!=="reject"&&body.action!=="cancel")return{error:"Unsupported expense action."};
 if(body.reason!==undefined&&body.reason!==null&&(typeof body.reason!=="string"||body.reason.length>1000))return{error:"Reason must be at most 1,000 characters."};
 const reason=typeof body.reason==="string"?body.reason.trim():null;
 if(body.action==="reject"&&!reason)return{error:"A rejection reason is required."};
 return{data:{action:body.action,reason}};
}
export function validateExpensePayment(body:unknown):Result<{amount:string;currency_code:string;payment_date:string;payment_method:string;payment_reference:string;notes:string|null}>{
 if(!isRecord(body))return{error:"Invalid payment request."};
 const allowed=new Set(["amount","currency_code","payment_date","payment_method","payment_reference","notes"]);
 if(Object.keys(body).some(k=>!allowed.has(k)))return{error:"Unsupported payment field."};
 if(!validMoney(body.amount))return{error:"Enter a positive payment amount with no more than two decimal places."};
 if(typeof body.currency_code!=="string"||!/^[A-Z]{3}$/.test(body.currency_code))return{error:"Select a valid three-letter currency code."};
 if(!validDate(body.payment_date))return{error:"A valid payment date is required."};
 if(typeof body.payment_method!=="string"||!body.payment_method.trim()||body.payment_method.length>80)return{error:"Select a valid approved payment method."};
 if(typeof body.payment_reference!=="string"||!body.payment_reference.trim()||body.payment_reference.length>100)return{error:"A payment reference is required (maximum 100 characters)."};
 const notes=optionalText(body,"notes",500);if(notes.error)return{error:notes.error};
 return{data:{amount:body.amount,currency_code:body.currency_code,payment_date:body.payment_date,payment_method:body.payment_method,payment_reference:body.payment_reference.trim(),notes:notes.data??null}};
}
