
"use client";

import { accountingAccountName, accountingStatus, useAccountingUi } from "@/components/accounting-ui-language";
import PurchaseRequisitionsPanel from "@/components/purchase-requisitions-panel";
import BudgetWorkflowPanel from "@/components/budget-workflow-panel";
import PayrollPanel from "@/components/payroll-panel";

import SourceJournalsPanel from "@/components/source-journals-panel";
import { useEffect, useState } from "react";
import Link from "next/link";
import LogoutButton from "@/components/logout-button";
import { BrandMarks, BrandWelcome, BrandLanguagePicker, useBrandLanguage } from "@/components/brand-experience";
import { brandCopy } from "@/src/lib/brand";
import UserProfile from "@/components/user-profile";
import AccountingPeriodsPanel from "@/components/accounting-periods-panel";
import ProcurementPanel from "@/components/procurement-panel";
import ExpensesPanel from "@/components/expenses-panel";
import WorkspaceModuleBoundary from "@/components/workspace-module-recovery";
import ExchangeRatesPanel from "@/components/exchange-rates-panel";
import BudgetManagementPanel from "@/components/budget-management-panel";
import FixedAssetsPanel from "@/components/fixed-assets-panel";
import StudentFinancePanel from "@/components/student-finance-panel";
import TuitionInstallmentsPanel from "@/components/tuition-installments-panel";
import TuitionReportsPanel from "@/components/tuition-reports-panel";
import FinancialRegisterPanel from "@/components/financial-register-panel";
import ExecutiveDashboardPanel from "@/components/executive-dashboard-panel";
import { groupLabel, moduleLabel, shellLabels, workspaceLanguage } from "@/src/lib/workspace-navigation";
import { tReport } from "@/src/lib/reporting-workspace";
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
import GeneralLedgerPanel from "@/components/general-ledger-panel";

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

function formatDate(value: string, lang: string) {
  if (!value) return "—";

  return new Date(`${value.slice(0, 10)}T00:00:00`).toLocaleDateString(
    lang === "en" ? "en-GB" : lang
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
  const { t, lang, language } = useAccountingUi();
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
          <p className="text-sm text-slate-500">{t("Total Journal Entries")}</p>
          <p className="mt-3 text-3xl font-bold text-[#10294b]">
            {loading ? "—" : entries.length}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("Retrieved from the accounting database")}
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("Total Debits")}</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading ? "—" : totalDebit ?? t("Unable to calculate")}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("Across retrieved entries")}
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("Total Credits")}</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading ? "—" : totalCredit ?? t("Unable to calculate")}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("Across retrieved entries")}
          </p>
        </div>
      </div>

      <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 p-5">
          <div>
            <h3 className="font-bold text-[#10294b]">
              {t("Journal Entry Register")}
            </h3>
            <p className="mt-1 text-xs text-slate-500">
              {t("Latest 100 entries from the accounting database")}
            </p>
          </div>

          <div className="flex flex-wrap gap-2">
            {canCreate && (
              <Link
                href="/journal-entries/new"
                className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66]"
              >
                {t("+ Create Journal Entry")}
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
              {t("Loading journal entries...")}
            </p>
            <p className="mt-2 text-sm text-slate-400">
              {t("Connecting to the accounting database")}
            </p>
          </div>
        ) : error ? (
          <div className="p-8 text-center">
            <p className="font-semibold text-red-700">
              {t("Unable to load journal entries")}
            </p>
            <p className="mt-2 text-sm text-slate-500">{t(error)}</p>
            <button
              onClick={() => {
                setLoading(true);
                loadEntries();
              }}
              className="mt-4 rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white"
            >
              {t("Try Again")}
            </button>
          </div>
        ) : entries.length === 0 ? (
          <div className="p-12 text-center">
            <div className="mb-4 text-5xl text-slate-300">≡</div>
            <h4 className="font-bold text-[#10294b]">
              {t("No Journal Entries Yet")}
            </h4>
            <p className="mx-auto mt-2 max-w-md text-sm text-slate-500">
              {t("Your accounting database is connected. Journal entries will appear here once they are created.")}
            </p>
            <p className="mt-4 text-xs text-slate-400">
              {t("No financial transactions have been recorded in this register.")}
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
                          {t("Entry Number")}
                        </p>
                        <p className="mt-1 font-bold text-[#10294b]">
                          {entry.entry_number}
                        </p>
                      </div>

                      <div>
                        <p className="text-xs text-slate-400">{t("Date")}</p>
                        <p className="mt-1 text-sm font-medium">
                          {formatDate(entry.entry_date, lang)}
                        </p>
                      </div>

                      <div className="md:col-span-1">
                        <p className="text-xs text-slate-400">{t("Description")}</p>
                        <p className="mt-1 text-sm font-medium">
                          {entry.description || "—"}
                        </p>
                      </div>

                      <div>
                        <p className="text-xs text-slate-400">{t("Status")}</p>
                        <span
                          className={`mt-1 inline-block rounded-full px-3 py-1 text-xs font-semibold ${statusStyle(entry.status)}`}
                        >
                          {t(accountingStatus(entry.status))}
                        </span>
                      </div>

                      <div className="flex items-center justify-between md:block">
                        <div>
                          <p className="text-xs text-slate-400">
                            {t("Debit / Credit")}
                          </p>
                          <p className="mt-1 text-sm font-semibold text-[#10294b]">
                            {debit ?? t("Unable to calculate")} / {credit ?? t("Unable to calculate")}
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
                        <span className="text-slate-500">{t("Reference:")} </span>
                        <span className="font-medium">
                          {entry.reference_number || "—"}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">
                          {t("Journal lines:")}{" "}
                        </span>
                        <span className="font-medium">
                          {entry.journal_entry_lines.length}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">
                          {t("Accounting period ID:")}{" "}
                        </span>
                        <span className="break-all font-medium">
                          {entry.accounting_period_id || t("Not assigned")}
                        </span>
                      </p>

                      <p>
                        <span className="text-slate-500">{t("Posted at:")} </span>
                        <span className="font-medium">
                          {entry.posted_at
                            ? new Date(entry.posted_at).toLocaleString(lang)
                            : t("Not posted")}
                        </span>
                      </p>
                    </div>

                    <h4 className="mb-3 font-bold text-[#10294b]">
                      {t("Entry Details")}
                    </h4>

                    <div className="overflow-x-auto rounded-lg border border-slate-200 bg-white">
                      <table className="w-full min-w-[650px] text-start text-sm">
                        <thead className="bg-slate-100 text-xs text-slate-500">
                          <tr>
                            <th className="p-3">{t("Line")}</th>
                            <th className="p-3">{t("Account Code")}</th>
                            <th className="p-3">{t("Account Name")}</th>
                            <th className="p-3">{t("Description")}</th>
                            <th className="p-3 text-end">{t("Debit")}</th>
                            <th className="p-3 text-end">{t("Credit")}</th>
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
                                  {line.chart_of_accounts ? accountingAccountName(line.chart_of_accounts, language) : "—"}
                                </td>
                                <td className="p-3">
                                  {line.description || "—"}
                                </td>
                                <td className="p-3 text-end tabular-nums">
                                  {formatMonetaryAmount(line.debit) ?? t("Unable to display")}
                                </td>
                                <td className="p-3 text-end tabular-nums">
                                  {formatMonetaryAmount(line.credit) ?? t("Unable to display")}
                                </td>
                              </tr>
                            ))}
                        </tbody>

                        <tfoot className="border-t-2 border-slate-200 bg-slate-50 font-bold">
                          <tr>
                            <td colSpan={4} className="p-3 text-end">
                              {t("Entry Total")}
                            </td>
                            <td className="p-3 text-end">
                              {debit ?? t("Unable to calculate")}
                            </td>
                            <td className="p-3 text-end">
                              {credit ?? t("Unable to calculate")}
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
                        {t("View full details")}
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
        {t("Read-only register. Creating, submitting, approving, and posting journal entries will be implemented through separate protected workflows.")}
      </p>
    </div>
  );
}

export default function Home() {
  const [active, setActive] = useState("Executive Dashboard");
  const language = useBrandLanguage();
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
  const moduleName = (name: string) => moduleLabel(name,language);
  const shell=(label:keyof typeof shellLabels)=>tReport(shellLabels[label],language);
  const locale=workspaceLanguage(language);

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
    <BrandWelcome>
      <main lang={locale.lang} dir={locale.dir} className="min-h-screen bg-[#f4f6fa] text-slate-800">
      <div className="flex min-h-screen">
        {menuOpen && (
          <button
            aria-label={shell("close")}
            onClick={() => setMenuOpen(false)}
            className="fixed inset-0 z-20 bg-black/40 lg:hidden"
          />
        )}

        <aside
          className={`fixed inset-y-0 start-0 z-30 flex w-72 flex-col bg-[#10294b] text-white transition-transform lg:static lg:translate-x-0 ${
            menuOpen ? "translate-x-0" : locale.dir==="rtl" ? "translate-x-full" : "-translate-x-full"
          }`}
        >
          <div className="border-b border-white/10 px-6 py-6">
            <div className="grid justify-items-start gap-3">
              <BrandMarks light compact language={language}/>
              <div>
                <h1 className="text-lg font-bold">{shell("university")}</h1>
                <p className="text-xs tracking-widest text-blue-200">
                  {shell("financialManagement")}
                </p>
              </div>
            </div>
            <p className="mt-5 text-xs italic text-[#e4c66e]">
              {brandCopy(language).motto}
            </p>
          </div>

          <nav className="flex-1 space-y-5 overflow-y-auto px-4 py-6">
            {permissions === null ? (
              <p className="px-3 text-sm text-blue-200">
                {shell("loading")}
              </p>
            ) : visibleModules.length === 0 ? (
              <p className="px-3 text-sm text-blue-200">
                {shell("noModules")}
              </p>
            ) : (
              Array.from(
                new Set(visibleModules.map((item) => item.group))
              ).map((group) => (
                <div key={group}>
                  <p className="mb-2 px-3 text-[10px] font-bold tracking-[0.2em] text-blue-300">
                    {groupLabel(group,language)}
                  </p>

                  <div className="space-y-1">
                    {visibleModules
                      .filter((item) => item.group === group)
                      .map((item) => item.name==="Chart of Accounts" ? (
                        <Link key={item.name} href="/chart-of-accounts" onClick={()=>setMenuOpen(false)}
                         className="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-start text-sm text-blue-100 hover:bg-white/10">
                          <span aria-hidden="true" className="w-5 text-center text-lg">{item.icon}</span>
                          {moduleName(item.name)}
                        </Link>
                      ) : (
                        <button
                          key={item.name}
                          aria-current={displayedActive===item.name?"page":undefined}
                          onClick={() => {
                            setActive(item.name);
                            setMenuOpen(false);
                          }}
                          className={`flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-start text-sm transition ${
                            displayedActive === item.name
                              ? "bg-[#d6b45a] font-semibold text-[#10294b]"
                              : "text-blue-100 hover:bg-white/10"
                          }`}
                        >
                          <span aria-hidden="true" className="w-5 text-center text-lg">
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
              {shell("notLive")}
            </p>
            <Link href="/about" className="mt-3 inline-block text-xs font-semibold text-blue-100 hover:underline">{brandCopy(language).about}</Link>
          </div>
        </aside>

        <section className="min-w-0 flex-1">
          <header className="flex flex-wrap items-center justify-between gap-4 border-b border-slate-200 bg-white px-5 py-4 md:px-8">
            <div className="flex items-center gap-3">
              <button
                onClick={() => setMenuOpen(true)}
                className="rounded-lg border px-3 py-2 text-xl lg:hidden"
                aria-label={shell("open")}
                aria-expanded={menuOpen}
              >
                ☰
              </button>

              <div>
                <div className="mb-1 flex items-center gap-2"><BrandMarks compact primaryOnly language={language}/><p className="text-xs font-semibold tracking-wide text-slate-500">{shell("university")} / SU-IFMS</p></div>
                <p className="text-sm font-semibold text-[#10294b]">
                  {shell("portal")}
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              <BrandLanguagePicker language={language} />

              <div className="ms-2 flex items-center gap-3">
                <UserProfile language={language} />

                <div className="hidden h-9 w-9 items-center justify-center rounded-full bg-[#10294b] text-sm font-bold text-white sm:flex">
                  SU
                </div>

                <LogoutButton language={language} />
              </div>
            </div>
          </header>

          <div className="p-5 md:p-8">
            <div className="mb-7 flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="mb-2 text-xs font-semibold uppercase tracking-widest text-[#a17d27]">
                  {shell("finance")}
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
                {shell("development")}
              </span>
            </div>

            {(permissions?.includes("exchange_rates.view") ||
              permissions?.includes("exchange_rates.manage")) && (
              <details className="mb-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                <summary className="cursor-pointer font-semibold text-[#10294b]">
                  {shell("exchange")}
                </summary>
                <ExchangeRatesPanel
                  canManage={permissions?.includes("exchange_rates.manage") ?? false}
                />
              </details>
            )}

            {permissions === null ? (
              <p role="status" className="text-sm text-slate-600">{shell("loading")}</p>
            ) : visibleModules.length === 0 &&
            !permissions.includes("exchange_rates.view") &&
            !permissions.includes("exchange_rates.manage") ? (
              <div className="rounded-xl border border-slate-200 bg-white p-8 text-center shadow-sm">
                <h3 className="font-bold text-[#10294b]">
                  {shell("noAccess")}
                </h3>
                <p className="mt-2 text-sm text-slate-500">
                  {shell("contact")}
                </p>
              </div>
            ) : displayedActive === "General Ledger" ? (
              <div className="space-y-6">
                <GeneralLedgerPanel language={language} />
                <SourceJournalsPanel language={language} permissions={permissions ?? []} />
              </div>
            ) : displayedActive === "Journal Entries" ? (
              <JournalEntriesPanel
                canCreate={permissions?.includes("accounting.create") ?? false}
              />
            ) : displayedActive === "Accounting Periods" ? (
              <AccountingPeriodsPanel
                language={language}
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
                canApproveAwards={permissions?.includes("student_grants.approve_awards") ?? false}
                canRecordDisbursements={permissions?.includes("student_grants.record_disbursements") ?? false}
                canRequestRecovery={permissions?.includes("student_grants.request_recovery") ?? false}
                canApproveRecovery={permissions?.includes("student_grants.approve_recovery") ?? false}
                canConfirmRecovery={permissions?.includes("student_grants.confirm_recovery") ?? false}
                canJournalRecovery={["accounting.view","accounting.create"].every(scope=>permissions.includes(scope))}
              />
            ) : displayedActive === "Financial Reports" ? (
              <>
                <FinancialRegisterPanel language={language} permissions={permissions} />
                {["reports.view","reports.view_student_finance","student_finance.view","tuition.view"].every(scope=>permissions.includes(scope)) &&
                  <div id="tuition-registers"><TuitionReportsPanel language={language} canView canExport={permissions.includes("reports.export_student_finance")} /></div>}
              </>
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
              <WorkspaceModuleBoundary language={language}>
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
              </WorkspaceModuleBoundary>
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
            ) : activeModuleIsVisible || visibleModules.length > 0 ? (
              <ExecutiveDashboardPanel language={language} permissions={permissions} onNavigate={(target) => { if (canAccessModule(target, permissions)) { setActive(target); setMenuOpen(false); window.scrollTo(0, 0); } }} />
            ) : null}

            <footer className="mt-8 border-t border-slate-200 pt-5 text-center text-xs text-slate-400">
              {shell("university")} · SU-IFMS · {shell("development")}
              <br />
              {shell("slogan")}
              <br />
              <Link href="/about" className="font-semibold text-[#8a6b24] hover:text-[#10294b]">{shell("about")}</Link> · {shell("createdBy")} Sasan Ismat Barzani
            </footer>
          </div>
        </section>
      </div>
    </main>
    </BrandWelcome>
  );
}
