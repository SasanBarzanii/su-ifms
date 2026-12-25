"use client";

import Link from "next/link";
import { useCallback, useEffect, useRef, useState } from "react";
import { formatMonetaryAmount } from "@/src/lib/journal-entry-validation";
import { getLedgerTieOut } from "@/src/lib/general-ledger";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";
import { ledgerAccountName, ledgerCount, ledgerDate, ledgerErrorKey, ledgerParentLabel, ledgerRangeLabel, ledgerText, type LedgerError, type LedgerText } from "@/src/lib/general-ledger-copy";
import type { GeneralLedgerAccount, GeneralLedgerResponse, LedgerActivityPage, LedgerDateRange } from "@/src/lib/general-ledger";

class LedgerRequestError extends Error {
  constructor(readonly key: LedgerError) {
    super(key);
  }
}

async function readLedgerResponse<T>(response: Response, fallback: LedgerError): Promise<T> {
  const data = await response.json().catch(() => null);
  if (!response.ok || !data) {
    throw new LedgerRequestError(ledgerErrorKey(data?.code, response.status, fallback));
  }
  return data as T;
}

const accountTypes = new Set<string>(["asset", "liability", "equity", "revenue", "expense"]);

export default function GeneralLedgerPanel({ language }: { language: string }) {
  const t = (key: LedgerText) => ledgerText(key, language);
  const [ledger, setLedger] = useState<GeneralLedgerResponse | null>(null);
  const [selectedAccountId, setSelectedAccountId] = useState("");
  const [activity, setActivity] = useState<LedgerActivityPage | null>(null);
  const [activityLoading, setActivityLoading] = useState(false);
  const [startDate, setStartDate] = useState("");
  const [endDate, setEndDate] = useState("");
  const [appliedRange, setAppliedRange] = useState<LedgerDateRange>({
    startDate: null,
    endDate: null,
  });
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<LedgerError | null>(null);
  const latestLedgerRequestId = useRef(0);
  const selectedAccountIdRef = useRef("");
  const appliedRangeRef = useRef<LedgerDateRange>(appliedRange);

  const loadActivity = useCallback(async (accountId: string, page: number, range: LedgerDateRange) => {
    const requestId = ++latestLedgerRequestId.current;
    setActivityLoading(true);
    try {
      const params = new URLSearchParams({ account_id: accountId, page: String(page), page_size: "50" });
      if (range.startDate) params.set("start_date", range.startDate);
      if (range.endDate) params.set("end_date", range.endDate);
      const response = await fetch(`/api/accounting/general-ledger?${params}`, { cache: "no-store" });
      const data = await readLedgerResponse<{ activity: LedgerActivityPage }>(response, "loadActivityFailed");
      if (requestId === latestLedgerRequestId.current) {
        setActivity(data.activity);
        setSelectedAccountId(accountId);
        selectedAccountIdRef.current = accountId;
        setError(null);
      }
    } catch (cause) {
      if (requestId === latestLedgerRequestId.current) {
        console.error("General Ledger activity loading failed:");
        setError(cause instanceof LedgerRequestError ? cause.key : "loadActivityFailed");
      }
    } finally {
      if (requestId === latestLedgerRequestId.current) setActivityLoading(false);
    }
  }, []);

  const loadLedger = useCallback(async (range: LedgerDateRange) => {
    const requestId = ++latestLedgerRequestId.current;
    setError(null);
    setLoading(true);
    setRefreshing(true);
    setActivityLoading(false);
    appliedRangeRef.current = range;
    try {
      const params = new URLSearchParams();
      if (range.startDate) params.set("start_date", range.startDate);
      if (range.endDate) params.set("end_date", range.endDate);
      const query = params.toString();
      const response = await fetch(query ? `/api/accounting/general-ledger?${query}` : "/api/accounting/general-ledger", { cache: "no-store" });
      const { ledger: summary } = await readLedgerResponse<{ ledger: GeneralLedgerResponse }>(response, "loadLedgerFailed");
      const accountId = summary.accounts.some((account) => account.id === selectedAccountIdRef.current)
        ? selectedAccountIdRef.current
        : summary.accounts[0]?.id ?? "";
      let nextActivity: LedgerActivityPage | null = null;
      if (accountId) {
        const activityParams = new URLSearchParams({ account_id: accountId, page: "1", page_size: "50" });
        if (range.startDate) activityParams.set("start_date", range.startDate);
        if (range.endDate) activityParams.set("end_date", range.endDate);
        const activityResponse = await fetch(`/api/accounting/general-ledger?${activityParams}`, { cache: "no-store" });
        const activityData = await readLedgerResponse<{ activity: LedgerActivityPage }>(activityResponse, "loadActivityFailed");
        nextActivity = activityData.activity;
      }
      if (requestId === latestLedgerRequestId.current) {
        setLedger(summary);
        setActivity(nextActivity);
        setSelectedAccountId(accountId);
        selectedAccountIdRef.current = accountId;
      }
    } catch (cause) {
      if (requestId === latestLedgerRequestId.current) {
        console.error("General Ledger loading error:");
        setError(cause instanceof LedgerRequestError ? cause.key : "loadLedgerFailed");
      }
    } finally {
      if (requestId === latestLedgerRequestId.current) {
        setLoading(false);
        setRefreshing(false);
      }
    }
  }, []);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => {
      void loadLedger({ startDate: null, endDate: null });
    }, 0);

    return () => window.clearTimeout(timeoutId);
  }, [loadLedger]);

  const selectedAccount =
    ledger?.accounts.find((account) => account.id === selectedAccountId) ??
    ledger?.accounts[0] ??
    null;
  const selectedAccountWithActivity = selectedAccount
    ? { ...selectedAccount, transactions: activity?.account_id === selectedAccount.id ? activity.transactions : [] }
    : null;
  const hasAppliedRange = Boolean(
    appliedRange.startDate || appliedRange.endDate
  );
  const appliedRangeLabel = ledgerRangeLabel(appliedRange, language);

  return (
    <section {...workspaceLanguage(language)} className="space-y-6">
      <form
        className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm"
        onSubmit={(event) => {
          event.preventDefault();
          const range = {
            startDate: startDate || null,
            endDate: endDate || null,
          };
          setAppliedRange(range);
          setLoading(true);
          void loadLedger(range);
        }}
      >
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-[1fr_1fr_auto_auto] lg:items-end">
          <label className="block text-sm font-medium text-slate-600">
            {t("startDate")}
            <input
              type="date"
              value={startDate}
              onChange={(event) => setStartDate(event.target.value)}
              className="mt-1 block w-full rounded-lg border border-slate-300 px-3 py-2 text-[#10294b]"
            />
          </label>
          <label className="block text-sm font-medium text-slate-600">
            {t("endDate")}
            <input
              type="date"
              value={endDate}
              onChange={(event) => setEndDate(event.target.value)}
              className="mt-1 block w-full rounded-lg border border-slate-300 px-3 py-2 text-[#10294b]"
            />
          </label>
          <button
            type="submit"
            className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66]"
          >
            {t("applyDates")}
          </button>
          <button
            type="button"
            onClick={() => {
              const range = { startDate: null, endDate: null };
              setStartDate("");
              setEndDate("");
              setAppliedRange(range);
              setLoading(true);
              void loadLedger(range);
            }}
            className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50"
          >
            {t("clearDates")}
          </button>
        </div>
        <p className="mt-3 text-xs text-slate-500">{appliedRangeLabel}</p>
      </form>

      {loading ? (
        <div role="status" className="rounded-xl border border-slate-200 bg-white p-12 text-center shadow-sm">
          <p className="font-semibold text-[#10294b]">
            {t("loadingLedger")}
          </p>
        </div>
      ) : error ? (
        <div className="rounded-xl border border-slate-200 bg-white p-8 text-center shadow-sm">
          <p role="alert" className="font-semibold text-red-700">{t(error)}</p>
          <button
            onClick={() => {
              setLoading(true);
              void loadLedger(appliedRange);
            }}
            className="mt-4 rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white"
          >
            {t("retry")}
          </button>
        </div>
      ) : ledger && ledger.accounts.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center shadow-sm">
          <h3 className="font-bold text-[#10294b]">
            {t(hasAppliedRange ? "noActivityInRange" : "noActivity")}
          </h3>
          <p className="mt-2 text-sm text-slate-500">
            {t(hasAppliedRange ? "noLinesInRange" : "noLines")}
          </p>
          <p className="mt-2 text-sm text-slate-500">
            {t(hasAppliedRange ? "noOpeningInRange" : "noOpening")}
          </p>
          <p className="mt-2 text-sm text-slate-500">{t("balanceScope")}</p>
          <p className="mt-4 text-sm font-semibold text-[#10294b]">
            {t("debitCreditTotals")}{" "}
            <bdi dir="ltr">{ledger.debit_total} / {ledger.credit_total}</bdi>
          </p>
        </div>
      ) : ledger && selectedAccount ? (
        <>
          <LedgerTotalsSummary
            language={language}
            debitTotal={ledger.debit_total}
            creditTotal={ledger.credit_total}
            dateFiltered={hasAppliedRange}
          />
          <LedgerAccountActivity
            language={language}
            account={selectedAccountWithActivity ?? selectedAccount}
            refreshing={refreshing}
            onRefresh={() => {
              void loadLedger(appliedRange);
            }}
            activityLoading={activityLoading}
            activityPage={activity?.account_id === selectedAccount.id ? activity.page : 1}
            activityHasMore={activity?.account_id === selectedAccount.id && activity.has_more}
            onSelectAccount={(accountId) => void loadActivity(accountId, 1, appliedRangeRef.current)}
            onPreviousActivityPage={() => void loadActivity(selectedAccount.id, Math.max(1, (activity?.page ?? 1) - 1), appliedRangeRef.current)}
            onNextActivityPage={() => void loadActivity(selectedAccount.id, (activity?.page ?? 1) + 1, appliedRangeRef.current)}
            accounts={ledger.accounts}
            openingBalanceAvailable={ledger.opening_balance_available}
          />
        </>
      ) : null}
    </section>
  );
}

function LedgerTotalsSummary({
  language,
  debitTotal,
  creditTotal,
  dateFiltered,
}: {
  language: string;
  debitTotal: string;
  creditTotal: string;
  dateFiltered: boolean;
}) {
  const t = (key: LedgerText) => ledgerText(key, language);
  const { balanced } = getLedgerTieOut(debitTotal, creditTotal);
  const status = dateFiltered ? (balanced ? "balancedRange" : "unbalancedRange") : (balanced ? "balanced" : "unbalanced");

  return (
    <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <h3 className="font-bold text-[#10294b]">
        {t(dateFiltered ? "filteredTotals" : "overallTotals")}
      </h3>
      <p className="mt-2 text-sm text-slate-600">{t("balanceScope")}</p>
      <div className="mt-4 grid gap-4 sm:grid-cols-2">
        <div>
          <p className="text-sm text-slate-500">{t("debits")}</p>
          <p className="mt-1 text-xl font-bold tabular-nums text-[#10294b]">
            <bdi dir="ltr">{debitTotal}</bdi>
          </p>
        </div>
        <div>
          <p className="text-sm text-slate-500">{t("credits")}</p>
          <p className="mt-1 text-xl font-bold tabular-nums text-[#10294b]">
            <bdi dir="ltr">{creditTotal}</bdi>
          </p>
        </div>
      </div>
      <p
        role="status"
        aria-live="polite"
        className={`mt-4 rounded-lg px-3 py-2 text-sm font-semibold ${
          balanced
            ? "bg-green-50 text-green-800"
            : "bg-red-50 text-red-800"
        }`}
      >
        {t(status)}
      </p>
    </div>
  );
}

function LedgerAccountActivity({
  language,
  account,
  accounts,
  openingBalanceAvailable,
  refreshing,
  onRefresh,
  onSelectAccount,
  activityLoading,
  activityPage,
  activityHasMore,
  onPreviousActivityPage,
  onNextActivityPage,
}: {
  language: string;
  account: GeneralLedgerAccount;
  accounts: GeneralLedgerAccount[];
  openingBalanceAvailable: boolean;
  refreshing: boolean;
  onRefresh: () => void;
  onSelectAccount: (id: string) => void;
  activityLoading: boolean;
  activityPage: number;
  activityHasMore: boolean;
  onPreviousActivityPage: () => void;
  onNextActivityPage: () => void;
}) {
  const t = (key: LedgerText) => ledgerText(key, language);
  const accountType = accountTypes.has(account.account_type) ? t(account.account_type as LedgerText) : t("unknown");
  const normalBalance = account.normal_balance === "debit" || account.normal_balance === "credit" ? t(account.normal_balance) : t("unknown");
  return (
    <>
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("account")}</p>
          <p className="mt-2 font-bold text-[#10294b]">
            <bdi dir="ltr">{account.account_code}</bdi> · <bdi>{ledgerAccountName(account, language)}</bdi>
          </p>
          <p className="mt-1 text-xs text-slate-500">
            {t("accountType")}: {accountType} · {t("normal")}: {normalBalance}
          </p>
          <p className="mt-1 text-xs text-slate-500">
            {account.parent_account ? (
              <>{t("parent")} <bdi dir="ltr">{account.parent_account.account_code}</bdi> · <bdi>{ledgerAccountName(account.parent_account, language)}</bdi></>
            ) : ledgerParentLabel(account, language)}
          </p>
        </div>
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("debits")}</p>
          <p className="mt-2 text-2xl font-bold text-[#10294b]">
            <bdi dir="ltr">{account.debit_total}</bdi>
          </p>
        </div>
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("credits")}</p>
          <p className="mt-2 text-2xl font-bold text-[#10294b]">
            <bdi dir="ltr">{account.credit_total}</bdi>
          </p>
        </div>
      </div>

      <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-end justify-between gap-3 border-b border-slate-200 p-5">
          <div className="min-w-0">
            <label
              htmlFor="ledger-account"
              className="mb-2 block text-sm font-semibold text-[#10294b]"
            >
              {t("activity")}
            </label>
            <select
              id="ledger-account"
              value={account.id}
              onChange={(event) => onSelectAccount(event.target.value)}
              className="w-full max-w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            >
              {accounts.map((item) => (
                <option key={item.id} value={item.id}>
                  {`${item.account_code} · ${ledgerAccountName(item, language)} (${ledgerParentLabel(item, language)})`}
                </option>
              ))}
            </select>
            {!openingBalanceAvailable && <p className="mt-2 text-xs text-slate-500">{t("openingExplanation")}</p>}
          </div>
          <button
            onClick={onRefresh}
            disabled={refreshing}
            className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50 disabled:opacity-50"
          >
            {t(refreshing ? "refreshing" : "refresh")}
          </button>
        </div>

        {activityLoading ? (
          <p role="status" className="p-8 text-center text-sm text-slate-500">{t("loadingActivity")}</p>
        ) : account.transactions.length === 0 ? (
          <p className="p-8 text-center text-sm text-slate-500">
            {t("noAccountActivity")}
          </p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[42rem] text-start text-sm">
              <thead className="bg-slate-100 text-xs text-slate-500">
                <tr>
                  <th scope="col" className="p-3">{t("date")}</th>
                  <th scope="col" className="p-3">{t("journal")}</th>
                  <th scope="col" className="p-3">{t("journalDesc")}</th>
                  <th scope="col" className="p-3">{t("lineDesc")}</th>
                  <th scope="col" className="p-3 text-end">{t("debit")}</th>
                  <th scope="col" className="p-3 text-end">{t("credit")}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {account.transactions.map((transaction) => (
                  <tr key={transaction.line_id}>
                    <td className="p-3 whitespace-nowrap">
                      <time dateTime={transaction.date}>{ledgerDate(transaction.date, language)}</time>
                    </td>
                    <td className="p-3">
                      <Link
                        href={`/journal-entries/${transaction.journal_entry_id}`}
                        className="font-semibold text-[#10294b] underline"
                      >
                        <bdi>{transaction.journal_number}</bdi>
                      </Link>
                    </td>
                    <td className="p-3">
                      <bdi>{transaction.journal_description}</bdi>
                      {transaction.reference_number && <> · <bdi>{transaction.reference_number}</bdi></>}
                    </td>
                    <td className="p-3">
                      <bdi>{transaction.line_description || "—"}</bdi>
                    </td>
                    <td className="p-3 text-end tabular-nums">
                      <bdi dir="ltr">{formatMonetaryAmount(transaction.debit) ?? "—"}</bdi>
                    </td>
                    <td className="p-3 text-end tabular-nums">
                      <bdi dir="ltr">{formatMonetaryAmount(transaction.credit) ?? "—"}</bdi>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 p-4">
          <p className="text-xs text-slate-500">{ledgerText("paging", language, { page: ledgerCount(activityPage, language), limit: ledgerCount(50, language) })}</p>
          <div className="flex gap-2">
            <button type="button" onClick={onPreviousActivityPage} disabled={activityLoading || activityPage <= 1} className="rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50">{t("previous")}</button>
            <button type="button" onClick={onNextActivityPage} disabled={activityLoading || !activityHasMore} className="rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50">{t("next")}</button>
          </div>
        </div>
      </div>
    </>
  );
}
