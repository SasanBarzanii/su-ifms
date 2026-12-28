"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";
import {budgetErrorMessage,budgetRegisterText} from "./budget-register-copy";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import type {RegistryMeta} from "@/src/lib/operational-registry";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";

type PlannedBudgetLine = {
  id: string;
  financial_year: number;
  account_id: string;
  account_code: string | null;
  account_name: string | null;
  planned_amount: string;
};

type PlannedBudgetRegisterProps = {
  lines: PlannedBudgetLine[];
  loading: boolean;
  error: string;
  canView: boolean;
  onFilter: (event: FormEvent<HTMLFormElement>) => void;
  pagination?:RegistryMeta; onPage?:(page:number)=>void;
};

export function PlannedBudgetRegister({
  lines,
  loading,
  error,
  canView,
  onFilter,pagination,onPage,
}: PlannedBudgetRegisterProps) {
  const { t,language } = useAccountingUi();
  if (!canView) {
    return (
      <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
        <h2 className="font-bold text-[#10294b]">{t("Planned Budget")}</h2>
        <p className="mt-2 text-sm text-slate-600" role="status">
          {t("Your account does not have budget.view permission.")}
        </p>
      </section>
    );
  }

  return (
    <section className="space-y-5">
      <header>
        <h2 className="text-xl font-bold text-[#10294b]">{t("Planned Budget")}</h2>
        <p className="mt-1 text-sm text-slate-600">
          {t("Stored planned amounts only. This view does not show availability, reservations, commitments, expenditure, liabilities, or payments.")}
        </p>
      </header>

      <form onSubmit={onFilter} className="flex flex-wrap items-end gap-3 rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
        <label className="text-sm">{t("Financial year")}
          <input name="financial_year" inputMode="numeric" pattern="[1-9][0-9]{0,3}" maxLength={4} className="mt-1 block w-40 rounded-md border p-2" />
        </label>
        <label className="text-sm">{t("Account ID")}
          <input name="account_id" aria-label={t("Filter by account ID")} className="mt-1 block w-72 max-w-full rounded-md border p-2 font-mono text-xs" />
        </label>
        <button className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t("Filter planned rows")}</button>
      </form>

      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{budgetRegisterText(error, language)}</p>}
      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
        {loading ? <p className="p-5 text-sm text-slate-500">{t("Loading planned budget rows…")}</p> : error ? null : lines.length === 0 ? (
          <p className="p-5 text-sm text-slate-500">{t("No planned budget rows found.")}</p>
        ) : (
          <table className="w-full min-w-[600px] text-left text-sm">
            <thead><tr className="border-b text-slate-500"><th className="p-3">{t("Financial year")}</th><th className="p-3">{t("Account")}</th><th className="p-3">{t("Planned amount")}</th></tr></thead>
            <tbody>{lines.map((line) => (
              <tr key={line.id} className="border-b last:border-0">
                <td className="p-3">{line.financial_year}</td>
                <td className="p-3">{line.account_code && line.account_name ? `${line.account_code} · ${line.account_name}` : `${t("Account")} ${line.account_id}`}</td>
                <td className="p-3 font-mono tabular-nums">{line.planned_amount}</td>
              </tr>
            ))}</tbody>
          </table>
        )}
      </div>
      {onPage&&<OperationalRegistryPager meta={error || loading ? undefined : pagination} onPage={onPage} loading={loading} language={language}/>}
    </section>
  );
}

export default function PlannedBudgetPanel({ canView }: { canView: boolean }) {
  const { language } = useAccountingUi();
  const [pagination,setPagination]=useState<RegistryMeta>();
  const [query,setQuery]=useState("");
  const [lines, setLines] = useState<PlannedBudgetLine[]>([]);
  const [loading, setLoading] = useState(canView);
  const [error, setError] = useState("");
  const sequence = useRef(0);
  const activeRequest = useRef<AbortController | null>(null);

  const stopRead = useCallback(() => { sequence.current++; activeRequest.current?.abort(); }, []);

  const load = useCallback(async (params = "") => {
    if (!canView) return;
    stopRead();
    const id = sequence.current;
    const controller = new AbortController();
    activeRequest.current = controller;
    const current = () => id === sequence.current && !controller.signal.aborted;
    setLines([]);setPagination(undefined);
    setLoading(true);
    setError("");
    try {
      const response = await fetch(`/api/budget/planned${params}`, { cache: "no-store", signal:controller.signal });
      const data = await response.json();
      if (!current()) return;
      if (!response.ok || !Array.isArray(data?.planned_budget_lines)) {
        setError(budgetErrorMessage(data?.error, "Unable to load planned budget rows."));
        return;
      }
      setLines(data.planned_budget_lines);setPagination(data.pagination);
    } catch {
      if (current()) setError("Unable to load planned budget rows.");
    } finally {
      if (current()) setLoading(false);
    }
  }, [canView, stopRead]);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => void load(), 0);
    return () => { window.clearTimeout(timeoutId); stopRead(); };
  }, [load, stopRead]);

  function filter(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const values = new FormData(event.currentTarget);
    const params = new URLSearchParams();
    for (const name of ["financial_year", "account_id"]) {
      const value = String(values.get(name) ?? "").trim();
      if (value) params.set(name, value);
    }
    const term=params.toString();setQuery(term);void load(term?"?"+term:"");
  }

  return <PlannedBudgetRegister lines={lines} loading={loading} error={budgetRegisterText(error,language)} canView={canView} onFilter={filter} pagination={pagination} onPage={n=>{const params=new URLSearchParams(query);params.set("page",String(n));void load("?"+params);}} />;
}
