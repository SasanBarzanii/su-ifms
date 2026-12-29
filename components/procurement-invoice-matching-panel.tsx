
"use client";

import { useState, type FormEvent } from "react";
import { tReport } from "@/src/lib/reporting-workspace";
import { invoiceMatchError, invoiceMatchLabels } from "@/src/lib/procurement-invoice-text";

type Allocation = {
 position: number;
 supplier_line: string;
 receipt_id: string;
 order_line_id: string;
 quantity: string;
 gross_amount: string;
};
type Editing = Omit<Allocation, "position"> & { key: string };
type ReceiptLine = {
 receipt_id: string;
 order_line_id: string;
 receipt_reference: string;
 received_on: string;
 description: string;
 unit: string;
 accepted_quantity: string;
 available_quantity: string;
};
type Calculation = {
 policy_version: number;
 absolute_variance: string;
 expected_gross: string;
 allocations: (Allocation & { expected: string })[];
};
type Match = {
 order: string;
 currency: string;
 gross: string | null;
 editable: boolean;
 can_authorize: boolean;
 legacy: boolean;
 can_submit_legacy?: boolean;
 legacy_review?: {id:string;decision:"approved"|"rejected"|null;source_reference:string;decision_reference:string|null;can_decide:boolean;lines:Allocation[]}|null;
 remaining: ReceiptLine[];
 allocations: Allocation[];
 calculation: Calculation | null;
 variance_reference: string | null;
 variance_reason: string | null;
};

const historical = {
  title:["Historical invoice reconciliation","یەکلاکردنەوەی فاکتوری مێژوویی","مطابقة الفاتورة التاريخية"],
  documents:["Enter only quantities and amounts supported by the original invoice and accepted receipt documents.","تەنها بڕەکانی پشتگیری کراو بە فاکتور و وەرگرتنی پەسەندکراو بنووسە.","أدخل فقط الكميات والمبالغ المثبتة في الفاتورة الأصلية ووثائق الاستلام المقبولة."],
  source:["Original document reference","ئاماژەی بەڵگەی سەرەکی","مرجع الوثيقة الأصلية"],
  submit:["Submit evidence for independent review","بەڵگە بنێرە بۆ پێداچوونەوەی سەربەخۆ","إرسال الإثبات للمراجعة المستقلة"],
  approve:["Approve historical reconciliation","یەکلاکردنەوەی مێژوویی پەسەند بکە","اعتماد المطابقة التاريخية"],
  reject:["Reject historical reconciliation","یەکلاکردنەوەی مێژوویی ڕەت بکە","رفض المطابقة التاريخية"],
  pending:["Awaiting independent approval","چاوەڕوانی پەسەندکردنی سەربەخۆ","بانتظار الاعتماد المستقل"],
  approved:["Historical receipt allocations approved","دابەشکردنی وەرگرتنی مێژوویی پەسەند کرا","تم اعتماد تخصيصات الاستلام التاريخية"],
  rejected:["Historical reconciliation rejected","یەکلاکردنەوەی مێژوویی ڕەت کرایەوە","رُفضت المطابقة التاريخية"],
  total:["Documented line amounts must equal the approved invoice total.","بڕی هێڵە بەڵگەدارەکان دەبێت یەکسان بن بە کۆی فاکتوری پەسەندکراو.","يجب أن تطابق مبالغ البنود الموثقة إجمالي الفاتورة المعتمدة."],
  conflict:["A reconciliation already exists. Refresh to see its current decision.","یەکلاکردنەوەیەک هەیە. تازەی بکەرەوە بۆ بینینی بڕیار.","توجد مطابقة بالفعل. حدّث العرض لمعرفة القرار الحالي."],
} as const;

const blank = (): Editing => ({
 key: crypto.randomUUID(), supplier_line: "", receipt_id: "", order_line_id: "", quantity: "", gross_amount: "",
});
const field = "mt-1 w-full rounded border border-slate-300 p-2 text-sm";
const button = "rounded border border-slate-300 px-3 py-1.5 text-sm disabled:opacity-50";
const positive = (value: string | undefined) => Boolean(value && /[1-9]/.test(value));

export default function ProcurementInvoiceMatchingPanel({ expenseId, language }: {
 expenseId: string; language: string | undefined;
}) {
 const t = invoiceMatchLabels(language);
 const h=(key:keyof typeof historical)=>tReport(historical[key],language??"EN");
 const [open, setOpen] = useState(false);
 const [model, setModel] = useState<Match>();
 const [editing, setEditing] = useState<Editing[]>([]);
 const [busy, setBusy] = useState(false);
 const [error, setError] = useState("");
 const [notice, setNotice] = useState("");
 const endpoint = "/api/expenses/" + expenseId + "/invoice-matching";

 async function fetchModel() {
   setModel(undefined);setEditing([]);
   const response = await fetch(endpoint, { cache: "no-store" });
   const result: Match & { error?: string } = await response.json();
   if (!response.ok) throw new Error(result.error);
   setModel(result);
   setEditing(result.allocations.length
     ? result.allocations.map((item) => ({ ...item, key: crypto.randomUUID() })) : [blank()]);
 }
 async function perform(operation: () => Promise<void>) {
   if(busy)return;
   setBusy(true);
   setError("");
   setNotice("");
   try { await operation(); }
   catch (reason) { setError(reason instanceof Error ? reason.message : "expense_invoice_failure"); }
   finally { setBusy(false); }
 }
 function edit(key: string, changes: Partial<Editing>) {
   setEditing((current) => current.map((item) => item.key === key ? { ...item, ...changes } : item));
 }
 function submit(event: FormEvent<HTMLFormElement>, action: "save_lines" | "authorize_variance" | "submit_legacy" | "approve_legacy" | "reject_legacy") {
   event.preventDefault();
   if(!model||busy)return;
   const form=Object.fromEntries(new FormData(event.currentTarget));
   const lines=editing.map(({ supplier_line,receipt_id,order_line_id,quantity,gross_amount })=>({
     supplier_line,receipt_id,order_line_id,quantity,gross_amount,
   }));
   const data=action==="save_lines"?{lines}:action==="submit_legacy"?{...form,lines,request_key:crypto.randomUUID()}:form;
   void perform(async () => {
     const response = await fetch(endpoint, {
       method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ action, data }),
     });
     const result = await response.json();
     if (!response.ok) throw new Error(result.error);
     setNotice(action === "save_lines" ? t.saved : t.recorded);
     try{await fetchModel();}catch{setError("matching_refresh_failed");}
   });
 }

 return <section className="mt-3 rounded border border-slate-200 p-3 text-sm" dir={language === "KU" || language === "AR" ? "rtl" : "ltr"}>
   <div className="flex flex-wrap items-center justify-between gap-2">
     <h4 className="font-semibold">{t.title}</h4>
     <div className="flex gap-2">
       <button type="button" className={button} aria-expanded={open} disabled={busy} onClick={() => {
         setOpen(!open);
         if (!open) void perform(fetchModel);
       }}>{open ? t.close : t.open}</button>
       {open && <button type="button" className={button} disabled={busy} onClick={() => void perform(fetchModel)}>{t.refresh}</button>}
     </div>
   </div>
   {open && <div className="mt-3 space-y-3">
     {busy && <p role="status">{t.loading}</p>}
     {error && <p role="alert" className="text-red-700">{error==="matching_refresh_failed"?tReport(["The action was saved, but the matching register could not be refreshed. Refresh before continuing.","کردارەکە پاشەکەوت کرا، بەڵام تۆماری هاوتاکردن تازە نەکرایەوە. پێش بەردەوامبوون تازەی بکەرەوە.","تم حفظ الإجراء، لكن تعذر تحديث سجل المطابقة. حدّث السجل قبل المتابعة."],language??"EN"):error==="expense_invoice_historical_total"?h("total"):error.startsWith("expense_invoice_historical_already")?h("conflict"):invoiceMatchError(error, language) ?? invoiceMatchError("expense_invoice_failure", language)}</p>}
     {notice && <p role="status" className="text-emerald-700">{notice}</p>}
     {model && <>
       <p className="text-slate-600"><bdi>{model.order}</bdi>{model.gross && <> · {t.gross}: <bdi>{model.gross} {model.currency}</bdi></>}</p>
       {model.legacy && <p className="rounded bg-amber-50 p-2">{t.legacy}</p>}
       {(model.editable || model.can_submit_legacy) && model.remaining.length === 0 && <p>{t.noReceipts}</p>}
       {(model.editable || model.can_submit_legacy) && model.remaining.length > 0 && <form className="space-y-2" onSubmit={(event) => submit(event, model.can_submit_legacy?"submit_legacy":"save_lines")}>
         <p>{model.can_submit_legacy?h("documents"):t.lead}</p>
         {model.can_submit_legacy&&<label className="block">{h("source")}<input required className={field} name="reference" maxLength={160} /></label>}
         {editing.map((line) => <fieldset key={line.key} className="grid items-end gap-2 rounded border p-2 sm:grid-cols-2 lg:grid-cols-5">
           <label>{t.supplierLine}<input required className={field} maxLength={100} value={line.supplier_line}
             onChange={(event) => edit(line.key, { supplier_line: event.target.value })} /></label>
           <label>{t.receipt}<select required className={field} value={line.receipt_id ? line.receipt_id + "/" + line.order_line_id : ""}
             onChange={(event) => {
               const [receipt_id = "", order_line_id = ""] = event.target.value.split("/");
               edit(line.key, { receipt_id, order_line_id });
             }}><option value="" />
             {model.remaining.filter((item) => positive(item.available_quantity) ||
               (line.receipt_id === item.receipt_id && line.order_line_id === item.order_line_id)).map((item) =>
               <option key={item.receipt_id + "/" + item.order_line_id} value={item.receipt_id + "/" + item.order_line_id}>
                 {item.receipt_reference} · {item.description} · {t.unbilled}: {item.available_quantity} {item.unit}
               </option>)}
           </select></label>
           <label>{t.quantity}<input required className={field} dir="ltr" inputMode="decimal" pattern="[0-9]{1,14}(\.[0-9]{1,6})?"
             value={line.quantity} onChange={(event) => edit(line.key, { quantity: event.target.value })} /></label>
           <label>{t.grossAmount}<input required className={field} dir="ltr" inputMode="decimal" pattern="[0-9]{1,18}(\.[0-9]{1,2})?"
             value={line.gross_amount} onChange={(event) => edit(line.key, { gross_amount: event.target.value })} /></label>
           <button type="button" className={button} disabled={editing.length <= 1 || busy}
             onClick={() => setEditing((current) => current.filter((item) => item.key !== line.key))}>{t.remove}</button>
         </fieldset>)}
         <div className="flex flex-wrap gap-2">
           <button type="button" className={button} disabled={editing.length >= 100 || busy} onClick={() => setEditing([...editing, blank()])}>{t.add}</button>
           <button className={button} disabled={busy}>{model.can_submit_legacy?h("submit"):t.save}</button>
         </div>
       </form>}
       {model.legacy_review&&<div className="space-y-2 rounded border border-slate-200 p-2">
        <h5 className="font-semibold">{h("title")}</h5>
        <p>{h(model.legacy_review.decision==="approved"?"approved":model.legacy_review.decision==="rejected"?"rejected":"pending")} · <bdi>{model.legacy_review.source_reference}</bdi></p>
        <ul className="text-sm">{model.legacy_review.lines.map((line,i)=>{
          const receipt=model.remaining.find(candidate=>candidate.receipt_id===line.receipt_id&&candidate.order_line_id===line.order_line_id);
          return <li key={i}><bdi>{line.supplier_line} · {receipt?.receipt_reference??line.receipt_id} · {receipt?.description} · {line.quantity} {receipt?.unit} · {line.gross_amount} {model.currency}</bdi></li>;
        })}</ul>
        {model.legacy_review.can_decide&&(["approve_legacy","reject_legacy"] as const).map(action=>
          <form key={action} className="flex flex-wrap items-end gap-2" onSubmit={e=>submit(e,action)}>
            <input type="hidden" name="reconciliation_id" value={model.legacy_review?.id} />
            <label>{h("source")}<input required className={field} name="reference" maxLength={160} /></label>
            <button className={button} disabled={busy}>{h(action==="approve_legacy"?"approve":"reject")}</button>
          </form>)}
       </div>}
       {model.calculation && <div className="space-y-2">
         <p>{t.policy} <bdi>{model.calculation.policy_version}</bdi> · {t.expected}: <bdi>{model.calculation.expected_gross} {model.currency}</bdi> · {t.difference}: <bdi>{model.calculation.absolute_variance}</bdi></p>
         <div className="overflow-x-auto"><table className="min-w-full border-collapse text-sm">
           <thead><tr>{[t.supplierLine, t.receipt, t.quantity, t.expected, t.grossAmount].map((heading) =>
             <th key={heading} className="px-2 py-1 text-start">{heading}</th>)}</tr></thead>
           <tbody>{model.calculation.allocations.map((line) => {
             const receipt = model.remaining.find((item) => item.receipt_id === line.receipt_id && item.order_line_id === line.order_line_id);
             return <tr key={line.position} className="border-t">
               {[line.supplier_line, receipt ? receipt.receipt_reference + " · " + receipt.description : line.receipt_id,
                 line.quantity, line.expected, line.gross_amount].map((value, index) =>
                   <td key={index} className="px-2 py-1"><bdi>{value}</bdi></td>)}
             </tr>;
           })}</tbody>
         </table></div>
       </div>}
       {model.variance_reference && <p>{t.approved}: <bdi>{model.variance_reference}</bdi> · {model.variance_reason}</p>}
       {model.can_authorize && positive(model.calculation?.absolute_variance) &&
        <form className="grid items-end gap-2 sm:grid-cols-3" onSubmit={(event) => submit(event, "authorize_variance")}>
         <label>{t.reference}<input name="reference" required maxLength={160} className={field} /></label>
         <label>{t.reason}<input name="reason" required maxLength={1000} className={field} /></label>
         <button className={button} disabled={busy}>{t.authorize}</button>
        </form>}
     </>}
   </div>}
 </section>;
}
