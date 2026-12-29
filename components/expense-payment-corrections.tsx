"use client";

import Link from "next/link";
import { useCallback, useState, type FormEvent } from "react";
import { expenseCorrectionCopy } from "@/src/lib/expense-correction-copy";
import { useDatedPolicyOptions } from "@/src/lib/use-dated-policy-options";
import { normalizeExpensePolicyOptions } from "@/src/lib/expense-policy-options";
import { opsPolicyLabel, opsText } from "@/src/lib/operations-copy";

type Stage = "request" | "approve" | "reject" | "record" | "confirm" | "fail";
type Action = Stage | "journal" | "replace";
type Correction = {
  id: string; mode: "recovery" | "reissue"; amount: string; reason: string; reference: string; policy_version: number;
  stage: Stage; decision_reference: string | null; execution_reference: string | null; execution_date: string | null;
  settlement_reference: string | null; settlement_date: string | null; budget_event_id: string | null;
  journals: { id: string; kind: "expense_payment_return" | "expense_recognition_recovery";
    status: "draft" | "submitted" | "posted"; number: string; amount: string; currency: string }[] | null;
  replacement_total: string; replacement_confirmed: string;
  replacement_payments: { id: string; reference: string; status: "pending" | "confirmed" | "failed"; amount: string }[];
  can_decide: boolean; can_record: boolean; can_confirm: boolean; can_journal: boolean; can_replace: boolean;
};
type Page = { can_request: boolean; corrections: Correction[]; next_offset: number | null };
type Form = { action: Action; correction_id?: string; request_key?: string };
const stageKey = {
  request: "requestStage", approve: "approveStage", reject: "rejectStage",
  record: "recordStage", confirm: "confirmStage", fail: "failStage",
} as const;
const button = "rounded border border-slate-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-[#10294b] disabled:opacity-50";
const input = "mt-1 block w-full min-w-0 rounded border border-slate-300 bg-white p-2";

export function ExpensePaymentCorrections({
  expenseId, paymentId, currency, language, onPaymentChanged,
}: {
  expenseId: string; paymentId: string; currency: string;
  language?: string; onPaymentChanged: () => Promise<void>;
}) {
  const t = expenseCorrectionCopy[language as keyof typeof expenseCorrectionCopy] ?? expenseCorrectionCopy.EN;
  const [page, setPage] = useState<Page>();
  const [offset, setOffset] = useState(0);
  const [busy, setBusy] = useState(false);
  const [form, setForm] = useState<Form | null>(null);
  const [error, setError] = useState("");
  const [notice,setNotice]=useState("");
  const savedNotice=language==="KU"?"کردارەکە پاشەکەوت کرا. ئامادەبوونی تۆمارەکە بپشکنە.":language==="AR"?"تم حفظ الإجراء. تحقق من توفر السجل.":"Action saved. Check the refreshed register.";
  const [effectiveOn, setEffectiveOn] = useState("");
  const [method, setMethod] = useState("");
  const policy = useDatedPolicyOptions("/api/expenses/policy-options", effectiveOn, form?.action === "replace", normalizeExpensePolicyOptions);
  const paymentMethods = policy.options?.payment_methods ?? [];
  const replacementReady = !!policy.options && paymentMethods.some(option => option.value === method);
  const clearPaymentPolicy = () => { policy.invalidate(); setEffectiveOn(""); setMethod(""); };

  const endpoint = "/api/expenses/" + expenseId + "/payments/" + paymentId + "/corrections";
  const message = useCallback((code: unknown) => typeof code === "string" && Object.hasOwn(t.errors, code)
    ? t.errors[code as keyof typeof t.errors] : t.errors.expense_correction_failure, [t]);
  const load = useCallback(async (start: number) => {
    setBusy(true);
    setPage(undefined);setOffset(start);
    setError("");
    try {
      const response = await fetch(endpoint + "?offset=" + start, { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) { setError(message(data.error)); return; }
      setPage(data);
      setOffset(start);
    } catch {
      setError(message(null));
    } finally { setBusy(false); }
  }, [endpoint, message]);

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!page || !form || busy || (form.action === "replace" && !replacementReady)) return;
    const fields = Object.fromEntries(new FormData(event.currentTarget));
    if (form.action === "replace" && (fields.effective_on !== effectiveOn || fields.method !== method)) return;
    setBusy(true);
    setError("");setNotice("");
    try {
      const response = await fetch(endpoint, { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ...fields, ...form, currency }) });
      const data = await response.json();
      if (!response.ok) { setError(message(data.error)); return; }
      setForm(null); clearPaymentPolicy();setNotice(savedNotice);
      await load(form.action === "request" ? 0 : offset);
      if (form.action === "replace") await onPaymentChanged();
    } catch {
      setError(message(null));
    } finally { setBusy(false); }
  };

  const date = form && ["record", "confirm", "fail", "journal", "replace"].includes(form.action);
  const amount = form && ["request", "replace"].includes(form.action);
  return <details className="my-2 rounded-lg border border-slate-200 bg-slate-50 p-2.5 text-xs"
    dir={language === "KU" || language === "AR" ? "rtl" : "ltr"}
    onToggle={event => { if (event.target === event.currentTarget && event.currentTarget.open && !page && !busy) void load(0); }}>
    <summary className="cursor-pointer font-semibold text-[#10294b]">{t.title}</summary>
    <div className="mt-2 space-y-2">
      {notice && <p role="status" className="rounded bg-emerald-50 p-2 text-emerald-800">{notice}</p>}
      {error && <p role="alert" className="rounded bg-red-50 p-2 text-red-800">{error}</p>}
      {!page && busy && <p role="status">{t.loading}</p>}
      {page?.can_request && !form && <button type="button" className={button} disabled={busy}
        onClick={() => { clearPaymentPolicy(); setForm({ action: "request", request_key: crypto.randomUUID() }); }}>{t.request}</button>}
      {form && page && <form onSubmit={submit} className="space-y-2 rounded border border-slate-300 bg-white p-3">
        <p className="font-semibold">{t[form.action]}</p>
        {form.action === "request" && <>
          <label className="block">{t.mode}<select className={input} name="mode" required>
            <option value="recovery">{t.recovery}</option><option value="reissue">{t.reissue}</option>
          </select></label>
          <label className="block">{t.reason}<textarea name="reason" className={input} maxLength={500} required /></label>
        </>}
        {amount && <label className="block">{t.amount} <bdi>({currency})</bdi>
          <input dir="ltr" className={input} name="amount" inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?" required />
        </label>}
        {date && <label className="block">{form.action === "journal" ? t.optionalDate : t.date}
          <input dir="ltr" type="date" className={input} name="effective_on" required={form.action !== "journal"} value={effectiveOn} onChange={e => { policy.invalidate(); setEffectiveOn(e.target.value); setMethod(""); }} />
        </label>}
        {form.action === "replace" && <label className="block">{t.method}
          <select className={input} name="method" required value={method} onChange={e=>setMethod(e.target.value)} disabled={busy||!paymentMethods.length}>
            <option value="">{t.select}</option>
            {paymentMethods.map(option => <option key={option.value} value={option.value}>{opsPolicyLabel(language,option)}</option>)}
          </select>
          {policy.loading && <span role="status">{opsText(language,"Loading approved policy options…")}</span>}
          {effectiveOn && policy.unavailable && <span role="alert">{opsText(language,"Unable to load approved expense policy.")}</span>}
          {policy.options && !paymentMethods.length && <span role="status">{t.errors.expense_policy_required}</span>}
        </label>}
        {form.action !== "journal" && <label className="block">{t.evidence}
          <input className={input} name="reference" maxLength={form.action === "replace" ? 100 : 160} required />
        </label>}
        {["record", "confirm", "replace"].includes(form.action) && <p className="text-slate-600">{t.boundary}</p>}
        <div className="flex flex-wrap gap-2">
          <button className={button} disabled={!page || busy || (form.action === "replace" && !replacementReady)}>{t.save}</button>
          <button type="button" className={button} disabled={busy} onClick={() => {setForm(null); clearPaymentPolicy(); setError("");}}>{t.cancel}</button>
        </div>
      </form>}
      {page?.corrections.length === 0 && <p>{t.empty}</p>}
      {page?.corrections.map(row => <article key={row.id} className="space-y-1 rounded border border-slate-200 bg-white p-2.5 [overflow-wrap:anywhere]">
        <p className="font-semibold">{t[row.mode]} · <bdi>{currency} {row.amount}</bdi></p>
        <p>{t[stageKey[row.stage]]} · {t.policy} <bdi>{row.policy_version}</bdi></p>
        <p>{t.reason}: {row.reason}</p><p>{t.evidence}: <bdi>{row.reference}</bdi></p>
        {row.decision_reference && <p>{t.approval}: <bdi>{row.decision_reference}</bdi></p>}
        {row.execution_reference && <p>{t.execution}: <bdi>{row.execution_reference} · {row.execution_date}</bdi></p>}
        {row.settlement_reference && <p>{t.settlement}: <bdi>{row.settlement_reference} · {row.settlement_date}</bdi></p>}
        {row.budget_event_id && <p>{t.recoveryBudget}: <bdi>{row.budget_event_id}</bdi></p>}
        {row.journals?.map(journal => <p key={journal.id}>
          <Link href={"/journal-entries/" + journal.id} className="underline">
            {journal.kind === "expense_payment_return" ? t.paymentJournal : t.recognitionJournal} <bdi>{journal.number}</bdi>
          </Link> · {t[journal.status]} · <bdi>{journal.currency} {journal.amount}</bdi>
        </p>)}
        {!!row.replacement_payments.length && <>
          <p>{t.replacementTotal}: <bdi>{currency} {row.replacement_total}</bdi> · {t.replacementConfirmed}: <bdi>{currency} {row.replacement_confirmed}</bdi></p>
          <ul>{row.replacement_payments.map(payment => <li key={payment.id}><bdi>{payment.reference} · {currency} {payment.amount}</bdi> · {t[payment.status]}</li>)}</ul>
        </>}
        <div className="flex flex-wrap gap-2">
          {(["approve", "reject", "record", "confirm", "fail", "journal", "replace"] as const).map(action => {
            const allowed = { approve: row.can_decide, reject: row.can_decide, record: row.can_record,
              confirm: row.can_confirm, fail: row.can_confirm, journal: row.can_journal, replace: row.can_replace };
            return allowed[action] && <button key={action} type="button" className={button} disabled={busy || !!form}
              onClick={() => { clearPaymentPolicy(); setForm({ action, correction_id: row.id }); }}>{t[action]}</button>;
          })}
        </div>
      </article>)}
      <div className="flex flex-wrap gap-2">
        {(page || error) && <button type="button" className={button} disabled={busy || !!form} onClick={() => void load(offset)}>{t.retry}</button>}
        {offset > 0 && <button type="button" className={button} disabled={busy || !!form} onClick={() => void load(offset - 50)}>{t.previous}</button>}
        {page?.next_offset != null && <button type="button" className={button} disabled={busy || !!form}
          onClick={() => void load(page.next_offset!)}>{t.next}</button>}
      </div>
    </div>
  </details>;
}
