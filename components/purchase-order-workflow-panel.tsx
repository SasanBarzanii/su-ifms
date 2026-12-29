"use client";

import { useRef, useState, type FormEvent } from "react";

type Line = { id: string; description: string; unit: string; quantity: string; unit_price: string; remaining: string; gross_amount: string };
type Action = "save_lines" | "submit" | "approve" | "reject" | "cancel" | "receive" | "request_close" | "approve_close" | "reject_close";
type FinancialClose = {
  id: string; reference: string; evidence: string; mine: boolean;
  requested_at: string; decision: "approved" | "rejected" | null; decision_reference: string | null;
  decided_at: string | null; remaining: string; invoice_total: string; release_event_id: string | null;
};
type Order = {
  id: string; number: string; currency: string; status: "draft" | "submitted" | "approved" | "completed" | "cancelled"; total: string | null;
  maker: boolean; submitter: boolean; approver: boolean; payment_terms: string | null; allocation_id: string | null;
  lines: Line[]; terms_options: { value: string; label_en?: string; label_ku?: string; label_ar?: string }[];
  events: { action: Action; reference: string | null; occurred_at: string; version: number | null }[];
  financial_closes?: FinancialClose[];
  receipts: { id: string; reference: string; evidence: string | null; received_on: string }[];
};
type EditableLine = { key: string; description: string; unit: string; quantity: string; unit_price: string };

const words = {
  EN: {
    title: "Purchase order workflow", purchaseOrder: "Purchase order", open: "Open order", busy: "Working…", description: "Description", unit: "Unit",
    quantity: "Quantity", price: "Unit price", remaining: "Quantity outstanding", total: "Total", terms: "Payment terms", allocation: "Budget allocation ID",
    add: "Add line", remove: "Remove", reference: "Reference", receiptDate: "Receipt date", evidence: "Receipt evidence", history: "Order history", receipts: "Receipts",
    dirty: "Save or discard your draft changes before submitting this order.", discard: "Discard unsaved changes", saved: "The operation was saved.", savedRefresh: "The operation was saved, but refreshing the order failed. Reopen the order before taking another action.",
    actions: { save_lines: "Save lines", submit: "Submit", approve: "Approve", reject: "Reject", cancel: "Cancel order", receive: "Record receipt",
      request_close: "Request financial closure", approve_close: "Approve closure", reject_close: "Reject closure" },
    closeTitle: "Financial closure", closeHelp: "Request closure after all goods are received and every invoice is matched and resolved. Closure releases any unused commitment; it does not pay invoices.",
    closeEvidence: "Reconciliation evidence reference", closePending: "Awaiting decision", closeApproved: "Financially closed", closeRejected: "Closure rejected",
    closeInvoiceTotal: "Approved invoice total", closeResidual: "Commitment to release", closeReleased: "Commitment released",

    states: { draft: "Draft", submitted: "Submitted", approved: "Approved", completed: "Received in full", cancelled: "Cancelled" },
    errors: {
      procurement_close_receiving: "Receive all ordered quantities before requesting financial closure.",
      procurement_close_pending_invoices: "Approve matched invoices or cancel unresolved invoice records before closing.",
      procurement_close_unmatched: "Match the full accepted quantity on each receipt to approved invoices before closing.",
      procurement_close_budget_mismatch: "The commitment and invoice budget events do not reconcile. Review the linked budget records.",
      procurement_close_conflict: "A closure request already exists or this reference has already been used.",
      procurement_close_changed: "The financial evidence changed. Reject this request and submit a new review.",
      procurement_forbidden: "You do not have permission for this purchase order operation.", procurement_missing: "The purchase order is unavailable.",
      procurement_lines: "Add eligible purchase order lines and quantities.", procurement_terms: "Choose approved payment terms effective on the order date.",
      procurement_precision: "Check the quantities, prices and approved precision rule.", procurement_transition: "The order status, reference or date does not allow this operation.",
      procurement_policy_required: "Approved Procurement options and workflow policies are required.", procurement_supplier: "The supplier does not meet the approved requirements.",
      procurement_independent: "A different user with the required permission must perform this action.",
      procurement_duplicate_receipt: "A receipt with this reference already exists.", procurement_receipt_quantity: "The receipt exceeds the outstanding quantities or the policy requires a full receipt.",
      procurement_evidence: "Enter the required receipt evidence.", procurement_invalid: "Check the purchase order fields.",
      budget_policy_required: "An effective Budget Management policy is required.", budget_allocation_unavailable: "Select an approved budget allocation in this currency.",
      budget_dimensions: "The budget allocation does not cover the order date.", budget_funds: "Insufficient budget funds.",
      requisition_policy_required: "An approved purchase requisition policy is required.",
      requisition_required: "Link an approved purchase requisition before submitting.",
      requisition_incompatible: "The order exceeds the quantities or differs from the requisition category or currency.",
      procurement_transaction_retry:"Another purchase-order update completed first. Refresh and review the remaining quantities before retrying.",
      procurement_failure: "The purchase order could not be processed.",
    },
  },
  KU: {
    title: "کاری فەرمانی کڕین", purchaseOrder: "فەرمانی کڕین", open: "کردنەوەی فەرمان", busy: "چاوەڕوان بە…", description: "وەسف", unit: "یەکە",
    quantity: "بڕ", price: "نرخی یەکە", remaining: "بڕی ماوە", total: "کۆی گشتی", terms: "مەرجەکانی پارەدان", allocation: "ناسنامەی تەرخانکراوی بودجە",
    add: "زیادکردنی هێڵ", remove: "لابردن", reference: "بەڵگە", receiptDate: "بەرواری وەرگرتن", evidence: "بەڵگەی وەرگرتن", history: "مێژووی فەرمان", receipts: "وەرگرتنەکان",
    dirty: "پێش پێشکەشکردنی فەرمانەکە گۆڕانکارییەکانی ڕەشنووسەکە پاشەکەوت بکە یان هەڵیانبوەشێنەوە.", discard: "هەڵوەشاندنەوەی گۆڕانکارییە پاشەکەوت‌نەکراوەکان", saved: "کردارەکە پاشەکەوت کرا.", savedRefresh: "کردارەکە پاشەکەوت کرا، بەڵام نوێکردنەوەی فەرمان سەرکەوتوو نەبوو. پێش کردارێکی تر فەرمانەکە بکەرەوە.",
    actions: { save_lines: "پاشەکەوتکردنی هێڵەکان", submit: "پێشکەشکردن", approve: "پەسەندکردن", reject: "ڕەتکردنەوە", cancel: "هەڵوەشاندنەوەی فەرمان", receive: "تۆمارکردنی وەرگرتن",
      request_close: "داوای داخستنی دارایی", approve_close: "پەسەندکردنی داخستن", reject_close: "ڕەتکردنەوەی داخستن" },
    closeTitle: "داخستنی دارایی", closeHelp: "دوای وەرگرتنی هەموو کاڵاکان و هاوتاکردن و یەکلاییکردنەوەی هەموو پسوولەکان، داوای داخستن بکە. داخستن پابەندیی بەکارنەهاتووی بودجە ئازاد دەکات، بەڵام پارەی پسوولەکان نادات.",
    closeEvidence: "ژمارەی بەڵگەی هاوتاکردن", closePending: "چاوەڕێی بڕیارە", closeApproved: "لە ڕووی داراییەوە داخراوە", closeRejected: "داخستن ڕەت کرایەوە",
    closeInvoiceTotal: "کۆی پسوولە پەسەندکراوەکان", closeResidual: "پابەندیی ئازادکراو لە کاتی داخستن", closeReleased: "پابەندیی ئازادکراو",

    states: { draft: "ڕەشنووس", submitted: "پێشکەشکراو", approved: "پەسەندکراو", completed: "بە تەواوی وەرگیراوە", cancelled: "هەڵوەشێنراوەتەوە" },
    errors: {
      procurement_close_receiving: "پێش داواکردنی داخستنی دارایی هەموو بڕە داواکراوەکان وەربگرە.",
      procurement_close_pending_invoices: "پێش داخستن پسوولە هاوتاکراوەکان پەسەند بکە یان تۆمارە هەڵنەبژێردراوەکان هەڵبوەشێنەوە.",
      procurement_close_unmatched: "پێش داخستن هەموو بڕە وەرگیراوەکانی هەر بەڵگەیەک لەگەڵ پسوولە پەسەندکراوەکان هاوتا بکە.",
      procurement_close_budget_mismatch: "پابەندیی بودجە لەگەڵ تۆمارە داراییەکانی پسوولە هاوتا نییە. تۆمارەکانی بودجە بپشکنە.",
      procurement_close_conflict: "داواکاریی داخستن هەیە یان ئەم ژمارەی بەڵگەیە پێشتر بەکارهاتووە.",
      procurement_close_changed: "بەڵگەی دارایی گۆڕاوە. ئەم داواکارییە ڕەت بکەوە و داواکارییەکی نوێ بنێرە.",
      procurement_forbidden: "مۆڵەتی ئەم کاری فەرمانی کڕینەت نییە.", procurement_missing: "فەرمانی کڕین بەردەست نییە.",
      procurement_lines: "هێڵ و بڕی دروستی فەرمانی کڕین زیاد بکە.", procurement_terms: "مەرجی پارەدانی پەسەندکراو لە بەرواری فەرمان هەڵبژێرە.",
      procurement_precision: "بڕ، نرخ و ڕێسای وردیی پەسەندکراو بپشکنە.", procurement_transition: "دۆخ، بەڵگە یان بەرواری فەرمان ڕێ بە کردارەکە نادات.",
      procurement_policy_required: "ڕێکخستن و سیاسەتی پەسەندکراوی کڕین پێویستن.", procurement_supplier: "دابینکەر مەرجە پەسەندکراوەکان جێبەجێ ناکات.",
      procurement_independent: "بەکارهێنەرێکی جیاواز بە مۆڵەتی پێویست دەبێت ئەم کردارە بکات.",
      procurement_duplicate_receipt: "وەرگرتنێک بەم بەڵگەیە پێشتر هەیە.", procurement_receipt_quantity: "بڕی وەرگرتن لە ماوە زیاترە یان سیاسەت وەرگرتنی تەواو دەوێت.",
      procurement_evidence: "بەڵگەی پێویستی وەرگرتن بنووسە.", procurement_invalid: "خانەکانی فەرمانی کڕین بپشکنە.",
      budget_policy_required: "سیاسەتی کاریگەری بودجە پێویستە.", budget_allocation_unavailable: "تەرخانکراوی پەسەندکراو بەم دراوە هەڵبژێرە.",
      budget_dimensions: "تەرخانکراوی بودجە بەرواری فەرمان ناگرێتەوە.", budget_funds: "پارەی بودجە بەس نییە.",
      requisition_policy_required: "سیاسەتی پەسەندکراوی داواکاریی کڕین پێویستە.",
      requisition_required: "پێش پێشکەشکردن داواکارییەکی پەسەندکراو ببەستەوە.",
      requisition_incompatible: "فەرمان زیاترە لە بڕەکان یان پۆل یان دراوەکەی جیاوازە.",
      procurement_transaction_retry:"نوێکردنەوەیەکی تری فەرمانی کڕین پێشتر تەواو بوو. لیستەکە نوێ بکەرەوە و بڕە ماوەکان بپشکنە پاشان دووبارە هەوڵ بدەوە.",
      procurement_failure: "کاری فەرمانی کڕین تەواو نەبوو.",
    },
  },
  AR: {
    title: "سير عمل أمر الشراء", purchaseOrder: "أمر الشراء", open: "فتح الأمر", busy: "جارٍ التنفيذ…", description: "الوصف", unit: "الوحدة",
    quantity: "الكمية", price: "سعر الوحدة", remaining: "الكمية المتبقية", total: "الإجمالي", terms: "شروط الدفع", allocation: "معرّف مخصص الموازنة",
    add: "إضافة بند", remove: "إزالة", reference: "المرجع", receiptDate: "تاريخ الاستلام", evidence: "دليل الاستلام", history: "سجل الأمر", receipts: "عمليات الاستلام",
    dirty: "احفظ تغييرات المسودة أو تراجع عنها قبل تقديم هذا الأمر.", discard: "تجاهل التغييرات غير المحفوظة", saved: "تم حفظ العملية.", savedRefresh: "تم حفظ العملية، لكن تعذر تحديث الأمر. أعد فتح الأمر قبل تنفيذ إجراء آخر.",
    actions: { save_lines: "حفظ البنود", submit: "تقديم", approve: "اعتماد", reject: "رفض", cancel: "إلغاء الأمر", receive: "تسجيل الاستلام",
      request_close: "طلب الإقفال المالي", approve_close: "اعتماد الإقفال", reject_close: "رفض الإقفال" },
    closeTitle: "الإقفال المالي", closeHelp: "اطلب الإقفال بعد استلام جميع الأصناف ومطابقة جميع الفواتير والبتّ فيها. يحرّر الإقفال الالتزام غير المستخدم ولا يسدد الفواتير.",
    closeEvidence: "مرجع مستند المطابقة", closePending: "بانتظار القرار", closeApproved: "مقفل ماليًا", closeRejected: "رُفض الإقفال",
    closeInvoiceTotal: "إجمالي الفواتير المعتمدة", closeResidual: "الالتزام المقرر تحريره", closeReleased: "الالتزام المحرّر",

    states: { draft: "مسودة", submitted: "مقدّم", approved: "معتمد", completed: "مستلم بالكامل", cancelled: "ملغى" },
    errors: {
      procurement_close_receiving: "استلم كل الكميات المطلوبة قبل طلب الإقفال المالي.",
      procurement_close_pending_invoices: "اعتمد الفواتير المطابقة أو ألغِ سجلات الفواتير غير المحسومة قبل الإقفال.",
      procurement_close_unmatched: "طابق كل الكميات المقبولة في كل إيصال استلام مع فواتير معتمدة قبل الإقفال.",
      procurement_close_budget_mismatch: "الالتزام وحركات الموازنة المرتبطة بالفواتير لا تتطابق. راجع سجلات الموازنة المرتبطة.",
      procurement_close_conflict: "يوجد طلب إقفال قائم أو سبق استخدام هذا المرجع.",
      procurement_close_changed: "تغيّرت الأدلة المالية. ارفض هذا الطلب وقدّم طلبًا جديدًا.",
      procurement_forbidden: "ليست لديك صلاحية لهذه العملية على أمر الشراء.", procurement_missing: "أمر الشراء غير متاح.",
      procurement_lines: "أضف بنوداً وكميات صالحة لأمر الشراء.", procurement_terms: "اختر شروط دفع معتمدة وسارية في تاريخ الأمر.",
      procurement_precision: "تحقق من الكميات والأسعار وقاعدة الدقة المعتمدة.", procurement_transition: "حالة الأمر أو مرجعه أو تاريخه لا يسمح بهذه العملية.",
      procurement_policy_required: "تلزم خيارات وسياسة سير عمل معتمدة للمشتريات.", procurement_supplier: "المورد لا يستوفي المتطلبات المعتمدة.",
      procurement_independent: "يجب أن ينفذ هذه العملية مستخدم آخر بالصلاحية المطلوبة.",
      procurement_duplicate_receipt: "يوجد سجل استلام بهذا المرجع.", procurement_receipt_quantity: "الاستلام يتجاوز الكميات المتبقية أو تتطلب السياسة استلاماً كاملاً.",
      procurement_evidence: "أدخل دليل الاستلام المطلوب.", procurement_invalid: "تحقق من حقول أمر الشراء.",
      budget_policy_required: "يلزم وجود سياسة موازنة سارية.", budget_allocation_unavailable: "اختر مخصص موازنة معتمداً بهذه العملة.",
      budget_dimensions: "مخصص الموازنة لا يغطي تاريخ الأمر.", budget_funds: "المخصص المتاح غير كافٍ.",
      requisition_policy_required: "تلزم سياسة معتمدة لطلبات الشراء.",
      requisition_required: "اربط طلب شراء معتمداً قبل التقديم.",
      requisition_incompatible: "الأمر يتجاوز الكميات أو يختلف في الفئة أو العملة عن الطلب.",
      procurement_transaction_retry:"اكتمل تحديث آخر لأمر الشراء أولاً. حدّث السجل وراجع الكميات المتبقية قبل إعادة المحاولة.",
      procurement_failure: "تعذر إتمام عملية أمر الشراء.",
    },
  },
} as const;

const field = "mt-1 block w-full rounded border border-slate-300 p-2 text-sm";
const button = "rounded border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";
const blankLine = () => ({ key: crypto.randomUUID(), description: "", unit: "", quantity: "", unit_price: "" });
const savedLines = (order: Order): EditableLine[] => order.lines.length
  ? order.lines.map(line => ({ key:line.id,description:line.description,unit:line.unit,quantity:String(line.quantity),unit_price:String(line.unit_price) }))
  : [blankLine()];
function lineValues(lines: EditableLine[]) {
  return lines.map(({description,unit,quantity,unit_price})=>({description,unit,quantity,unit_price}));
}
function isDraftDirty(order: Order, lines: EditableLine[], terms: string, allocation: string) {
  const persisted = order.lines.map(({description,unit,quantity,unit_price})=>({description,unit,quantity:String(quantity),unit_price:String(unit_price)}));
  const current = lineValues(lines);
  const placeholder = persisted.length===0&&current.length===1&&Object.values(current[0]).every(value=>value==="");
  return (terms!== (order.payment_terms??"")) || (allocation!==(order.allocation_id??"")) ||
    (!placeholder&&JSON.stringify(current)!==JSON.stringify(persisted));
}

export default function PurchaseOrderWorkflowPanel({ orders, language, permissions, onChange }: {
  orders: { id: string; po_number: string }[]; language: string; permissions: string[]; onChange: () => Promise<void | boolean>;
}) {
  const t = words[language as keyof typeof words] ?? words.EN;
  const [selected, select] = useState("");
  const [order, setOrder] = useState<Order>();
  const [lines, setLines] = useState<EditableLine[]>([]);
  const [terms,setTerms]=useState("");
  const [allocation,setAllocation]=useState("");
  const [busy, setBusy] = useState(false);
  const inFlight=useRef(false);
  const [error, setError] = useState("");
  const [notice,setNotice]=useState<"saved"|"savedRefresh"|"">("");
  const dirty=!!order&&order.status==="draft"&&order.maker&&permissions.includes("procurement.create")&&isDraftDirty(order,lines,terms,allocation);
  function restoreDraft(data:Order){
    setLines(savedLines(data));setTerms(data.payment_terms??"");setAllocation(data.allocation_id??"");
  }
  function clearOrder(){
    setOrder(undefined);setLines([]);setTerms("");setAllocation("");
  }

  async function load(id: string) {
    clearOrder();
    const response = await fetch(`/api/procurement/purchase-orders/${id}/workflow`, { cache: "no-store" });
    const data: Order & { error?: string } = await response.json();
    if (!response.ok) throw new Error(data.error);
    setOrder(data);
    restoreDraft(data);
  }

  async function run(task: () => Promise<void>) {
    if(inFlight.current)return;
    inFlight.current=true;setBusy(true);
    setError("");setNotice("");
    try { await task(); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "procurement_failure"); }
    finally { inFlight.current=false;setBusy(false); }
  }

  function transact(event: FormEvent<HTMLFormElement>, action: Action) {
    event.preventDefault();
    if (!order || busy || inFlight.current || order.id!==selected || !orders.some(item=>item.id===order.id)) return;
    const form = event.currentTarget;
    const { submitter } = event.nativeEvent as SubmitEvent;
    const decision = submitter instanceof HTMLButtonElement && submitter.value ? submitter.value : action;
    if(decision==="submit"&&dirty)return;
    const values = new FormData(form);
    const data: Record<string, unknown> = Object.fromEntries(values);
    if (action === "save_lines") {
      data.payment_terms=terms;
      data.allocation_id=allocation||null;
      data.lines=lineValues(lines);
    }
    if (action === "receive") data.lines = order.lines.flatMap(({ id }) => {
      const quantity = values.get(id);
      return typeof quantity === "string" && quantity.trim() ? [{ id, quantity }] : [];
    });
    void run(async () => {
      const response = await fetch(`/api/procurement/purchase-orders/${order.id}/workflow`, {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ action: decision, data }),
      });
      if (!response.ok) throw new Error((await response.json()).error);
      // An acknowledged write must never be presented as a failed write merely
      // because follow-up reads failed. Hide old actions until reopened.
      setNotice("saved");
      try {
        await load(order.id);
        if(await onChange()===false)throw new Error("refresh");
        if(decision!=="save_lines")form.reset();
      } catch {
        clearOrder();setNotice("savedRefresh");
      }
    });
  }

  const can = (action: string) => permissions.includes(`procurement.${action}`);
  const lineLabels = { description: t.description, unit: t.unit, quantity: t.quantity, unit_price: t.price };
  const decisionActions: Action[] = [];
  if (order?.status === "draft" && order.lines.length && can("submit")) decisionActions.push("submit");
  if (order?.status === "submitted" && !order.maker && !order.submitter && (can("approve") || can("approve_high"))) decisionActions.push("approve", "reject");
  if (order && ["draft", "submitted", "approved"].includes(order.status) && !order.receipts.length && can("cancel")) decisionActions.push("cancel");

  return <section dir={language === "EN" ? "ltr" : "rtl"} className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
    <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
    <form className="flex flex-wrap items-end gap-2" onSubmit={(event) => { event.preventDefault(); if (selected&&!dirty) void run(() => load(selected)); }}>
      <label>{t.purchaseOrder}<select className={field} value={selected} disabled={busy||dirty} onChange={(event) => {if(inFlight.current||dirty)return;select(event.target.value);clearOrder();setError("");setNotice("");}} required>
        <option value="" />{orders.map((item) => <option value={item.id} key={item.id}>{item.po_number}</option>)}
      </select></label>
      <button className={button} disabled={busy||dirty}>{busy ? t.busy : t.open}</button>
    </form>
    {notice && <p role="status" className="text-sm text-slate-700">{t[notice]}</p>}
    {error && <p role="alert" className="text-sm text-red-700">{t.errors[error as keyof typeof t.errors] ?? t.errors.procurement_failure}</p>}
    {order && order.id===selected && orders.some(item=>item.id===order.id) && <div className="space-y-4" key={order.id}>
      <p><bdi>{order.number}</bdi> · {t.states[order.status]}{order.total && <> · {t.total} <bdi>{order.total} {order.currency}</bdi></>}</p>
      {order.status === "draft" && <p className="select-all text-xs text-slate-500"><bdi>{order.id}</bdi></p>}
      {order.status === "draft" && order.maker && can("create") && <form className="space-y-3" onSubmit={(event) => transact(event,"save_lines")}>
        <fieldset disabled={busy} className="space-y-3">
        <div className="grid gap-3 sm:grid-cols-2">
          <label>{t.terms}<select required name="payment_terms" className={field} value={terms} onChange={event=>setTerms(event.target.value)}><option value="" />
            {order.terms_options.map((item) => <option key={item.value} value={item.value}>
              {(language === "KU" ? item.label_ku : language === "AR" ? item.label_ar : item.label_en) ?? item.value}</option>)}</select></label>
          <label>{t.allocation}<input name="allocation_id" value={allocation} onChange={event=>setAllocation(event.target.value)} className={field} dir="ltr" /></label>
        </div>
        {lines.map((line) => <div key={line.key} className="grid items-end gap-2 rounded border p-2 sm:grid-cols-2 lg:grid-cols-5">
          {(Object.keys(lineLabels) as (keyof typeof lineLabels)[]).map((key) => <label key={key}>{lineLabels[key]}
            <input required value={line[key]} className={field} inputMode={key === "quantity" || key === "unit_price" ? "decimal" : undefined}
              maxLength={key === "description" ? 300 : key === "unit" ? 60 : 24}
              onChange={(event) => setLines(lines.map((item) => item.key === line.key ? { ...item, [key]: event.target.value } : item))} />
          </label>)}
          <button type="button" className={button} disabled={lines.length === 1} onClick={() => setLines(lines.filter((item) => item.key !== line.key))}>{t.remove}</button>
        </div>)}
        <div className="flex gap-2">
          <button type="button" className={button} disabled={lines.length >= 100} onClick={() => setLines([...lines, blankLine()])}>{t.add}</button>
          <button disabled={busy} className={button}>{t.actions.save_lines}</button>
          {dirty&&<button type="button" className={button} onClick={()=>restoreDraft(order)}>{t.discard}</button>}
        </div>
        {dirty&&<p role="status" className="text-sm text-amber-800">{t.dirty}</p>}
        </fieldset>
      </form>}
      {order.status !== "draft" && order.lines.length > 0 && <div className="overflow-x-auto"><table className="w-full text-sm">
        <thead><tr>{[t.description,t.unit,t.quantity,t.remaining,t.price,t.total].map((heading) => <th className="p-2 text-start" key={heading}>{heading}</th>)}</tr></thead>
        <tbody>{order.lines.map((line) => <tr className="border-t" key={line.id}>{[line.description,line.unit,line.quantity,line.remaining,line.unit_price,line.gross_amount].map((item,index) =>
          <td key={index} className="p-2"><bdi>{item}</bdi></td>)}</tr>)}</tbody>
      </table></div>}
      {decisionActions.length > 0 && <form className="flex flex-wrap items-end gap-2" onSubmit={(event) => transact(event,decisionActions[0])}>
        <label>{t.reference}<input name="reference" required className={field} maxLength={160} /></label>
        {decisionActions.map((action) => <button key={action} value={action} className={button} disabled={busy||(action==="submit"&&dirty)}>{t.actions[action]}</button>)}
      </form>}
      {order.status === "approved" && can("receive") && <form className="grid gap-2 rounded border p-3 sm:grid-cols-2 lg:grid-cols-3" onSubmit={(event) => transact(event,"receive")}>
        <label>{t.reference}<input required name="reference" className={field} maxLength={160} /></label>
        <label>{t.receiptDate}<input required type="date" name="received_on" className={field} /></label>
        <label>{t.evidence}<input name="evidence" className={field} maxLength={500} /></label>
        {order.lines.filter((line) => !/^0(?:\.0+)?$/.test(line.remaining)).map((line) => <label key={line.id}>
          <bdi>{line.description} · {line.remaining} {line.unit}</bdi>
          <input aria-label={`${t.quantity} ${line.description}`} name={line.id} inputMode="decimal" className={field} />
        </label>)}
        <button disabled={busy} className={`${button} self-end`}>{t.actions.receive}</button>
      </form>}
      {order.status === "completed" && <section className="space-y-3 rounded border p-3">
        <h4 className="font-medium">{t.closeTitle}</h4>
        <p className="text-sm">{t.closeHelp}</p>
        {!order.financial_closes?.some((item) => item.decision !== "rejected") && can("request_financial_close") &&
          <form className="flex flex-wrap items-end gap-2" onSubmit={(event) => transact(event, "request_close")}>
            <label>{t.reference}<input name="reference" required maxLength={160} className={field}/></label>
            <label>{t.closeEvidence}<input name="evidence" required maxLength={500} className={field}/></label>
            <button className={button} disabled={busy}>{t.actions.request_close}</button>
          </form>}
        {(order.financial_closes ?? []).map((item) => <article key={item.id} className="space-y-2 border-t pt-2 text-sm">
          <p className="font-medium">{item.decision === "approved" ? t.closeApproved : item.decision === "rejected" ? t.closeRejected : t.closePending}</p>
          <p>{t.reference}: <bdi>{item.reference} · {item.requested_at.slice(0,10)}</bdi></p>
          <p>{t.closeEvidence}: <bdi>{item.evidence}</bdi></p>
          <p>{t.closeInvoiceTotal}: <bdi>{item.invoice_total} {order.currency}</bdi></p>
          <p>{item.decision === "approved" ? t.closeReleased : t.closeResidual}: <bdi>{item.remaining} {order.currency}</bdi></p>
          {item.decision_reference && <p>{t.reference}: <bdi>{item.decision_reference} · {item.decided_at?.slice(0,10)}</bdi></p>}
          {!item.decision && !item.mine && !order.maker && !order.submitter && can("approve_financial_close") &&
            <form className="flex flex-wrap items-end gap-2" onSubmit={(event) => transact(event, "approve_close")}>
              <input type="hidden" name="close_id" value={item.id}/>
              <label>{t.reference}<input name="reference" required maxLength={160} className={field}/></label>
              <button className={button} value="approve_close" disabled={busy}>{t.actions.approve_close}</button>
              <button className={button} value="reject_close" disabled={busy}>{t.actions.reject_close}</button>
            </form>}
        </article>)}
      </section>}
      {order.receipts.length > 0 && <div><h4 className="font-medium">{t.receipts}</h4>
        {order.receipts.map((receipt) => <p key={receipt.id}><bdi>{receipt.received_on} · {receipt.reference} {receipt.evidence}</bdi></p>)}</div>}
      {order.events.length > 0 && <div><h4 className="font-medium">{t.history}</h4>
        {order.events.map((entry,index) => <p className="text-sm" key={index}>{t.actions[entry.action]} · <bdi>{entry.occurred_at.slice(0,10)} {entry.reference}</bdi></p>)}</div>}
    </div>}
  </section>;
}
