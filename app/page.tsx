
"use client";

import PurchaseRequisitionsPanel from "@/components/purchase-requisitions-panel";
import BudgetWorkflowPanel from "@/components/budget-workflow-panel";
import PayrollPanel from "@/components/payroll-panel";
import { payrollCopy, payrollLanguage } from "@/src/lib/payroll-ui-copy";
import SourceJournalsPanel from "@/components/source-journals-panel";
import { useCallback, useEffect, useRef, useState } from "react";
import Link from "next/link";
import LogoutButton from "@/components/logout-button";
import { BrandMarks, BrandWelcome } from "@/components/brand-experience";
import UserProfile from "@/components/user-profile";
import AccountingPeriodsPanel from "@/components/accounting-periods-panel";
import ProcurementPanel from "@/components/procurement-panel";
import ExpensesPanel from "@/components/expenses-panel";
import ExchangeRatesPanel from "@/components/exchange-rates-panel";
import BudgetManagementPanel from "@/components/budget-management-panel";
import FixedAssetsPanel from "@/components/fixed-assets-panel";
import StudentFinancePanel from "@/components/student-finance-panel";
import TuitionInstallmentsPanel from "@/components/tuition-installments-panel";
import TuitionReportsPanel from "@/components/tuition-reports-panel";
import StudentGrantsPanel from "@/components/student-grants-panel";
import SettingsUsersPanel from "@/components/settings-users-panel";
import AuditCompliancePanel from "@/components/audit-compliance-panel";
import HumanResourcesPanel from "@/components/human-resources-panel";
import AttendanceSchedulingPanel from "@/components/attendance-scheduling-panel";
import { canAccessModule } from "@/src/lib/module-permissions";
import {
  formatMonetaryAmount,
  formatMonetaryTotal,
} from "@/src/lib/journal-entry-validation";
import {
  getLedgerParentContext,
  getLedgerTieOut,
} from "@/src/lib/general-ledger";
import type {
  GeneralLedgerAccount,
  GeneralLedgerResponse,
  LedgerActivityPage,
  LedgerDateRange,
} from "@/src/lib/general-ledger";

const modules = [
  { name: "Executive Dashboard", icon: "◫", group: "OVERVIEW" },
  { name: "General Ledger", icon: "▤", group: "FINANCE" },
  { name: "Journal Entries", icon: "≡", group: "FINANCE" },
  { name: "Accounting Periods", icon: "◷", group: "FINANCE" },
  { name: "Chart of Accounts", icon: "▦", group: "FINANCE" },
  { name: "Student Finance", icon: "♙", group: "UNIVERSITY" },
  { name: "Tuition & Installments", icon: "▣", group: "UNIVERSITY" },
  { name: "Student Grants & Financial Assistance", icon: "◇", group: "UNIVERSITY" },
  { name: "Human Resources", icon: "♧", group: "WORKFORCE" },
  { name: "Attendance & Scheduling", icon: "◷", group: "WORKFORCE" },
  { name: "Payroll", icon: "＄", group: "WORKFORCE" },
  { name: "Procurement", icon: "▱", group: "OPERATIONS" },
  { name: "Expenses & Suppliers", icon: "▧", group: "OPERATIONS" },
  { name: "Budgets & Assets", icon: "◈", group: "OPERATIONS" },
  { name: "Financial Reports", icon: "▥", group: "REPORTING" },
  { name: "Audit & Compliance", icon: "✓", group: "REPORTING" },
  { name: "Settings & Users", icon: "⚙", group: "SYSTEM" },
];

const translations: Record<string, { title: string; subtitle: string }> = {
  EN: {
    title: "Executive Dashboard",
    subtitle: "Soran University Integrated Financial Management System",
  },
  KU: {
    title: "داشبۆردی بەڕێوەبەرایەتی",
    subtitle: "سیستەمی یەکگرتووی بەڕێوەبردنی دارایی زانکۆی سۆران",
  },
  AR: {
    title: "لوحة المعلومات التنفيذية",
    subtitle: "نظام الإدارة المالية المتكامل لجامعة سوران",
  },
};

type JournalLine = {
  id: string;
  line_number: number;
  description: string | null;
  debit: string;
  credit: string;
  chart_of_accounts: {
    account_code: string;
    account_name: string;
    account_name_ku: string | null;
    account_name_ar: string | null;
  } | null;
};

type JournalEntry = {
  id: string;
  entry_number: string;
  entry_date: string;
  description: string;
  reference_number: string | null;
  status: string;
  created_at: string;
  posted_at: string | null;
  accounting_period_id: string | null;
  journal_entry_lines: JournalLine[];
};

function formatDate(value: string) {
  if (!value) return "—";

  return new Date(`${value.slice(0, 10)}T00:00:00`).toLocaleDateString(
    "en-GB"
  );
}

function statusStyle(status: string) {
  switch (status) {
    case "posted":
      return "bg-green-100 text-green-800";
    case "submitted":
      return "bg-blue-100 text-blue-800";
    case "reversed":
      return "bg-red-100 text-red-800";
    default:
      return "bg-amber-100 text-amber-800";
  }
}

function JournalEntriesPanel({ canCreate }: { canCreate: boolean }) {
  const [entries, setEntries] = useState<JournalEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [refreshing, setRefreshing] = useState(false);

  async function loadEntries() {
    try {
      setError("");

      const response = await fetch("/api/accounting/journal-entries", {
        cache: "no-store",
      });

      const data = await response.json();

      if (!response.ok) {
        throw new Error(
          data.error || "Unable to load journal entries."
        );
      }

      setEntries(data.entries ?? []);
    } catch (err) {
      console.error("Journal entries loading error:");

      setError(
        err instanceof Error
          ? err.message
          : "An unexpected error occurred."
      );
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }

  useEffect(() => {
    const timeoutId = window.setTimeout(() => {
      void loadEntries();
    }, 0);

    return () => window.clearTimeout(timeoutId);
  }, []);

  const totalDebit = formatMonetaryTotal(
    entries.flatMap((entry) =>
      entry.journal_entry_lines.map((line) => line.debit)
    )
  );

  const totalCredit = formatMonetaryTotal(
    entries.flatMap((entry) =>
      entry.journal_entry_lines.map((line) => line.credit)
    )
  );

  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Total Journal Entries</p>
          <p className="mt-3 text-3xl font-bold text-[#10294b]">
            {loading ? "—" : entries.length}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            Retrieved from the accounting database
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Total Debits</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading ? "—" : totalDebit ?? "Unable to calculate"}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            Across retrieved entries
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Total Credits</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading ? "—" : totalCredit ?? "Unable to calculate"}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            Across retrieved entries
          </p>
        </div>
      </div>

      <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 p-5">
          <div>
            <h3 className="font-bold text-[#10294b]">
              Journal Entry Register
            </h3>
            <p className="mt-1 text-xs text-slate-500">
              Latest 100 entries from the accounting database
            </p>
          </div>

          <div className="flex flex-wrap gap-2">
            {canCreate && (
              <Link
                href="/journal-entries/new"
                className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66]"
              >
                + Create Journal Entry
              </Link>
            )}

            <button
              onClick={() => {
                setRefreshing(true);
                loadEntries();
              }}
              disabled={loading || refreshing}
              className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50 disabled:opacity-50"
            >
              {refreshing ? "Refreshing..." : "↻ Refresh"}
            </button>
          </div>
        </div>

        {loading ? (
          <div className="p-12 text-center">
            <p className="font-semibold text-[#10294b]">
              Loading journal entries...
            </p>
            <p className="mt-2 text-sm text-slate-400">
              Connecting to the accounting database
            </p>
          </div>
        ) : error ? (
          <div className="p-8 text-center">
            <p className="font-semibold text-red-700">
              Unable to load journal entries
            </p>
            <p className="mt-2 text-sm text-slate-500">{error}</p>
            <button
              onClick={() => {
                setLoading(true);
                loadEntries();
              }}
              className="mt-4 rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white"
            >
              Try Again
            </button>
          </div>
        ) : entries.length === 0 ? (
          <div className="p-12 text-center">
            <div className="mb-4 text-5xl text-slate-300">≡</div>
            <h4 className="font-bold text-[#10294b]">
              No Journal Entries Yet
            </h4>
            <p className="mx-auto mt-2 max-w-md text-sm text-slate-500">
              Your accounting database is connected. Journal entries will
              appear here once they are created.
            </p>
            <p className="mt-4 text-xs text-slate-400">
              No financial transactions have been recorded in this register.
            </p>
          </div>
        ) : (
          <div className="divide-y divide-slate-100">
            {entries.map((entry) => {
              const debit = formatMonetaryTotal(
                entry.journal_entry_lines.map((line) => line.debit)
              );

              const credit = formatMonetaryTotal(
                entry.journal_entry_lines.map((line) => line.credit)
              );

              return (
                <details key={entry.id} className="group">
                  <summary className="cursor-pointer list-none p-5 hover:bg-slate-50">
                    <div className="grid gap-3 md:grid-cols-5 md:items-center">
                      <div>
                        <p className="text-xs text-slate-400">
                          Entry Number
                        </p>
                        <p className="mt-1 font-bold text-[#10294b]">
                          {entry.entry_number}
                        </p>
                      </div>

                      <div>
                        <p className="text-xs text-slate-400">Date</p>
                        <p className="mt-1 text-sm font-medium">
                          {formatDate(entry.entry_date)}
                        </p>
                      </div>

                      <div className="md:col-span-1">
                        <p className="text-xs text-slate-400">Description</p>
                        <p className="mt-1 text-sm font-medium">
                          {entry.description || "—"}
                        </p>
                      </div>

                      <div>
                        <p className="text-xs text-slate-400">Status</p>
                        <span
                          className={`mt-1 inline-block rounded-full px-3 py-1 text-xs font-semibold ${statusStyle(entry.status)}`}
                        >
                          {entry.status.toUpperCase()}
                        </span>
                      </div>

                      <div className="flex items-center justify-between md:block">
                        <div>
                          <p className="text-xs text-slate-400">
                            Debit / Credit
                          </p>
                          <p className="mt-1 text-sm font-semibold text-[#10294b]">
                            {debit ?? "Unable to calculate"} / {credit ?? "Unable to calculate"}
                          </p>
                        </div>
                        <span className="text-xs text-slate-400 group-open:rotate-180">
                          ▼
                        </span>
                      </div>
                    </div>
                  </summary>

                  <div className="border-t border-slate-100 bg-slate-50 p-5">
                    <div className="mb-4 grid gap-3 text-sm sm:grid-cols-2">
                      <p>
                        <span className="text-slate-500">Reference: </span>
                        <span className="font-medium">
                          {entry.reference_number || "—"}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">
                          Journal lines:{" "}
                        </span>
                        <span className="font-medium">
                          {entry.journal_entry_lines.length}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">
                          Accounting period ID:{" "}
                        </span>
                        <span className="break-all font-medium">
                          {entry.accounting_period_id || "Not assigned"}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">Posted at: </span>
                        <span className="font-medium">
                          {entry.posted_at
                            ? new Date(entry.posted_at).toLocaleString()
                            : "Not posted"}
                        </span>
                      </p>
                    </div>

                    <h4 className="mb-3 font-bold text-[#10294b]">
                      Entry Details
                    </h4>

                    <div className="overflow-x-auto rounded-lg border border-slate-200 bg-white">
                      <table className="w-full min-w-[650px] text-left text-sm">
                        <thead className="bg-slate-100 text-xs text-slate-500">
                          <tr>
                            <th className="p-3">Line</th>
                            <th className="p-3">Account Code</th>
                            <th className="p-3">Account Name</th>
                            <th className="p-3">Description</th>
                            <th className="p-3 text-right">Debit</th>
                            <th className="p-3 text-right">Credit</th>
                          </tr>
                        </thead>

                        <tbody className="divide-y divide-slate-100">
                          {entry.journal_entry_lines
                            .slice()
                            .sort((a, b) => a.line_number - b.line_number)
                            .map((line) => (
                              <tr key={line.id}>
                                <td className="p-3">{line.line_number}</td>
                                <td className="p-3 font-medium">
                                  {line.chart_of_accounts?.account_code || "—"}
                                </td>
                                <td className="p-3">
                                  {line.chart_of_accounts?.account_name || "—"}
                                </td>
                                <td className="p-3">
                                  {line.description || "—"}
                                </td>
                                <td className="p-3 text-right tabular-nums">
                                  {formatMonetaryAmount(line.debit) ?? "Unable to display"}
                                </td>
                                <td className="p-3 text-right tabular-nums">
                                  {formatMonetaryAmount(line.credit) ?? "Unable to display"}
                                </td>
                              </tr>
                            ))}
                        </tbody>

                        <tfoot className="border-t-2 border-slate-200 bg-slate-50 font-bold">
                          <tr>
                            <td colSpan={4} className="p-3 text-right">
                              Entry Total
                            </td>
                            <td className="p-3 text-right">
                              {debit ?? "Unable to calculate"}
                            </td>
                            <td className="p-3 text-right">
                              {credit ?? "Unable to calculate"}
                            </td>
                          </tr>
                        </tfoot>
                      </table>
                    </div>

                    <div className="mt-4 flex justify-end">
                      <Link
                        href={`/journal-entries/${entry.id}`}
                        className="rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50"
                      >
                        View full details
                      </Link>
                    </div>
                  </div>
                </details>
              );
            })}
          </div>
        )}
      </div>

      <p className="text-xs text-slate-400">
        Read-only register. Creating, submitting, approving, and posting
        journal entries will be implemented through separate protected
        workflows.
      </p>
    </div>
  );
}

function GeneralLedgerPanel() {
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
  const [error, setError] = useState("");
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
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load account activity.");
      if (requestId === latestLedgerRequestId.current) {
        setActivity(data.activity);
        setSelectedAccountId(accountId);
        selectedAccountIdRef.current = accountId;
        setError("");
      }
    } catch (cause) {
      if (requestId === latestLedgerRequestId.current) {
        console.error("General Ledger activity loading failed:");
        setError(cause instanceof Error ? cause.message : "Unable to load account activity.");
      }
    } finally {
      if (requestId === latestLedgerRequestId.current) setActivityLoading(false);
    }
  }, []);

  const loadLedger = useCallback(async (range: LedgerDateRange) => {
    const requestId = ++latestLedgerRequestId.current;
    setError("");
    setLoading(true);
    setRefreshing(true);
    appliedRangeRef.current = range;
    try {
      const params = new URLSearchParams();
      if (range.startDate) params.set("start_date", range.startDate);
      if (range.endDate) params.set("end_date", range.endDate);
      const query = params.toString();
      const response = await fetch(query ? `/api/accounting/general-ledger?${query}` : "/api/accounting/general-ledger", { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load the General Ledger.");
      const summary = data.ledger as GeneralLedgerResponse;
      const accountId = summary.accounts.some((account) => account.id === selectedAccountIdRef.current)
        ? selectedAccountIdRef.current
        : summary.accounts[0]?.id ?? "";
      let nextActivity: LedgerActivityPage | null = null;
      if (accountId) {
        const activityParams = new URLSearchParams({ account_id: accountId, page: "1", page_size: "50" });
        if (range.startDate) activityParams.set("start_date", range.startDate);
        if (range.endDate) activityParams.set("end_date", range.endDate);
        const activityResponse = await fetch(`/api/accounting/general-ledger?${activityParams}`, { cache: "no-store" });
        const activityData = await activityResponse.json();
        if (!activityResponse.ok) throw new Error(activityData.error || "Unable to load account activity.");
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
        setError(cause instanceof Error ? cause.message : "Unable to load the General Ledger.");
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
  const appliedRangeLabel =
    appliedRange.startDate && appliedRange.endDate
      ? `Showing posted activity from ${appliedRange.startDate} through ${appliedRange.endDate}`
      : appliedRange.startDate
        ? `Showing posted activity from ${appliedRange.startDate} onward`
        : appliedRange.endDate
          ? `Showing posted activity through ${appliedRange.endDate}`
          : "Showing posted activity for all dates";

  return (
    <div className="space-y-6">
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
            Start date
            <input
              type="date"
              value={startDate}
              onChange={(event) => setStartDate(event.target.value)}
              className="mt-1 block w-full rounded-lg border border-slate-300 px-3 py-2 text-[#10294b]"
            />
          </label>
          <label className="block text-sm font-medium text-slate-600">
            End date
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
            Apply dates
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
            Clear dates
          </button>
        </div>
        <p className="mt-3 text-xs text-slate-500">{appliedRangeLabel}</p>
      </form>

      {loading ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center shadow-sm">
          <p className="font-semibold text-[#10294b]">
            Loading posted ledger activity...
          </p>
        </div>
      ) : error ? (
        <div className="rounded-xl border border-slate-200 bg-white p-8 text-center shadow-sm">
          <p className="font-semibold text-red-700">
            Unable to load the General Ledger
          </p>
          <p className="mt-2 text-sm text-slate-500">{error}</p>
          <button
            onClick={() => {
              setLoading(true);
              void loadLedger(appliedRange);
            }}
            className="mt-4 rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white"
          >
            Try Again
          </button>
        </div>
      ) : ledger && ledger.accounts.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center shadow-sm">
          <h3 className="font-bold text-[#10294b]">
            {hasAppliedRange
              ? "No Posted Activity in Selected Date Range"
              : "No Posted Ledger Activity"}
          </h3>
          <p className="mt-2 text-sm text-slate-500">
            {hasAppliedRange
              ? "No posted journal lines match the selected date range. Draft, submitted, and reversed journals remain excluded."
              : "No posted journal lines are available. Draft, submitted, and reversed journals are excluded."}
          </p>
          <p className="mt-2 text-sm text-slate-500">
            {hasAppliedRange
              ? "No opening balance is inferred for the selected date range."
              : "Opening balances are unavailable; no historical balance is inferred."}
          </p>
          <p className="mt-4 text-sm font-semibold text-[#10294b]">
            {hasAppliedRange
              ? "Selected-range posted debit / credit totals:"
              : "Posted debit / credit totals:"}{" "}
            {ledger.debit_total} / {ledger.credit_total}
          </p>
        </div>
      ) : ledger && selectedAccount ? (
        <>
          <LedgerTotalsSummary
            debitTotal={ledger.debit_total}
            creditTotal={ledger.credit_total}
            dateFiltered={hasAppliedRange}
          />
          <LedgerAccountActivity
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
            openingBalanceNote={ledger.opening_balance_note}
          />
        </>
      ) : null}
    </div>
  );
}

function LedgerTotalsSummary({
  debitTotal,
  creditTotal,
  dateFiltered,
}: {
  debitTotal: string;
  creditTotal: string;
  dateFiltered: boolean;
}) {
  const tieOut = getLedgerTieOut(
    debitTotal,
    creditTotal,
    dateFiltered ? "Selected-range posted" : "Posted"
  );

  return (
    <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <h3 className="font-bold text-[#10294b]">
        {dateFiltered
          ? "Posted Totals for Selected Dates"
          : "Global Posted Totals"}
      </h3>
      <div className="mt-4 grid gap-4 sm:grid-cols-2">
        <div>
          <p className="text-sm text-slate-500">Posted debits</p>
          <p className="mt-1 text-xl font-bold tabular-nums text-[#10294b]">
            {debitTotal}
          </p>
        </div>
        <div>
          <p className="text-sm text-slate-500">Posted credits</p>
          <p className="mt-1 text-xl font-bold tabular-nums text-[#10294b]">
            {creditTotal}
          </p>
        </div>
      </div>
      <p
        role="status"
        aria-live="polite"
        className={`mt-4 rounded-lg px-3 py-2 text-sm font-semibold ${
          tieOut.balanced
            ? "bg-green-50 text-green-800"
            : "bg-red-50 text-red-800"
        }`}
      >
        {tieOut.message}
      </p>
    </div>
  );
}

function LedgerAccountActivity({
  account,
  accounts,
  openingBalanceNote,
  refreshing,
  onRefresh,
  onSelectAccount,
  activityLoading,
  activityPage,
  activityHasMore,
  onPreviousActivityPage,
  onNextActivityPage,
}: {
  account: GeneralLedgerAccount;
  accounts: GeneralLedgerAccount[];
  openingBalanceNote: string;
  refreshing: boolean;
  onRefresh: () => void;
  onSelectAccount: (id: string) => void;
  activityLoading: boolean;
  activityPage: number;
  activityHasMore: boolean;
  onPreviousActivityPage: () => void;
  onNextActivityPage: () => void;
}) {
  return (
    <>
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Account</p>
          <p className="mt-2 font-bold text-[#10294b]">
            {account.account_code} · {account.account_name}
          </p>
          <p className="mt-1 text-xs text-slate-500">
            {account.account_type} · normal {account.normal_balance}
          </p>
          <p className="mt-1 text-xs text-slate-500">
            {getLedgerParentContext(account)}
          </p>
        </div>
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Posted Debits</p>
          <p className="mt-2 text-2xl font-bold text-[#10294b]">
            {account.debit_total}
          </p>
        </div>
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">Posted Credits</p>
          <p className="mt-2 text-2xl font-bold text-[#10294b]">
            {account.credit_total}
          </p>
        </div>
      </div>

      <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-end justify-between gap-3 border-b border-slate-200 p-5">
          <div>
            <label
              htmlFor="ledger-account"
              className="mb-2 block text-sm font-semibold text-[#10294b]"
            >
              Account activity
            </label>
            <select
              id="ledger-account"
              value={account.id}
              onChange={(event) => onSelectAccount(event.target.value)}
              className="min-w-64 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
            >
              {accounts.map((item) => (
                <option key={item.id} value={item.id}>
                  {`${item.account_code} · ${item.account_name} (${getLedgerParentContext(item)})`}
                </option>
              ))}
            </select>
            <p className="mt-2 text-xs text-slate-500">
              Opening balance unavailable: {openingBalanceNote}
            </p>
          </div>
          <button
            onClick={onRefresh}
            disabled={refreshing}
            className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50 disabled:opacity-50"
          >
            {refreshing ? "Refreshing..." : "↻ Refresh"}
          </button>
        </div>

        {activityLoading ? (
          <p className="p-8 text-center text-sm text-slate-500">Loading account activity…</p>
        ) : account.transactions.length === 0 ? (
          <p className="p-8 text-center text-sm text-slate-500">
            No posted activity for this account.
          </p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[850px] text-left text-sm">
              <thead className="bg-slate-100 text-xs text-slate-500">
                <tr>
                  <th className="p-3">Date</th>
                  <th className="p-3">Journal</th>
                  <th className="p-3">Journal description / reference</th>
                  <th className="p-3">Line description</th>
                  <th className="p-3 text-right">Debit</th>
                  <th className="p-3 text-right">Credit</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {account.transactions.map((transaction) => (
                  <tr key={transaction.line_id}>
                    <td className="p-3 whitespace-nowrap">
                      {formatDate(transaction.date)}
                    </td>
                    <td className="p-3">
                      <Link
                        href={`/journal-entries/${transaction.journal_entry_id}`}
                        className="font-semibold text-[#10294b] underline"
                      >
                        {transaction.journal_number}
                      </Link>
                    </td>
                    <td className="p-3">
                      {transaction.journal_description}
                      {transaction.reference_number
                        ? ` · ${transaction.reference_number}`
                        : ""}
                    </td>
                    <td className="p-3">
                      {transaction.line_description || "—"}
                    </td>
                    <td className="p-3 text-right tabular-nums">
                      {formatMonetaryAmount(transaction.debit) ?? "—"}
                    </td>
                    <td className="p-3 text-right tabular-nums">
                      {formatMonetaryAmount(transaction.credit) ?? "—"}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        <div className="flex items-center justify-between gap-3 border-t border-slate-200 p-4">
          <p className="text-xs text-slate-500">Activity page {activityPage}; each page is limited to 50 posted lines.</p>
          <div className="flex gap-2">
            <button type="button" onClick={onPreviousActivityPage} disabled={activityLoading || activityPage <= 1} className="rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50">Previous</button>
            <button type="button" onClick={onNextActivityPage} disabled={activityLoading || !activityHasMore} className="rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50">Next</button>
          </div>
        </div>
      </div>
    </>
  );
}

export default function Home() {
  const [active, setActive] = useState("Executive Dashboard");
  const [language, setLanguage] = useState("EN");
  const [menuOpen, setMenuOpen] = useState(false);
  const [permissions, setPermissions] = useState<string[] | null>(null);

  useEffect(() => {
    async function loadPermissions() {
      try {
        const response = await fetch("/api/me", {
          cache: "no-store",
        });

        if (!response.ok) {
          throw new Error("Unable to load permissions");
        }

        const data = await response.json();
        setPermissions(data.permissions ?? []);
      } catch {
        console.error("Permission loading failed:");
        setPermissions([]);
      }
    }

    loadPermissions();
  }, []);

  const current = translations[language];
  const moduleName = (name: string) => name === "Payroll" ? payrollCopy(payrollLanguage(language), "payroll") : name;

  const visibleModules =
    permissions === null
      ? []
      : modules.filter((item) =>
          canAccessModule(item.name, permissions)
        );

  const activeModuleIsVisible = visibleModules.some(
    (item) => item.name === active
  );

  const displayedActive = activeModuleIsVisible
    ? active
    : visibleModules[0]?.name ?? "Executive Dashboard";

  return (
    <>
      <BrandWelcome />
      <main className="min-h-screen bg-[#f4f6fa] text-slate-800">
      <div className="flex min-h-screen">
        {menuOpen && (
          <button
            aria-label="Close navigation"
            onClick={() => setMenuOpen(false)}
            className="fixed inset-0 z-20 bg-black/40 lg:hidden"
          />
        )}

        <aside
          className={`fixed inset-y-0 left-0 z-30 flex w-72 flex-col bg-[#10294b] text-white transition-transform lg:static lg:translate-x-0 ${
            menuOpen ? "translate-x-0" : "-translate-x-full"
          }`}
        >
          <div className="border-b border-white/10 px-6 py-6">
            <div className="flex items-center gap-3">
              <BrandMarks light compact/>
              <div>
                <h1 className="text-lg font-bold">SORAN UNIVERSITY</h1>
                <p className="text-xs tracking-widest text-blue-200">
                  FINANCIAL MANAGEMENT
                </p>
              </div>
            </div>
            <p className="mt-5 text-xs italic text-[#e4c66e]">
              From Human Building towards Nation Building
            </p>
          </div>

          <nav className="flex-1 space-y-5 overflow-y-auto px-4 py-6">
            {permissions === null ? (
              <p className="px-3 text-sm text-blue-200">
                Loading permissions...
              </p>
            ) : visibleModules.length === 0 ? (
              <p className="px-3 text-sm text-blue-200">
                No modules are assigned to this account.
              </p>
            ) : (
              Array.from(
                new Set(visibleModules.map((item) => item.group))
              ).map((group) => (
                <div key={group}>
                  <p className="mb-2 px-3 text-[10px] font-bold tracking-[0.2em] text-blue-300">
                    {group}
                  </p>

                  <div className="space-y-1">
                    {visibleModules
                      .filter((item) => item.group === group)
                      .map((item) => (
                        <button
                          key={item.name}
                          onClick={() => {
                            setActive(item.name);
                            setMenuOpen(false);
                          }}
                          className={`flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-left text-sm transition ${
                            displayedActive === item.name
                              ? "bg-[#d6b45a] font-semibold text-[#10294b]"
                              : "text-blue-100 hover:bg-white/10"
                          }`}
                        >
                          <span className="w-5 text-center text-lg">
                            {item.icon}
                          </span>
                          {moduleName(item.name)}
                        </button>
                      ))}
                  </div>
                </div>
              ))
            )}
          </nav>

          <div className="border-t border-white/10 p-5">
            <p className="text-xs text-blue-200">SU-IFMS</p>
            <p className="mt-1 text-[10px] text-blue-300">
              Development Preview · Not for live transactions
            </p>
          </div>
        </aside>

        <section className="min-w-0 flex-1">
          <header className="flex flex-wrap items-center justify-between gap-4 border-b border-slate-200 bg-white px-5 py-4 md:px-8">
            <div className="flex items-center gap-3">
              <button
                onClick={() => setMenuOpen(true)}
                className="rounded-lg border px-3 py-2 text-xl lg:hidden"
                aria-label="Open navigation"
              >
                ☰
              </button>

              <div>
                <div className="mb-1 flex items-center gap-2"><BrandMarks compact/><p className="text-xs font-semibold tracking-wide text-slate-500">SORAN UNIVERSITY / SU-IFMS</p></div>
                <p className="text-sm font-semibold text-[#10294b]">
                  Financial Management Portal
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              {["EN", "KU", "AR"].map((lang) => (
                <button
                  key={lang}
                  onClick={() => setLanguage(lang)}
                  className={`rounded-md px-3 py-2 text-xs font-bold ${
                    language === lang
                      ? "bg-[#10294b] text-white"
                      : "bg-slate-100 text-slate-600"
                  }`}
                >
                  {lang}
                </button>
              ))}

              <div className="ml-2 flex items-center gap-3">
                <UserProfile />

                <div className="hidden h-9 w-9 items-center justify-center rounded-full bg-[#10294b] text-sm font-bold text-white sm:flex">
                  SU
                </div>

                <LogoutButton />
              </div>
            </div>
          </header>

          <div className="p-5 md:p-8">
            <div className="mb-7 flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="mb-2 text-xs font-semibold uppercase tracking-widest text-[#a17d27]">
                  UNIVERSITY FINANCE
                </p>

                <h2 className="text-2xl font-bold text-[#10294b] md:text-3xl">
                  {displayedActive === "Executive Dashboard"
                    ? current.title
                    : moduleName(displayedActive)}
                </h2>

                <p className="mt-2 text-sm text-slate-500">
                  {current.subtitle}
                </p>
              </div>

              <span className="rounded-full border border-amber-300 bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-800">
                DEVELOPMENT PREVIEW
              </span>
            </div>

            {(permissions?.includes("exchange_rates.view") ||
              permissions?.includes("exchange_rates.manage")) && (
              <details className="mb-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                <summary className="cursor-pointer font-semibold text-[#10294b]">
                  Exchange-rate administration
                </summary>
                <ExchangeRatesPanel
                  canManage={permissions?.includes("exchange_rates.manage") ?? false}
                />
              </details>
            )}

            {permissions !== null && visibleModules.length === 0 &&
            !permissions.includes("exchange_rates.view") &&
            !permissions.includes("exchange_rates.manage") ? (
              <div className="rounded-xl border border-slate-200 bg-white p-8 text-center shadow-sm">
                <h3 className="font-bold text-[#10294b]">
                  No module access
                </h3>
                <p className="mt-2 text-sm text-slate-500">
                  Your account has no module permissions. Contact your system
                  administrator.
                </p>
              </div>
            ) : displayedActive === "General Ledger" ? (
              <div className="space-y-6">
                <GeneralLedgerPanel />
                <SourceJournalsPanel language={language} permissions={permissions ?? []} />
              </div>
            ) : displayedActive === "Journal Entries" ? (
              <JournalEntriesPanel
                canCreate={permissions?.includes("accounting.create") ?? false}
              />
            ) : displayedActive === "Accounting Periods" ? (
              <AccountingPeriodsPanel
                canCreate={permissions?.includes("accounting.create") ?? false}
                canClose={permissions?.includes("accounting.close_period") ?? false}
                canReopen={permissions?.includes("accounting.reopen_period") ?? false}
                canViewAuditHistory={
                  permissions?.includes("audit.view") ?? false
                }
              />
            ) : displayedActive === "Student Finance" ? (
              <StudentFinancePanel
                language={language}
                canView={permissions?.includes("student_finance.view") ?? false}
                canCreate={permissions?.includes("student_finance.create") ?? false}
                canEdit={permissions?.includes("student_finance.edit") ?? false}
                canArchive={permissions?.includes("student_finance.archive") ?? false}
                canManageEnrollments={permissions?.includes("student_finance.manage_enrollments") ?? false}
                canViewAudit={(permissions?.includes("student_finance.view_audit") ?? false) && (permissions?.includes("audit.view") ?? false)}
              />
            ) : displayedActive === "Tuition & Installments" ? (
              <TuitionInstallmentsPanel language={language} canView={(permissions?.includes("tuition.view") ?? false) && (permissions?.includes("student_finance.view") ?? false)} canManageSchedules={permissions?.includes("tuition.manage_schedules") ?? false} canApproveSchedules={permissions?.includes("tuition.approve_schedules") ?? false} canApprovePlans={permissions?.includes("tuition.approve_plans") ?? false} canApproveAdjustments={permissions?.includes("tuition.approve_adjustments") ?? false} canAssess={permissions?.includes("tuition.create_accounts") ?? false} canAdjust={permissions?.includes("tuition.adjust") ?? false} canPay={permissions?.includes("tuition.record_payments") ?? false} canRequestPaymentCorrections={permissions?.includes("tuition.request_payment_corrections") ?? false} canApprovePaymentCorrections={permissions?.includes("tuition.approve_payment_corrections") ?? false} canExecutePaymentCorrections={permissions?.includes("tuition.record_payment_correction_execution") ?? false} canConfirmPaymentCorrectionSettlement={permissions?.includes("tuition.confirm_payment_correction_settlement") ?? false} />
            ) : displayedActive === "Student Grants & Financial Assistance" ? (
              <StudentGrantsPanel
                language={language}
                canView={(permissions?.includes("student_grants.view") ?? false) && (permissions?.includes("student_finance.view") ?? false)}
                canManagePrograms={permissions?.includes("student_grants.manage_programs") ?? false}
                canAward={permissions?.includes("student_grants.award") ?? false}
                canRecordDisbursements={permissions?.includes("student_grants.record_disbursements") ?? false}
              />
            ) : displayedActive === "Financial Reports" ? (
              <TuitionReportsPanel language={language} canView={(permissions?.includes("reports.view") ?? false) && (permissions?.includes("reports.view_student_finance") ?? false) && (permissions?.includes("student_finance.view") ?? false) && (permissions?.includes("tuition.view") ?? false)} />
            ) : displayedActive === "Procurement" ? (
              <div className="space-y-6">
                {permissions?.includes("procurement.view") && <ProcurementPanel
                  language={language}
                  permissions={permissions}
                  canCreate={permissions.includes("procurement.create")}
                />}
                {permissions?.some(permission=>permission==="purchase_requisitions.view_own"||permission==="purchase_requisitions.review") &&
                  <PurchaseRequisitionsPanel language={language} permissions={permissions}/>}
              </div>
            ) : displayedActive === "Expenses & Suppliers" ? (
              <ExpensesPanel
                language={language}
                canCreate={permissions?.includes("expenses.create") ?? false}
                canSubmit={permissions?.includes("expenses.submit") ?? false}
                canApprove={permissions?.includes("expenses.approve") ?? false}
                canReject={permissions?.includes("expenses.reject") ?? false}
                canCancel={permissions?.includes("expenses.cancel") ?? false}
                canPay={permissions?.includes("expenses.pay") ?? false}
                canViewSuppliers={permissions?.includes("procurement.view") ?? false}
                canViewAudit={(permissions?.includes("expenses.view_audit") ?? false) && (permissions?.includes("audit.view") ?? false)}
              />
            ) : displayedActive === "Budgets & Assets" ? (
              <div className="space-y-8">
                <BudgetWorkflowPanel language={language} permissions={permissions ?? []} />
                <BudgetManagementPanel
                  canView={permissions?.includes("budget.view") ?? false}
                  canEdit={permissions?.includes("budget.edit") ?? false}
                />
                <FixedAssetsPanel
                  language={language}
                  canView={permissions?.includes("assets.view") ?? false}
                  canCreate={permissions?.includes("assets.create") ?? false}
                  canEdit={permissions?.includes("assets.edit") ?? false}
                  canDispose={permissions?.includes("assets.dispose") ?? false}
                  canRequestLifecycle={permissions?.includes("assets.manage_lifecycle") ?? false}
                  canApproveLifecycle={permissions?.includes("assets.approve_lifecycle") ?? false}
                  canViewAudit={(permissions?.includes("assets.view_audit") ?? false) && (permissions?.includes("audit.view") ?? false)}
                />
              </div>
             ) : displayedActive === "Human Resources" ? (
              <HumanResourcesPanel permissions={permissions ?? []} language={language as "EN" | "KU" | "AR"} />
            ) : displayedActive === "Attendance & Scheduling" ? (
              <AttendanceSchedulingPanel permissions={permissions ?? []} language={language as "EN" | "KU" | "AR"} />
            ) : displayedActive === "Payroll" ? (
              <PayrollPanel language={language} permissions={permissions ?? []} />
            ) : displayedActive === "Audit & Compliance" ? (
              <AuditCompliancePanel language={language} />
            ) : displayedActive === "Settings & Users" ? (
              <SettingsUsersPanel permissions={permissions ?? []} language={language} />
            ) : (
              <>
                <div className="mb-7 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
                  {[
                    ["Total University Revenue", "—", "Awaiting financial data"],
                    ["Total University Expenses", "—", "Awaiting financial data"],
                    ["Planned Budget", "Open register", "Stored planned amounts only"],
                    ["Pending Approvals", "—", "Awaiting workflow setup"],
                  ].map(([label, value, note]) => (
                    <div
                      key={label}
                      className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"
                    >
                      <p className="text-sm text-slate-500">{label}</p>
                      <p className="my-3 text-3xl font-bold text-[#10294b]">
                        {value}
                      </p>
                      <p className="text-xs text-slate-400">{note}</p>
                    </div>
                  ))}
                </div>

                <div className="grid gap-5 xl:grid-cols-3">
                  <div className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm xl:col-span-2">
                    <div className="mb-5 flex items-center justify-between">
                      <h3 className="font-bold text-[#10294b]">
                        Financial Overview
                      </h3>
                      <span className="text-xs text-slate-400">
                        No data connected
                      </span>
                    </div>

                    <div className="flex min-h-64 flex-col items-center justify-center rounded-lg border border-dashed border-slate-300 bg-slate-50 p-6 text-center">
                      <span className="mb-3 text-4xl text-slate-300">
                        ▥
                      </span>
                      <p className="font-semibold text-slate-600">
                        Financial reports will appear here
                      </p>
                      <p className="mt-2 max-w-sm text-sm text-slate-400">
                        Connect the accounting database and record verified
                        transactions to display financial information.
                      </p>
                    </div>
                  </div>

                  <div className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
                    <h3 className="mb-5 font-bold text-[#10294b]">
                      System Information
                    </h3>

                    <div className="space-y-4 text-sm">
                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">System</span>
                        <span className="font-semibold">SU-IFMS</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Institution</span>
                        <span className="font-semibold">Soran University</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Languages</span>
                        <span className="font-semibold">EN / KU / AR</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Database</span>
                        <span className="text-amber-700">Connected</span>
                      </div>

                      <div className="flex justify-between gap-2">
                        <span className="text-slate-500">Environment</span>
                        <span className="font-semibold">Development</span>
                      </div>
                    </div>
                  </div>
                </div>
              </>
            )}

            <footer className="mt-8 border-t border-slate-200 pt-5 text-center text-xs text-slate-400">
              Soran University · SU-IFMS · Development Preview
              <br />
              From Human Building towards Nation Building
              <br />
              <Link href="/about" className="font-semibold text-[#8a6b24] hover:text-[#10294b]">About SU-IFMS</Link> · Created by Sasan Ismat Barzani
            </footer>
          </div>
        </section>
      </div>
    </main>
    </>
  );
}
