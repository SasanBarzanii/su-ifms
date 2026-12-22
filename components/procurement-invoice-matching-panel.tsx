
"use client";

import { useState, type FormEvent } from "react";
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
 remaining: ReceiptLine[];
 allocations: Allocation[];
 calculation: Calculation | null;
 variance_reference: string | null;
 variance_reason: string | null;
};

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
 const [open, setOpen] = useState(false);
 const [model, setModel] = useState<Match>();
 const [editing, setEditing] = useState<Editing[]>([]);
 const [busy, setBusy] = useState(false);
 const [error, setError] = useState("");
 const [notice, setNotice] = useState("");
 const endpoint = "/api/expenses/" + expenseId + "/invoice-matching";

 async function fetchModel() {
   const response = await fetch(endpoint, { cache: "no-store" });
   const result: Match & { error?: string } = await response.json();
   if (!response.ok) throw new Error(result.error);
   setModel(result);
   setEditing(result.allocations.length
     ? result.allocations.map((item) => ({ ...item, key: crypto.randomUUID() })) : [blank()]);
 }
 async function perform(operation: () => Promise<void>) {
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
 function submit(event: FormEvent<HTMLFormElement>, action: "save_lines" | "authorize_variance") {
   event.preventDefault();
   const data = action === "save_lines"
     ? { lines: editing.map(({ supplier_line, receipt_id, order_line_id, quantity, gross_amount }) => ({
       supplier_line, receipt_id, order_line_id, quantity, gross_amount,
     })) }
     : Object.fromEntries(new FormData(event.currentTarget));
   void perform(async () => {
     const response = await fetch(endpoint, {
       method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ action, data }),
     });
     const result = await response.json();
     if (!response.ok) throw new Error(result.error);
     await fetchModel();
     setNotice(action === "save_lines" ? t.saved : t.recorded);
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
       {open && model && <button type="button" className={button} disabled={busy} onClick={() => void perform(fetchModel)}>{t.refresh}</button>}
     </div>
   </div>
   {open && <div className="mt-3 space-y-3">
     {busy && <p role="status">{t.loading}</p>}
     {error && <p role="alert" className="text-red-700">{invoiceMatchError(error, language) ?? invoiceMatchError("expense_invoice_failure", language)}</p>}
     {notice && <p role="status" className="text-emerald-700">{notice}</p>}
     {model && <>
       <p className="text-slate-600"><bdi>{model.order}</bdi>{model.gross && <> · {t.gross}: <bdi>{model.gross} {model.currency}</bdi></>}</p>
       {model.legacy && <p className="rounded bg-amber-50 p-2">{t.legacy}</p>}
       {model.editable && model.remaining.length === 0 && <p>{t.noReceipts}</p>}
       {model.editable && model.remaining.length > 0 && <form className="space-y-2" onSubmit={(event) => submit(event, "save_lines")}>
         <p>{t.lead}</p>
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
           <button className={button} disabled={busy}>{t.save}</button>
         </div>
       </form>}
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
