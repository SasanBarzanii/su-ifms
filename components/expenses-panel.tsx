"use client";
import { localCalendarDate, utcCalendarDate } from "@/src/lib/calendar-date";

import { opsDirection, opsError, opsLocale, opsPolicyLabel, opsStatus, opsText } from "@/src/lib/operations-copy";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import OperationalRegistrySelect from "@/components/operational-registry-select";
import {type RegistryMeta} from "@/src/lib/operational-registry";
import {useCallback,useEffect,useRef,useState} from "react";
import ProcurementInvoiceMatchingPanel from "@/components/procurement-invoice-matching-panel";
import { invoiceMatchError } from "@/src/lib/procurement-invoice-text";
import { emptyExpensePolicyOptions, normalizeExpensePolicyOptions, type ExpensePolicyOption } from "@/src/lib/expense-policy-options";
import { useDatedPolicyOptions } from "@/src/lib/use-dated-policy-options";
import { ExpensePaymentCorrections } from "./expense-payment-corrections";

type Payment={id:string;amount:string;currency_code:string;payment_date:string;payment_method:string;payment_reference:string;settlement:{decision:"confirmed"|"failed";reference:string}|null;can_decide:boolean};
type Expense={id:string;reference_number:string;expense_type:string;category:string;description:string;expense_date:string;due_date:string|null;amount:string;net_amount:string|null;tax_and_fees:string|null;currency_code:string;supplier_invoice_number:string|null;purchase_order_id:string|null;status:string;rejection_reason:string|null;created_by:string;suppliers:{supplier_name:string;supplier_code:string}|null;expense_payments:Payment[]};
type AuditItem={action:string;description:string;created_at:string};
type Props={canCreate:boolean;canSubmit:boolean;canApprove:boolean;canReject:boolean;canCancel:boolean;canPay:boolean;canViewSuppliers:boolean;canViewAudit:boolean;language?:string};
const expenseText = {
 EN: {
  noPaymentMethods:"No approved payment methods are configured for this date.", purchaseOrder:"Purchase order", noOrder:"No purchase order", budgetAllocation:"Budget allocation ID", netAmount:"Amount before taxes and fees",
  charges:"Taxes and fees", pending:"Awaiting settlement", confirmed:"Settlement confirmed", failed:"Settlement failed",
  confirm:"Confirm settlement", fail:"Record failed settlement", reference:"Settlement evidence or failure reference", saved:"Settlement decision recorded.",
  errors:{expense_forbidden:"You do not have permission to perform this operation.",expense_independent:"A different user must perform this operation.",
   expense_order_financially_closed:"This purchase order is financially closed and cannot accept new linked invoices.",
   expense_approval_level:"The amount requires a higher-level approver.",expense_missing:"The record is unavailable.",expense_policy_required:"An approved, effective Expenses policy is required.",
   expense_transaction_retry:"Another financial update completed first. Refresh, review the remaining balance, and retry if appropriate.",expense_payment_invalid:"Check the payment date, amount and evidence.",expense_payment_balance:"The payment exceeds the available balance or the policy requires full payment.",
   expense_payment_duplicate:"This payment reference or settlement decision is already recorded.",expense_receipt_match:"The supplier invoice must fit the approved order and received amount.",
   expense_reimbursement_limit:"This claim exceeds the approved reimbursement limit.",expense_precision:"The amount does not meet the approved precision rule.",
   expense_evidence_required:"Supporting evidence is required.",expense_date_invalid:"The expense date cannot be in the future.",
   budget_policy_required:"An approved Budget Management policy is required.",budget_allocation_unavailable:"Choose an approved budget allocation.",
   budget_funds:"The available budget or commitment is insufficient.",budget_dimensions:"The allocation does not match the currency or fiscal year.",
   expense_failure:"The expense operation could not be completed."},
 },
 KU: {
  noPaymentMethods:"هیچ شێوازێکی پارەدانی پەسەندکراو بۆ ئەم بەروارە ڕێک نەخراوە.", purchaseOrder:"فەرمانی کڕین", noOrder:"بێ فەرمانی کڕین", budgetAllocation:"ناسنامەی تەرخانکراوی بودجە", netAmount:"بڕ پێش باج و تێچوو",
  charges:"باج و تێچوو", pending:"چاوەڕێی یەکلاییکردنەوە", confirmed:"یەکلاییکردنەوە پشتڕاست کرایەوە", failed:"یەکلاییکردنەوە سەرکەوتوو نەبوو",
  confirm:"پشتڕاستکردنەوە", fail:"تۆمارکردنی سەرنەکەوتن", reference:"بەڵگەی یەکلاییکردنەوە یان سەرنەکەوتن", saved:"بڕیاری یەکلاییکردنەوە تۆمار کرا.",
  errors:{expense_forbidden:"مۆڵەتی ئەم کردارەت نییە.",expense_independent:"بەکارهێنەرێکی جیاواز دەبێت ئەم کردارە بکات.",
   expense_order_financially_closed:"ئەم فەرمانی کڕینە لە ڕووی داراییەوە داخراوە و پسوولەی نوێی پەیوەندیدار وەرناگرێت.",
   expense_approval_level:"بڕەکە پەسەندکاری ئاستی بەرزتر پێویستە.",expense_missing:"تۆمارەکە بەردەست نییە.",expense_policy_required:"سیاسەتێکی پەسەندکراو و کاریگەر بۆ خەرجی پێویستە.",
   expense_transaction_retry:"نوێکردنەوەیەکی دارایی تر پێشتر تەواو بوو. لیستەکە نوێ بکەرەوە، باڵانسی ماوە بپشکنە و ئەگەر گونجاو بوو دووبارە هەوڵ بدەوە.",expense_payment_invalid:"بەروار و بڕ و بەڵگەی پارەدان بپشکنە.",expense_payment_balance:"پارەدان لە بڕی بەردەست زیاترە یان سیاسەت پارەدانی تەواو دەوێت.",
   expense_payment_duplicate:"بەڵگەی پارەدان یان بڕیاری یەکلاییکردنەوە پێشتر تۆمار کراوە.",expense_receipt_match:"پسوولەی دابینکەر دەبێت لەگەڵ فەرمانی پەسەندکراو و بڕی وەرگیراو بگونجێت.",
   expense_reimbursement_limit:"داواکاری لە سنووری پەسەندکراوی قەرەبوو زیاترە.",expense_precision:"بڕەکە لەگەڵ ڕێسای وردیی پەسەندکراو ناگونجێت.",
   expense_evidence_required:"بەڵگەی پشتگیری پێویستە.",expense_date_invalid:"بەرواری خەرجی نابێت لە داهاتوودا بێت.",
   budget_policy_required:"سیاسەتی پەسەندکراوی بودجە پێویستە.",budget_allocation_unavailable:"تەرخانکراوێکی پەسەندکراو هەڵبژێرە.",
   budget_funds:"بودجە یان پابەندی بەردەست بەس نییە.",budget_dimensions:"تەرخانکراوەکە لەگەڵ دراو یان ساڵی دارایی ناگونجێت.",
   expense_failure:"کرداری خەرجی تەواو نەبوو."},
 },
 AR: {
  noPaymentMethods:"لا توجد طرق دفع معتمدة مهيأة لهذا التاريخ.", purchaseOrder:"أمر الشراء", noOrder:"دون أمر شراء", budgetAllocation:"معرّف مخصص الموازنة", netAmount:"المبلغ قبل الضرائب والرسوم",
  charges:"الضرائب والرسوم", pending:"بانتظار التسوية", confirmed:"التسوية مؤكدة", failed:"فشلت التسوية",
  confirm:"تأكيد التسوية", fail:"تسجيل فشل التسوية", reference:"مرجع دليل التسوية أو الفشل", saved:"سُجّل قرار التسوية.",
  errors:{expense_forbidden:"ليست لديك صلاحية لهذه العملية.",expense_independent:"يجب أن ينفذ هذه العملية مستخدم آخر.",
   expense_order_financially_closed:"أمر الشراء هذا مقفل ماليًا ولا يقبل ربط فواتير جديدة به.",
   expense_approval_level:"يتطلب المبلغ معتمداً من مستوى أعلى.",expense_missing:"السجل غير متاح.",expense_policy_required:"تلزم سياسة مصروفات معتمدة وسارية.",
   expense_transaction_retry:"اكتمل تحديث مالي آخر أولاً. حدّث السجل وراجع الرصيد المتبقي ثم أعد المحاولة عند الاقتضاء.",expense_payment_invalid:"تحقق من تاريخ الدفع والمبلغ والدليل.",expense_payment_balance:"يتجاوز الدفع الرصيد أو تتطلب السياسة دفع المبلغ كاملاً.",
   expense_payment_duplicate:"سُجّل مرجع الدفع أو قرار التسوية سابقاً.",expense_receipt_match:"يجب أن تطابق فاتورة المورد الأمر المعتمد والمبلغ المستلم.",
   expense_reimbursement_limit:"تتجاوز المطالبة حد التعويض المعتمد.",expense_precision:"المبلغ يخالف قاعدة الدقة المعتمدة.",
   expense_evidence_required:"الوثائق الداعمة مطلوبة.",expense_date_invalid:"لا يمكن أن يكون تاريخ المصروف مستقبلياً.",
   budget_policy_required:"تلزم سياسة موازنة معتمدة.",budget_allocation_unavailable:"اختر مخصص موازنة معتمداً.",
   budget_funds:"المخصص أو الالتزام المتاح غير كافٍ.",budget_dimensions:"المخصص لا يطابق العملة أو السنة المالية.",
   expense_failure:"تعذر إتمام عملية المصروف."},
 },
} as const;
const today=utcCalendarDate;
export default function ExpensesPanel(p:Props){
 const t=expenseText[p.language as keyof typeof expenseText]??expenseText.EN;
 const [pagination,setPagination]=useState<RegistryMeta>(),[query,setQuery]=useState({q:"",status:"all",page:"1"}),[search,setSearch]=useState(""),[auditPaging,setAuditPaging]=useState<Record<string,RegistryMeta>>({});
 const [rows,setRows]=useState<Expense[]>([]),[audit,setAudit]=useState<Record<string,AuditItem[]>>({}),[auditOpen,setAuditOpen]=useState("");
 const [registerFailed,setRegisterFailed]=useState(false);
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(""),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [kind,setKind]=useState("direct"),[reject,setReject]=useState<{id:string;reason:string}|null>(null);
 const [payment,setPayment]=useState<{id:string;currency:string;amount:string;date:string;method:string;reference:string}|null>(null);
 const [form,setForm]=useState({reference_number:"",category:"",description:"",expense_date:localCalendarDate(),due_date:"",amount:"",currency_code:"",supplier_id:"",supplier_invoice_number:"",supporting_reference:"",purchase_order_id:"",budget_allocation_id:""});
 const requestId=useRef(0),queryRef=useRef(query),verifiedRows=useRef<Expense[]>([]);
 const auditGeneration=useRef(0);
 const [auditStatus,setAuditStatus]=useState<{id:string;page:number;state:"loading"|"ready"|"failed"}|null>(null);
 const load=useCallback(async()=>{
  const id=++requestId.current;
  try{
   setLoading(true);setRegisterFailed(false);verifiedRows.current=[];setRows([]);setPagination(undefined);setPayment(null);setReject(null);setAuditOpen("");setError("");
   const r=await fetch("/api/expenses?"+new URLSearchParams(queryRef.current),{cache:"no-store"}),d=await r.json();
   if(!r.ok||!Array.isArray(d.expenses))throw new Error(d.error||"Unable to load expense register.");
   if(id!==requestId.current)return;verifiedRows.current=d.expenses||[];setRows(verifiedRows.current);setPagination(d.pagination);
  }catch(e){if(id===requestId.current){setRegisterFailed(true);setRows([]);setPagination(undefined);setError(e instanceof Error?e.message:"Unable to load expenses.");}}
  finally{if(id===requestId.current)setLoading(false);}
 },[]);
 function updateQuery(next:typeof query){queryRef.current=next;setQuery(next);void load();}
 const invalidateRegister=useCallback(()=>{requestId.current++;},[]);
 useEffect(()=>{const timeoutId=window.setTimeout(()=>{void load();},0);return ()=>{window.clearTimeout(timeoutId);invalidateRegister();};},[load,invalidateRegister]);
 const draftPolicy=useDatedPolicyOptions("/api/expenses/policy-options",form.expense_date,p.canCreate,normalizeExpensePolicyOptions);
 const paymentPolicy=useDatedPolicyOptions("/api/expenses/policy-options",payment?.date??"",!!payment&&p.canPay,normalizeExpensePolicyOptions);
 const draftOptions=draftPolicy.options??emptyExpensePolicyOptions();
 const paymentOptions=paymentPolicy.options??emptyExpensePolicyOptions();
 const draftPolicyConfigured=!!draftPolicy.options&&draftOptions.categories.length>0&&draftOptions.currencies.length>0;
 const canCreateWithPolicy=draftPolicyConfigured&&draftOptions.categories.some(o=>o.value===form.category)&&draftOptions.currencies.some(o=>o.value===form.currency_code);
 const canRecordWithPolicy=!!paymentPolicy.options&&paymentOptions.payment_methods.some(o=>o.value===payment?.method);
 const policyStatus=(policy:typeof draftPolicy,empty:boolean)=>{
  if(policy.loading)return <p role="status" className="mt-2 text-xs text-slate-500">{opsText(p.language,"Loading approved policy options…")}</p>;
  if(policy.unavailable)return <p role="alert" className="mt-2 rounded border border-red-200 bg-red-50 p-2 text-xs text-red-800">{opsText(p.language,"Unable to load approved expense policy.")}</p>;
  if(empty)return <p role="status" className="mt-2 rounded border border-amber-200 bg-amber-50 p-2 text-xs text-amber-800">{opsText(p.language,"Expense categories and currencies must be configured and approved in Settings & Users → Institutional Configuration before creating records.")}</p>;
  return null;
 };
 async function create(event:React.FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy||!canCreateWithPolicy)return;setBusy("create");setError("");setNotice("");
  const body={...form,expense_type:kind,due_date:form.due_date||null,budget_allocation_id:form.budget_allocation_id||null,purchase_order_id:kind==="supplier_invoice"?form.purchase_order_id||null:null,supplier_id:kind==="reimbursement"?null:form.supplier_id||null,supplier_invoice_number:kind==="supplier_invoice"?form.supplier_invoice_number:null};
  try{const r=await fetch("/api/expenses",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to create record.");setNotice("Draft expense record created.");setForm(current=>current===form?{...current,reference_number:"",category:"",description:"",amount:"",supplier_invoice_number:"",supporting_reference:"",purchase_order_id:"",budget_allocation_id:""}:current);await load();}
  catch(e){setError(e instanceof Error?e.message:"Unable to create record.");}finally{setBusy("");}
 }
 async function act(id:string,action:string,reason?:string){
  if(busy||loading||!verifiedRows.current.some(row=>row.id===id))return;
  setBusy(id);setError("");setNotice("");
  try{const r=await fetch("/api/expenses/"+id+"/actions",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({action,reason})}),d=await r.json();if(!r.ok)throw new Error(d.error||"Action failed.");setNotice("Expense action completed.");setReject(null);await load();}
  catch(e){setError(e instanceof Error?e.message:"Unable to complete action.");}finally{setBusy("");}
 }
 async function loadAudit(id:string,page=1){
  const generation=++auditGeneration.current;setAuditStatus({id,page,state:"loading"});
  setAudit(old=>({...old,[id]:[]}));setAuditPaging(old=>{const next={...old};delete next[id];return next;});
  try{const r=await fetch("/api/expenses/"+id+"/audit-history?page="+page,{cache:"no-store"}),d=await r.json();
   if(generation!==auditGeneration.current)return;
   if(!r.ok||!Array.isArray(d.audit_history))throw new Error("Unable to load audit history.");
   setAudit(old=>({...old,[id]:d.audit_history}));setAuditPaging(old=>({...old,[id]:d.pagination}));setAuditStatus({id,page,state:"ready"});
  }catch{if(generation===auditGeneration.current)setAuditStatus({id,page,state:"failed"});}
 }
 async function showAudit(id:string){if(auditOpen===id){auditGeneration.current++;setAuditStatus(null);setAuditOpen("");return;}setAuditOpen(id);await loadAudit(id);}
 async function pay(event:React.FormEvent<HTMLFormElement>){
  event.preventDefault();if(busy||loading||!payment||!verifiedRows.current.some(row=>row.id===payment.id)||!canRecordWithPolicy)return;setBusy(payment.id);setError("");setNotice("");
  try{const r=await fetch("/api/expenses/"+payment.id+"/payments",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({amount:payment.amount,currency_code:payment.currency,payment_date:payment.date,payment_method:payment.method,payment_reference:payment.reference})}),d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to record payment.");setNotice("Payment record saved. This does not initiate a bank transfer.");setPayment(current=>current===payment?null:current);await load();}
  catch(e){setError(e instanceof Error?e.message:"Unable to record payment.");}finally{setBusy("");}
 }
 async function decidePayment(event:React.FormEvent<HTMLFormElement>,expenseId:string,paymentId:string){
  event.preventDefault();
  if(busy||loading||!verifiedRows.current.some(row=>row.id===expenseId))return;
  const {submitter}=event.nativeEvent as SubmitEvent;
  if(!(submitter instanceof HTMLButtonElement))return;
  const reference=new FormData(event.currentTarget).get("reference");
  setBusy(paymentId);setError("");setNotice("");
  try{
   const response=await fetch(`/api/expenses/${expenseId}/payments/${paymentId}/decision`,{method:"POST",headers:{"Content-Type":"application/json"},
    body:JSON.stringify({decision:submitter.value,reference})});
   if(!response.ok)throw new Error((await response.json()).error);
   setNotice("settlement");await load();
  }catch(e){setError(e instanceof Error?e.message:"expense_failure");}
  finally{setBusy("");}
 }
 const optionLabel=(x:ExpensePolicyOption)=>opsPolicyLabel(p.language, x);
 const typeLabel=(type:string)=>opsText(p.language, type==="direct"?"Direct university expense":type==="supplier_invoice"?"Supplier invoice / payable":"Employee reimbursement");
 const status=(s:string)=>s==="approved"?"bg-emerald-100 text-emerald-800":s==="submitted"?"bg-blue-100 text-blue-800":s==="rejected"||s==="cancelled"?"bg-red-100 text-red-800":"bg-amber-100 text-amber-800";
 return <div dir={opsDirection(p.language)} lang={opsLocale(p.language)} className="space-y-6">
  <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
   {([["Matching records",pagination?.total??rows.length],["Awaiting approval on page",rows.filter(x=>x.status==="submitted").length],["Approved payables on page",rows.filter(x=>x.status==="approved").length],["Payment records on page",rows.reduce((n,x)=>n+x.expense_payments.length,0)]] as const).map(([label,value])=><div key={String(label)} className="rounded-xl border border-slate-200 bg-white p-5"><p className="text-sm text-slate-500">{opsText(p.language, label)}</p><p className="mt-2 text-2xl font-bold text-[#10294b]">{loading||registerFailed?"—":value}</p></div>)}
  </div>
  {error&&<div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{invoiceMatchError(error,p.language)??t.errors[error as keyof typeof t.errors]??opsError(p.language, error, "Unable to complete action.")}</div>}
  {notice&&<div role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{notice === "settlement" ? t.saved : notice === "Draft expense record created." ? opsText(p.language, "Draft expense record created.") : notice === "Expense action completed." ? opsText(p.language, "Expense action completed.") : opsText(p.language, "Payment record saved. This does not initiate a bank transfer.")}</div>}
  {p.canCreate&&<section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
   <h3 className="font-bold text-[#10294b]">{opsText(p.language, "Create expenditure record")}</h3><p className="mt-1 text-xs text-slate-500">{opsText(p.language, "Every new record begins as a draft. Submission, approval and payment are separate controlled actions.")}</p>{policyStatus(draftPolicy,!!draftPolicy.options&&!draftPolicyConfigured)}
   <form onSubmit={create} className="mt-4 grid gap-3 md:grid-cols-2">
    <label className="text-sm">{opsText(p.language, "Record type")}<select value={kind} onChange={e=>setKind(e.target.value)} className="mt-1 w-full rounded-md border p-2"><option value="direct">{opsText(p.language, "Direct university expense")}</option><option value="supplier_invoice" disabled={!p.canViewSuppliers}>{opsText(p.language, "Supplier invoice / payable")}{!p.canViewSuppliers? " · " + opsText(p.language, "procurement access required") : ""}</option><option value="reimbursement">{opsText(p.language, "Employee reimbursement")}</option></select></label>
    <label className="text-sm">{opsText(p.language, "Reference number")}<input required maxLength={50} value={form.reference_number} onChange={e=>setForm({...form,reference_number:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
    <label className="text-sm">{opsText(p.language, "Expense category")}<select required value={form.category} onChange={e=>setForm({...form,category:e.target.value})} disabled={!!busy||draftPolicy.loading||draftOptions.categories.length===0} className="mt-1 w-full rounded-md border p-2"><option value="">{opsText(p.language, "Select an approved category")}</option>{draftOptions.categories.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label>
    <label className="text-sm">{t.netAmount}<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={form.amount} onChange={e=>setForm({...form,amount:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
    <label className="text-sm">{opsText(p.language, "Currency")}<select required value={form.currency_code} onChange={e=>setForm({...form,currency_code:e.target.value,purchase_order_id:""})} disabled={!!busy||draftPolicy.loading||draftOptions.currencies.length===0} className="mt-1 w-full rounded-md border p-2"><option value="">{opsText(p.language, "Select an approved currency")}</option>{draftOptions.currencies.map(x=><option key={x.value} value={x.value}>{x.value} — {optionLabel(x)}</option>)}</select></label>
    <label className="text-sm">{opsText(p.language, "Expense date")}<input required type="date" value={form.expense_date} onChange={e=>{draftPolicy.invalidate();setForm({...form,expense_date:e.target.value,category:"",currency_code:"",purchase_order_id:"",budget_allocation_id:""});}} className="mt-1 w-full rounded-md border p-2"/></label>
    <label className="text-sm">{opsText(p.language, "Due date (optional)")}<input type="date" value={form.due_date} onChange={e=>setForm({...form,due_date:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
    {kind!=="reimbursement"&&<OperationalRegistrySelect endpoint="/api/procurement/suppliers?state=active" field="suppliers" kind="supplier" label={opsText(p.language,"Supplier")} emptyLabel={opsText(p.language,"No supplier selected")} value={form.supplier_id} onChange={supplier_id=>setForm({...form,supplier_id,purchase_order_id:""})} language={p.language} disabled={!p.canViewSuppliers}/>}
    {kind==="supplier_invoice"&&<label className="text-sm">{opsText(p.language, "Supplier invoice number")}<input required maxLength={100} value={form.supplier_invoice_number} onChange={e=>setForm({...form,supplier_invoice_number:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>}
    {kind==="supplier_invoice"&&<OperationalRegistrySelect key={form.supplier_id+form.currency_code} endpoint={"/api/procurement/purchase-orders?"+new URLSearchParams({supplier_id:form.supplier_id,currency:form.currency_code,status:"eligible"})} field="purchase_orders" kind="order" label={t.purchaseOrder} emptyLabel={t.noOrder} value={form.purchase_order_id} onChange={purchase_order_id=>setForm({...form,purchase_order_id})} language={p.language} disabled={!p.canViewSuppliers||!form.supplier_id||!form.currency_code}/>}
    <label className="text-sm">{t.budgetAllocation}<input dir="ltr" value={form.budget_allocation_id} onChange={e=>setForm({...form,budget_allocation_id:e.target.value})} className="mt-1 w-full rounded border p-2" /></label>
    <label className="text-sm md:col-span-2">{opsText(p.language, "Description")}<textarea required maxLength={2000} rows={2} value={form.description} onChange={e=>setForm({...form,description:e.target.value})} className="mt-1 w-full rounded-md border p-2"/></label>
    <label className="text-sm md:col-span-2">{draftOptions.require_supporting_document?opsText(p.language, "Supporting voucher / document reference (required)"):opsText(p.language, "Supporting voucher / document reference")}<input maxLength={200} value={form.supporting_reference} onChange={e=>setForm({...form,supporting_reference:e.target.value})} required={Boolean(draftOptions.require_supporting_document)} placeholder={opsText(p.language, "Enter an existing internal reference; file upload is not enabled yet")} className="mt-1 w-full rounded-md border p-2"/></label>
    <div className="md:col-span-2"><button disabled={!!busy||!canCreateWithPolicy} className="rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white disabled:opacity-50">{busy==="create"?opsText(p.language, "Saving…"):opsText(p.language, "Save draft")}</button></div>
   </form>
   {kind==="reimbursement"&&<p className="mt-2 text-xs text-slate-500">{opsText(p.language, "A reimbursement draft is attributed to the signed-in claimant. A claimant cannot approve their own record.")}</p>}
  </section>}
  {reject&&<form onSubmit={e=>{e.preventDefault();void act(reject.id,"reject",reject.reason);}} className="rounded-xl border border-red-200 bg-white p-4"><label className="block text-sm font-semibold">{opsText(p.language, "Rejection reason")}<textarea required maxLength={1000} value={reject.reason} onChange={e=>setReject({...reject,reason:e.target.value})} className="mt-2 w-full rounded-md border p-2"/></label><div className="mt-2 flex gap-2"><button disabled={!!busy} className="rounded bg-red-700 px-4 py-2 text-sm text-white">{opsText(p.language, "Confirm rejection")}</button><button type="button" onClick={()=>setReject(null)} className="rounded border px-4 py-2 text-sm">{opsText(p.language, "Cancel")}</button></div></form>}
  {payment&&<form onSubmit={pay} className="rounded-xl border border-slate-200 bg-white p-4"><h3 className="font-bold text-[#10294b]">{opsText(p.language, "Record payment")}</h3><p className="text-xs text-slate-500">{opsText(p.language, "Records a payment already made; this does not move money.")}</p><p className="text-xs text-slate-500">{p.language==="KU"?"ڕێکەوتی بنەڕەتی بە کاتی UTC ـە؛ ڕێکەوتی بەڵگەی پارەدان بپشکنە.":p.language==="AR"?"التاريخ الافتراضي بحسب UTC؛ تحقّق من تاريخ مستند الدفع.":"The default date is UTC; verify the date on the payment evidence."}</p>{policyStatus(paymentPolicy,false)}{paymentPolicy.options&&paymentOptions.payment_methods.length===0&&<p role="status" className="mt-2 text-xs text-amber-800">{t.noPaymentMethods}</p>}<div className="mt-3 grid gap-3 md:grid-cols-2"><label className="text-sm">{opsText(p.language, "Amount")}<input required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" value={payment.amount} onChange={e=>setPayment({...payment,amount:e.target.value})} className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">{opsText(p.language, "Payment date")}<input required type="date" value={payment.date} onChange={e=>{paymentPolicy.invalidate();setPayment({...payment,date:e.target.value,method:""});}} className="mt-1 w-full rounded border p-2"/></label><label className="text-sm">{opsText(p.language, "Method")}<select required value={payment.method} onChange={e=>setPayment({...payment,method:e.target.value})} disabled={!!busy||paymentPolicy.loading||paymentOptions.payment_methods.length===0} className="mt-1 w-full rounded border p-2"><option value="">{opsText(p.language, "Select an approved payment method")}</option>{paymentOptions.payment_methods.map(x=><option key={x.value} value={x.value}>{optionLabel(x)}</option>)}</select></label><label className="text-sm">{opsText(p.language, "Payment reference")}<input required maxLength={100} value={payment.reference} onChange={e=>setPayment({...payment,reference:e.target.value})} className="mt-1 w-full rounded border p-2"/></label></div><div className="mt-3 flex gap-2"><button disabled={!!busy||!canRecordWithPolicy} className="rounded bg-[#10294b] px-4 py-2 text-sm text-white">{opsText(p.language, "Save payment")}</button><button type="button" onClick={()=>{paymentPolicy.invalidate();setPayment(null);}} className="rounded border px-4 py-2 text-sm">{opsText(p.language, "Cancel")}</button></div></form>}
  <section className="rounded-xl border border-slate-200 bg-white shadow-sm"><div className="border-b p-5"><h3 className="font-bold text-[#10294b]">{opsText(p.language, "Expense register")}</h3><p className="mt-1 text-xs text-slate-500">{opsText(p.language, "Amounts remain in original currency; no conversion is inferred.")}</p><form onSubmit={e=>{e.preventDefault();updateQuery({...queryRef.current,q:search,page:"1"})}} className="mt-3 flex flex-wrap items-end gap-2"><label>{opsText(p.language,"Search expenses")}<input value={search} onChange={e=>setSearch(e.target.value)} className="ml-2 rounded border p-2" /></label><label>{opsText(p.language,"Status")}<select value={query.status} onChange={e=>updateQuery({...queryRef.current,status:e.target.value,page:"1"})} className="ml-2 rounded border p-2"><option value="all">{opsText(p.language,"All")}</option>{["draft","submitted","approved","rejected","cancelled"].map(status=><option key={status} value={status}>{opsStatus(p.language,status)}</option>)}</select></label><button className="rounded border p-2">{opsText(p.language,"Search")}</button></form></div>
   {loading?<p className="p-6 text-sm text-slate-500">{opsText(p.language, "Loading expense records…")}</p>:registerFailed?null:rows.length===0?<p className="p-8 text-center text-sm text-slate-500">{opsText(p.language, "No expense records have been created yet.")}</p>:<div className="divide-y">{rows.map(row=><article key={row.id} className="p-4 md:p-5">
    <div className="flex flex-wrap items-start justify-between gap-3"><div><p className="font-semibold text-[#10294b]">{row.reference_number} · {["direct","supplier_invoice","reimbursement"].includes(row.expense_type) ? typeLabel(row.expense_type) : row.expense_type}</p><p className="mt-1 text-sm text-slate-600"><bdi>{row.category}</bdi> · <bdi>{row.description}</bdi></p><p className="mt-1 text-xs text-slate-500">{row.suppliers?.supplier_name??(row.expense_type === "reimbursement" ? opsText(p.language, "Employee reimbursement") : opsText(p.language, "No supplier"))} · {row.expense_date}{row.supplier_invoice_number? <> · {opsText(p.language, "Invoice")} <bdi>{row.supplier_invoice_number}</bdi></> : null}</p></div><div className="text-end"><p className="font-bold tabular-nums text-[#10294b]">{row.currency_code} {row.amount}</p><span className={"mt-1 inline-block rounded-full px-2 py-1 text-xs font-semibold "+status(row.status)}>{opsStatus(p.language, row.status)}</span></div></div>
    {row.tax_and_fees&&<p className="text-xs text-slate-600">{t.charges} <bdi>{row.tax_and_fees} {row.currency_code}</bdi></p>}
    {row.rejection_reason&&<p className="mt-2 text-sm text-red-700">{opsText(p.language, "Rejection reason:")} {row.rejection_reason}</p>}
    {row.expense_type==="supplier_invoice"&&row.purchase_order_id&&<ProcurementInvoiceMatchingPanel key={row.status} expenseId={row.id} language={p.language} />}
    <p className="mt-2 text-xs text-slate-500">{opsText(p.language, "Payment records:")} {row.expense_payments.length}</p>
    <div className="mt-3 flex flex-wrap gap-2">
     {row.status==="draft"&&p.canSubmit&&<button disabled={!!busy} onClick={()=>void act(row.id,"submit")} className="rounded border px-3 py-1.5 text-xs font-semibold">{opsText(p.language, "Submit")}</button>}
     {row.status==="rejected"&&p.canSubmit&&<button disabled={!!busy} onClick={()=>void act(row.id,"submit")} className="rounded border px-3 py-1.5 text-xs font-semibold">{opsText(p.language, "Resubmit")}</button>}
     {row.status==="submitted"&&p.canApprove&&<button disabled={!!busy} onClick={()=>void act(row.id,"approve")} className="rounded bg-emerald-700 px-3 py-1.5 text-xs font-semibold text-white">{opsText(p.language, "Approve")}</button>}
     {row.status==="submitted"&&p.canReject&&<button disabled={!!busy} onClick={()=>setReject({id:row.id,reason:""})} className="rounded border border-red-300 px-3 py-1.5 text-xs font-semibold text-red-700">{opsText(p.language, "Reject")}</button>}
     {["draft","submitted","rejected"].includes(row.status)&&p.canCancel&&<button disabled={!!busy} onClick={()=>void act(row.id,"cancel")} className="rounded border px-3 py-1.5 text-xs font-semibold">{opsText(p.language, "Cancel")}</button>}
     {row.status==="approved"&&p.canPay&&<button disabled={!!busy} onClick={()=>{paymentPolicy.invalidate();setPayment({id:row.id,currency:row.currency_code,amount:"",date:today(),method:"",reference:""});}} className="rounded bg-[#10294b] px-3 py-1.5 text-xs font-semibold text-white">{opsText(p.language, "Record payment")}</button>}
    </div>
    {p.canViewAudit&&<div className="mt-3"><button type="button" onClick={()=>void showAudit(row.id)} className="text-xs font-semibold text-[#10294b] underline">{opsText(p.language, auditOpen === row.id ? "Hide audit history" : "View audit history")}</button>{auditOpen===row.id&&<>{auditStatus?.id===row.id&&auditStatus.state==="loading"&&<p role="status" className="text-xs">{p.language==="KU"?"بارکردنی مێژووی وردبینی…":p.language==="AR"?"جارٍ تحميل سجل التدقيق…":"Loading audit history…"}</p>}{auditStatus?.id===row.id&&auditStatus.state==="failed"&&<p role="alert" className="text-xs">{opsText(p.language,"Unable to load audit history.")} <button type="button" className="underline" onClick={()=>void loadAudit(row.id,auditStatus.page)}>{p.language==="KU"?"دووبارە هەوڵ بدە":p.language==="AR"?"إعادة المحاولة":"Retry"}</button></p>}<ul className="mt-2 space-y-1 text-xs text-slate-500">{(auditStatus?.id===row.id&&auditStatus.state==="ready"?audit[row.id]??[]:[]).map((item,i)=><li key={i}>{new Date(item.created_at).toLocaleString(opsLocale(p.language))} · {item.description}</li>)}</ul><OperationalRegistryPager meta={auditStatus?.id===row.id&&auditStatus.state==="ready"?auditPaging[row.id]:undefined} language={p.language} onPage={n=>void loadAudit(row.id,n)}/></>}</div>}
    {row.expense_payments.length>0&&<details className="mt-3 text-xs"><summary className="cursor-pointer font-semibold text-slate-600">{opsText(p.language, "Payment history")} ({row.expense_payments.length})</summary><ul className="mt-2 space-y-1">{row.expense_payments.map(x=><li key={x.id}><bdi>{x.payment_date} · {x.currency_code} {x.amount} · {x.payment_method} · {x.payment_reference}</bdi> · {x.settlement?t[x.settlement.decision]:t.pending}
      {x.settlement&&<span> · <bdi>{x.settlement.reference}</bdi></span>}
      {x.can_decide&&<form onSubmit={event=>decidePayment(event,row.id,x.id)} className="my-2 flex flex-wrap items-end gap-2">
       <label>{t.reference}<input name="reference" required maxLength={160} className="mt-1 block rounded border p-2" /></label>
       <button value="confirmed" disabled={!!busy} className="rounded border px-3 py-2">{t.confirm}</button>
       <button value="failed" disabled={!!busy} className="rounded border px-3 py-2">{t.fail}</button>
      </form>}
      {x.settlement?.decision==="confirmed"&&<ExpensePaymentCorrections expenseId={row.id} paymentId={x.id} currency={x.currency_code}
        language={p.language} onPaymentChanged={load} />}
      </li>)}</ul></details>}
   </article>)}</div>}
   <div className="p-4"><OperationalRegistryPager meta={pagination} language={p.language} loading={loading} onPage={n=>updateQuery({...queryRef.current,page:String(n)})}/></div>
  </section>
 </div>;
}
