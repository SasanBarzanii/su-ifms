"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import type {RegistryMeta} from "@/src/lib/operational-registry";
import { useCallback, useEffect, useState, type FormEvent } from "react";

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
  onEdit,pagination,onPage,onFilter,
}: {
  lines: BudgetLine[];
  loading: boolean;
  error: string;
  canView: boolean;
  canEdit: boolean;
  onRefresh: () => void;
  onEdit: (id: string, amount: string) => Promise<void>;
  pagination?:RegistryMeta;onPage?:(page:number)=>void;onFilter?:(financialYear:string,account:string)=>void;
}) {
  const { t,language } = useAccountingUi();
  const [editingId, setEditingId] = useState("");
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
        <button type="button" onClick={onRefresh} disabled={loading}
          className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] disabled:opacity-50">
          {loading ? t("Refreshing…") : t("Refresh")}
        </button>
      </header>

      {onFilter&&<form onSubmit={e=>{e.preventDefault();const form=new FormData(e.currentTarget);onFilter(String(form.get("financial_year")??""),String(form.get("account_id")??""));}} className="flex flex-wrap items-end gap-2"><label>{t("Financial year")}<input name="financial_year" type="number" min="1" max="9999" className="ml-2 rounded border p-2"/></label><label>{t("Account ID")}<input name="account_id" className="ml-2 rounded border p-2"/></label><button className="rounded border p-2">{t("Filter planned rows")}</button></form>}
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{t(error)}</p>}

      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
        {loading ? <p className="p-5 text-sm text-slate-500">{t("Loading budget allocations…")}</p> : lines.length === 0 ? (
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
                  : `Account ${line.account_id}`}</td>
                <td className="p-3 text-right font-mono tabular-nums">
                  {editingId === line.id ? (
                    <input aria-label={`Planned amount for ${line.account_code ?? line.account_id}`}
                      inputMode="decimal" value={amount} onChange={(event) => setAmount(event.target.value)}
                      className="w-44 rounded-md border border-slate-300 px-2 py-1 text-right" />
                  ) : line.planned_amount}
                </td>
                {canEdit && <td className="p-3">
                  {editingId === line.id ? (
                    <div className="flex gap-2">
                      <button type="button" disabled={saving} onClick={async () => {
                        setSaving(true);
                        try { await onEdit(line.id, amount); setEditingId(""); }
                        catch { /* The parent exposes the sanitized error state. */ }
                        finally { setSaving(false); }
                      }} className="rounded-md bg-[#10294b] px-3 py-1.5 text-xs font-semibold text-white disabled:opacity-50">
                        {saving ? t("Saving…") : t("Save")}
                      </button>
                      <button type="button" disabled={saving} onClick={() => setEditingId("")}
                        className="rounded-md border px-3 py-1.5 text-xs">{t("Cancel")}</button>
                    </div>
                  ) : (
                    <button type="button" onClick={() => { setEditingId(line.id); setAmount(line.planned_amount); }}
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
      {onPage&&<OperationalRegistryPager meta={pagination} onPage={onPage} loading={loading} language={language}/>}
      <p className="text-xs text-slate-500">{t("Allocation creation and amount changes are recorded in the audit log.")}</p>
    </section>
  );
}

export default function BudgetManagementPanel({ canView, canEdit }: { canView: boolean; canEdit: boolean }) {
  const { t } = useAccountingUi();
  const [pagination,setPagination]=useState<RegistryMeta>();
  const [query,setQuery]=useState({page:"1",financial_year:"",account_id:""});
  const [lines, setLines] = useState<BudgetLine[]>([]);
  const [accounts, setAccounts] = useState<BudgetAccount[]>([]);
  const [loading, setLoading] = useState(canView);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");
  const [financialYear, setFinancialYear] = useState(String(new Date().getFullYear()));
  const [accountId, setAccountId] = useState("");
  const [plannedAmount, setPlannedAmount] = useState("");
  const [saving, setSaving] = useState(false);

  const load = useCallback(async () => {
    if (!canView) return;
    setLoading(true);
    setError("");
    try {
      const params=new URLSearchParams({page:query.page});if(query.financial_year)params.set("financial_year",query.financial_year);if(query.account_id)params.set("account_id",query.account_id);
      const response = await fetch("/api/budget/planned?"+params, { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load budget allocations.");
      setLines(data.planned_budget_lines ?? []);setPagination(data.pagination);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to load budget allocations.");
    } finally {
      setLoading(false);
    }
  }, [canView,query]);

  useEffect(() => { const timeoutId = window.setTimeout(() => { void load(); }, 0); return () => window.clearTimeout(timeoutId); }, [load]);

  useEffect(() => {
    if (!canEdit) return;
    let active = true;
    void fetch("/api/budget/accounts", { cache: "no-store" })
      .then(async (response) => {
        const data = await response.json();
        if (!response.ok) throw new Error(data.error || "Unable to load eligible accounts.");
        if (active) setAccounts(data.accounts ?? []);
      })
      .catch((cause) => {
        if (active) setError(cause instanceof Error ? cause.message : "Unable to load eligible accounts.");
      });
    return () => { active = false; };
  }, [canEdit]);

  async function createAllocation(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setSaving(true);
    setError("");
    setSuccess("");
    try {
      const response = await fetch("/api/budget/lines", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          financial_year: Number(financialYear),
          account_id: accountId,
          planned_amount: plannedAmount.trim(),
        }),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to create allocation.");
      setSuccess("Budget allocation created.");
      setPlannedAmount("");
      await load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Unable to create allocation.");
    } finally {
      setSaving(false);
    }
  }

  async function editAllocation(id: string, amount: string) {
    setError("");
    setSuccess("");
    const response = await fetch("/api/budget/lines", {
      method: "PATCH",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ id, planned_amount: amount.trim() }),
    });
    const data = await response.json();
    if (!response.ok) {
      setError(data.error || "Unable to update allocation.");
      throw new Error(data.error || "Unable to update allocation.");
    }
    setSuccess("Budget allocation updated.");
    await load();
  }

  return (
    <div className="space-y-6">
      {canEdit && (
        <form onSubmit={createAllocation} className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div>
            <h3 className="font-bold text-[#10294b]">{t("Create annual allocation")}</h3>
            <p className="mt-1 text-xs text-slate-500">{t("One allocation per account and financial year. Only active, postable accounts can be selected.")}</p>
          </div>
          <div className="grid gap-3 sm:grid-cols-3">
            <label className="text-sm font-medium text-slate-700">{t("Financial year")}
              <input required type="number" min="1" max="9999" step="1" value={financialYear}
                onChange={(event) => setFinancialYear(event.target.value)}
                className="mt-1 block w-full rounded-md border border-slate-300 px-3 py-2" />
            </label>
            <label className="text-sm font-medium text-slate-700 sm:col-span-1">{t("Account")}
              <select required value={accountId} onChange={(event) => setAccountId(event.target.value)}
                className="mt-1 block w-full rounded-md border border-slate-300 bg-white px-3 py-2">
                <option value="">{t("Select an eligible account")}</option>
                {accounts.map((account) => <option key={account.account_id} value={account.account_id}>
                  {account.account_code} · {account.account_name} ({account.account_type})
                </option>)}
              </select>
            </label>
            <label className="text-sm font-medium text-slate-700">{t("Planned amount")}
              <input required inputMode="decimal" value={plannedAmount} onChange={(event) => setPlannedAmount(event.target.value)}
                placeholder="0.00" className="mt-1 block w-full rounded-md border border-slate-300 px-3 py-2 font-mono" />
            </label>
          </div>
          <button type="submit" disabled={saving || accounts.length === 0}
            className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">
            {saving ? t("Saving…") : t("Create allocation")}
          </button>
        </form>
      )}

      {success && <p role="status" aria-live="polite" className="rounded-lg border border-green-200 bg-green-50 p-3 text-sm text-green-800">{t(success)}</p>}
      <BudgetManagementRegister lines={lines} loading={loading} error={t(error)}
        canView={canView} canEdit={canEdit} pagination={pagination} onPage={n=>setQuery(x=>({...x,page:String(n)}))} onFilter={(financial_year,account_id)=>setQuery({page:"1",financial_year,account_id})} onRefresh={() => void load()} onEdit={editAllocation} />
    </div>
  );
}
