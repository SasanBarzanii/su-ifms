"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";
import BudgetRegisterPicker from "@/components/budget-register-picker";
import { budgetAmountInputLabel, budgetErrorMessage, budgetRegisterText } from "./budget-register-copy";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import {fetchRegistryOptions, type RegistryMeta} from "@/src/lib/operational-registry";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";

type BudgetLine = {
  id: string;
  financial_year: number;
  account_id: string;
  account_code: string | null;
  account_name: string | null;
  planned_amount: string;
};

type BudgetAccount = {
  account_id: string;
  account_code: string;
  account_name: string;
  account_type: string;
};

export function BudgetManagementRegister({
  lines,
  loading,
  error,
  canView,
  canEdit,
  onRefresh,
  onEdit,pagination,onPage,onFilter,mutating=false,
}: {
  lines: BudgetLine[];
  loading: boolean;
  error: string;
  canView: boolean;
  canEdit: boolean;
  onRefresh: () => void;
  onEdit: (id: string, amount: string) => Promise<void>;
  mutating?: boolean;
  pagination?:RegistryMeta;onPage?:(page:number)=>void;onFilter?:(financialYear:string,account:string)=>void;
}) {
  const { t,language } = useAccountingUi();
  const [editingLine, setEditingLine] = useState<BudgetLine>();
  const [amount, setAmount] = useState("");
  const [saving, setSaving] = useState(false);

  if (!canView) {
    return (
      <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
        <h2 className="font-bold text-[#10294b]">{t("Budget Management")}</h2>
        <p className="mt-2 text-sm text-slate-600" role="status">
          {t("Your account does not have budget.view permission.")}
        </p>
      </section>
    );
  }

  return (
    <section className="space-y-5">
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold text-[#10294b]">{t("Annual Budget Allocations")}</h2>
          <p className="mt-1 max-w-3xl text-sm text-slate-600">
            {t("Account-level planned amounts by financial year. Amounts are stored exactly as entered. Currency is not yet recorded in the current budget schema, and this register does not represent actual expenditure, commitments, available balances, or payments.")}
          </p>
        </div>
        <button type="button" onClick={onRefresh} disabled={loading || mutating}
          className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] disabled:opacity-50">
          {loading ? t("Refreshing…") : t("Refresh")}
        </button>
      </header>

      {onFilter&&<form onSubmit={e=>{e.preventDefault();if(mutating)return;setEditingLine(undefined);const form=new FormData(e.currentTarget);onFilter(String(form.get("financial_year")??"").trim(),String(form.get("account_id")??"").trim());}} className="flex flex-wrap items-end gap-2"><label>{t("Financial year")}<input name="financial_year" disabled={mutating} type="number" min="1" max="9999" className="ml-2 rounded border p-2"/></label><label>{t("Account ID")}<input name="account_id" disabled={mutating} className="ml-2 rounded border p-2"/></label><button disabled={mutating} className="rounded border p-2">{t("Filter planned rows")}</button></form>}
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{budgetRegisterText(error, language)}</p>}

      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
        {loading ? <p className="p-5 text-sm text-slate-500">{t("Loading budget allocations…")}</p> : error ? null : lines.length === 0 ? (
          <p className="p-5 text-sm text-slate-500">{t("No annual budget allocations have been recorded.")}</p>
        ) : (
          <table className="w-full min-w-[680px] text-left text-sm">
            <thead><tr className="border-b bg-slate-50 text-slate-500">
              <th className="p-3">{t("Financial year")}</th><th className="p-3">{t("Account")}</th>
              <th className="p-3 text-right">{t("Planned amount")}</th>{canEdit && <th className="p-3">{t("Action")}</th>}
            </tr></thead>
            <tbody>{lines.map((line) => (
              <tr key={line.id} className="border-b last:border-0">
                <td className="p-3">{line.financial_year}</td>
                <td className="p-3">{line.account_code && line.account_name
                  ? `${line.account_code} · ${line.account_name}`
                  : `${t("Account")} ${line.account_id}`}</td>
                <td className="p-3 text-right font-mono tabular-nums">
                  {editingLine === line ? (
                    <input aria-label={budgetAmountInputLabel(line.account_code ?? line.account_id, language)} disabled={saving || mutating}
                      inputMode="decimal" value={amount} onChange={(event) => setAmount(event.target.value)}
                      className="w-44 rounded-md border border-slate-300 px-2 py-1 text-right" />
                  ) : line.planned_amount}
                </td>
                {canEdit && <td className="p-3">
                  {editingLine === line ? (
                    <div className="flex gap-2">
                      <button type="button" disabled={saving || mutating} onClick={async () => {
                        if (saving || mutating) return;
                        setSaving(true);
                        try { await onEdit(line.id, amount); setEditingLine(undefined); }
                        catch { /* The parent exposes the sanitized error state. */ }
                        finally { setSaving(false); }
                      }} className="rounded-md bg-[#10294b] px-3 py-1.5 text-xs font-semibold text-white disabled:opacity-50">
                        {saving ? t("Saving…") : t("Save")}
                      </button>
                      <button type="button" disabled={saving || mutating} onClick={() => setEditingLine(undefined)}
                        className="rounded-md border px-3 py-1.5 text-xs">{t("Cancel")}</button>
                    </div>
                  ) : (
                    <button type="button" disabled={saving || mutating} onClick={() => { setEditingLine(line); setAmount(line.planned_amount); }}
                      className="rounded-md border border-slate-300 px-3 py-1.5 text-xs font-semibold text-[#10294b]">
                      {t("Edit amount")}
                    </button>
                  )}
                </td>}
              </tr>
            ))}</tbody>
          </table>
        )}
      </div>
      {onPage&&<OperationalRegistryPager meta={error || loading ? undefined : pagination} onPage={onPage} loading={loading || mutating} language={language}/>}
      <p className="text-xs text-slate-500">{t("Allocation creation and amount changes are recorded in the audit log.")}</p>
    </section>
  );
}

export default function BudgetManagementPanel({ canView, canEdit }: { canView: boolean; canEdit: boolean }) {
  const { t, language } = useAccountingUi();
  type Query = { page: string; financial_year: string; account_id: string };
  type Snapshot = { lines: BudgetLine[]; pagination?: RegistryMeta };
  const initialQuery: Query = { page: "1", financial_year: "", account_id: "" };
  const queryRef = useRef<Query>(initialQuery);
  const readSequence = useRef(0);
  const readAbort = useRef<AbortController | null>(null);
  const activeSnapshot = useRef<Snapshot | undefined>(undefined);
  const mutationPending = useRef(false);
  const [snapshot, setSnapshot] = useState<Snapshot>();
  const [accounts, setAccounts] = useState<BudgetAccount[]>([]);
  const [loading, setLoading] = useState(canView);
  const [readError, setReadError] = useState("");
  const [writeError, setWriteError] = useState("");
  const [optionsError, setOptionsError] = useState("");
  const [success, setSuccess] = useState("");
  const [financialYear, setFinancialYear] = useState(String(new Date().getFullYear()));
  const [accountId, setAccountId] = useState("");
  const [plannedAmount, setPlannedAmount] = useState("");
  const [saving, setSaving] = useState(false);

  const stopRead = useCallback(() => {
    readSequence.current++;
    readAbort.current?.abort();
    activeSnapshot.current = undefined;
  }, []);

  const invalidate = useCallback(() => {
    stopRead();
    setSnapshot(undefined);
  }, [stopRead]);

  const load = useCallback(async (query: Query = queryRef.current) => {
    if (!canView) return;
    invalidate();
    const requestId = readSequence.current;
    const controller = new AbortController();
    readAbort.current = controller;
    queryRef.current = query;
    setLoading(true);
    setReadError("");
    const current = () => requestId === readSequence.current && !controller.signal.aborted;
    try {
      const params = new URLSearchParams({ page: query.page });
      if (query.financial_year) params.set("financial_year", query.financial_year);
      if (query.account_id) params.set("account_id", query.account_id);
      const response = await fetch("/api/budget/planned?" + params, { cache: "no-store", signal: controller.signal });
      const data = await response.json();
      if (!current()) return;
      if (!response.ok || !Array.isArray(data?.planned_budget_lines) || data.planned_budget_lines.some((line: BudgetLine) =>
        (query.financial_year && line.financial_year !== Number(query.financial_year)) ||
        (query.account_id && line.account_id !== query.account_id.toLowerCase())) ||
        (data.pagination && data.pagination.page !== Number(query.page))) {
        setReadError(budgetErrorMessage(data?.error, "Unable to load budget allocations."));
        return;
      }
      const loaded: Snapshot = { lines: data.planned_budget_lines, pagination: data.pagination };
      activeSnapshot.current = loaded;
      setSnapshot(loaded);
    } catch {
      if (current()) setReadError("Unable to load budget allocations.");
    } finally {
      if (current()) setLoading(false);
    }
  }, [canView, invalidate]);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => { void load(); }, 0);
    return () => {
      window.clearTimeout(timeoutId);
      stopRead();
    };
  }, [load, stopRead]);

  useEffect(() => {
    if (!canEdit || !canView) return;
    const controller = new AbortController();
    void fetchRegistryOptions<BudgetAccount>("/api/budget/accounts", "accounts", controller.signal)
      .then((items) => { if (!controller.signal.aborted) { setAccounts(items); setOptionsError(""); } })
      .catch(() => { if (!controller.signal.aborted) setOptionsError("Unable to load eligible accounts."); });
    return () => controller.abort();
  }, [canEdit, canView]);

  function reload(query: Query = queryRef.current) {
    if (mutationPending.current) return;
    setWriteError("");
    setSuccess("");
    void load(query);
  }

  async function save(method: "POST" | "PATCH", body: Record<string, unknown>) {
    const editing = method === "PATCH";
    const fallback = editing ? "Unable to update allocation." : "Unable to create allocation.";
    mutationPending.current = true;
    setSaving(true);
    setWriteError("");
    setSuccess("");
    try {
      const response = await fetch("/api/budget/lines", {
        method,
        headers: { "content-type": "application/json" },
        body: JSON.stringify(body),
      });
      const data = await response.json();
      if (!response.ok) {
        if (response.status >= 500) throw new Error(fallback);
        const message = budgetErrorMessage(data?.error, fallback);
        if ([403, 404, 409].includes(response.status)) {
          invalidate();
          setReadError(message);
        } else setWriteError(message);
        return false;
      }
      if (data?.success !== true) throw new Error(fallback);
      setSuccess(editing ? "Budget allocation updated." : "Budget allocation created.");
      await load();
      return true;
    } catch {
      // A lost response does not prove whether the write was committed. Remove
      // editable evidence and require a fresh read before another attempt.
      invalidate();
      setLoading(false);
      setReadError(editing ? "Unable to confirm allocation update. Refresh the register before trying again." : "Unable to confirm allocation creation. Refresh the register before trying again.");
      return false;
    } finally {
      mutationPending.current = false;
      setSaving(false);
    }
  }

  async function createAllocation(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!canView || !canEdit || mutationPending.current || !activeSnapshot.current) return;
    if (await save("POST", { financial_year: Number(financialYear), account_id: accountId, planned_amount: plannedAmount.trim() })) {
      setPlannedAmount("");
    }
  }

  async function editAllocation(id: string, amount: string) {
    // Bind the action to the exact snapshot that rendered it, including a
    // same-filter refresh. Never reuse an old callback against a new result.
    if (!canView || !canEdit || mutationPending.current || !snapshot || snapshot !== activeSnapshot.current || !snapshot.lines.some(line => line.id === id)) {
      throw new Error("Unable to update allocation.");
    }
    if (!await save("PATCH", { id, planned_amount: amount.trim() })) throw new Error("Unable to update allocation.");
  }

  return (
    <div className="space-y-6">
      {canView && canEdit && (
        <form onSubmit={createAllocation} className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div>
            <h3 className="font-bold text-[#10294b]">{t("Create annual allocation")}</h3>
            <p className="mt-1 text-xs text-slate-500">{t("One allocation per account and financial year. Only active, postable accounts can be selected.")}</p>
          </div>
          <div className="grid gap-3 sm:grid-cols-3">
            <label className="text-sm font-medium text-slate-700">{t("Financial year")}
              <input required type="number" min="1" max="9999" step="1" value={financialYear} disabled={saving}
                onChange={(event) => setFinancialYear(event.target.value)}
                className="mt-1 block w-full rounded-md border border-slate-300 px-3 py-2" />
            </label>
            <BudgetRegisterPicker label={t("Account")} language={language}
              value={accountId} onChange={setAccountId} required disabled={saving}
              options={accounts.map(account => ({id:account.account_id,label:`${account.account_code} · ${account.account_name} (${account.account_type})`}))}
              className="mt-1 block w-full rounded-md border border-slate-300 bg-white px-3 py-2"/>
            <label className="text-sm font-medium text-slate-700">{t("Planned amount")}
              <input required inputMode="decimal" disabled={saving} value={plannedAmount} onChange={(event) => setPlannedAmount(event.target.value)}
                placeholder="0.00" className="mt-1 block w-full rounded-md border border-slate-300 px-3 py-2 font-mono" />
            </label>
          </div>
          <button type="submit" disabled={saving || loading || !snapshot || accounts.length === 0}
            className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">
            {saving ? t("Saving…") : t("Create allocation")}
          </button>
        </form>
      )}

      {optionsError && <p role="alert" className="text-red-800">{budgetRegisterText(optionsError, language)}</p>}
      {writeError && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{budgetRegisterText(writeError, language)}</p>}
      {success && <p role="status" aria-live="polite" className="rounded-lg border border-green-200 bg-green-50 p-3 text-sm text-green-800">{t(success)}</p>}
      <BudgetManagementRegister lines={snapshot?.lines ?? []} loading={loading} error={readError} mutating={saving}
        canView={canView} canEdit={canEdit && !!snapshot} pagination={snapshot?.pagination} onPage={n=>reload({...queryRef.current,page:String(n)})} onFilter={(financial_year,account_id)=>reload({page:"1",financial_year,account_id})} onRefresh={() => reload()} onEdit={editAllocation} />
    </div>
  );
}
