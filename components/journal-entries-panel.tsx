"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { accountingAccountName, accountingStatus, useAccountingUi } from "@/components/accounting-ui-language";
import { formatMonetaryAmount, formatMonetaryTotal } from "@/src/lib/journal-entry-validation";
import { displayJournalRegisterTotal, journalRegisterPageSize, journalRegisterSearchLimit, journalRegisterStatuses,
  type JournalRegisterQuery, type JournalRegisterResponse } from "@/src/lib/journal-register";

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

export default function JournalEntriesPanel({ canCreate }: { canCreate: boolean }) {
  const { t, lang, language } = useAccountingUi();
  const [result, setResult] = useState<JournalRegisterResponse | null>(null);
  const [query, setQuery] = useState<JournalRegisterQuery>({
    page: 1, pageSize: journalRegisterPageSize, search: "", status: "",
  });
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState<JournalRegisterQuery["status"]>("");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    async function loadEntries() {
      try {
        const params = new URLSearchParams({
          page: String(query.page), page_size: String(query.pageSize),
          ...(query.search ? { q: query.search } : {}),
          ...(query.status ? { status: query.status } : {}),
        });
        const response = await fetch("/api/accounting/journal-entries?" + params, {
          cache: "no-store", signal: controller.signal,
        });
        const data = await response.json();
        if (!response.ok || !Array.isArray(data.entries) || !Number.isSafeInteger(data.total)) {
          throw new Error("Unable to load journal entries.");
        }
        if (controller.signal.aborted) return;
        const lastPage = Math.max(1, Math.ceil(data.total / query.pageSize));
        if (query.page > lastPage) {
          setQuery(previous => ({ ...previous, page: lastPage }));
          return;
        }
        setResult(data);
        setLoading(false);
      } catch {
        if (controller.signal.aborted) return;
        setResult(null);
        setError("Unable to load journal entries.");
        setLoading(false);
      }
    }
    void loadEntries();
    return () => controller.abort();
  }, [query, revision]);

  function changeQuery(next: JournalRegisterQuery) {
    setLoading(true);
    setError("");
    setQuery(next);
  }

  function refresh() {
    setLoading(true);
    setError("");
    setRevision(value => value + 1);
  }

  const entries = result?.entries ?? [];
  const total = result?.total ?? 0;
  const first = total === 0 ? 0 : (query.page - 1) * query.pageSize + 1;
  const last = Math.min(total, query.page * query.pageSize);
  const pages = Math.max(1, Math.ceil(total / query.pageSize));
  const totalDebit = result ? displayJournalRegisterTotal(result.debit_total) : null;
  const totalCredit = result ? displayJournalRegisterTotal(result.credit_total) : null;

  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("Matching Journal Entries")}</p>
          <p className="mt-3 text-3xl font-bold text-[#10294b]">
            {loading || !result ? "—" : total.toLocaleString(lang)}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("All matching records, not just this page")}
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("Total Debits")}</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading || !result ? "—" : totalDebit ?? t("Unable to calculate")}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("Across all matching journal entries")}
          </p>
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">{t("Total Credits")}</p>
          <p className="mt-3 text-2xl font-bold text-[#10294b]">
            {loading || !result ? "—" : totalCredit ?? t("Unable to calculate")}
          </p>
          <p className="mt-2 text-xs text-slate-400">
            {t("Across all matching journal entries")}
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
              {t("Search and filter the complete journal register.")}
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
              onClick={refresh}
              disabled={loading}
              className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50 disabled:opacity-50"
            >
              {t(loading ? "Refreshing..." : "Refresh")}
            </button>
          </div>
        </div>

        <form className="grid gap-3 border-b border-slate-100 p-5 sm:grid-cols-3" onSubmit={event => {
          event.preventDefault();
          changeQuery({ ...query, search: search.trim(), status, page: 1 });
        }}>
          <label className="text-xs font-semibold text-slate-600">{t("Search journal number, description or reference")}
            <input
              type="search"
              value={search}
              maxLength={journalRegisterSearchLimit}
              onChange={event => setSearch(event.target.value)}
              className="mt-1 w-full rounded-lg border border-slate-300 p-2 text-sm"
            />
          </label>
          <label className="text-xs font-semibold text-slate-600">{t("Status")}
            <select value={status} onChange={event => setStatus(event.target.value as JournalRegisterQuery["status"])}
              className="mt-1 w-full rounded-lg border border-slate-300 bg-white p-2 text-sm">
              <option value="">{t("All journal statuses")}</option>
              {journalRegisterStatuses.map(item => <option key={item} value={item}>{t(accountingStatus(item))}</option>)}
            </select>
          </label>
          <div className="flex items-end gap-2">
            <button type="submit" disabled={loading}
              className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">
              {t("Apply journal filters")}
            </button>
            <button type="button" disabled={loading} onClick={() => {
              setSearch(""); setStatus("");
              changeQuery({ ...query, search: "", status: "", page: 1 });
            }} className="rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50">
              {t("Clear journal filters")}
            </button>
          </div>
        </form>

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
              onClick={refresh}
              className="mt-4 rounded-lg bg-[#10294b] px-5 py-2 text-sm font-semibold text-white"
            >
              {t("Try Again")}
            </button>
          </div>
        ) : entries.length === 0 ? (
          <div className="p-12 text-center">
            <div className="mb-4 text-5xl text-slate-300">≡</div>
            <h4 className="font-bold text-[#10294b]">
              {t("No journal entries match these filters.")}
            </h4>
            <p className="mx-auto mt-2 max-w-md text-sm text-slate-500">
              {t("Change or clear the filters to search again.")}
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
        {!loading && result && !error && <nav aria-label={t("Journal register pages")} className="flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 p-4 text-sm">
          <div role="status">{t("Showing journal entries")}{" "}
            <bdi>{first.toLocaleString(lang)}–{last.toLocaleString(lang)}</bdi>{" "}
            {t("of")}{" "}<bdi>{total.toLocaleString(lang)}</bdi>
          </div>
          <div className="flex items-center gap-2">
            <button type="button" onClick={() => changeQuery({ ...query, page: query.page - 1 })} disabled={query.page <= 1}
              className="rounded-lg border px-3 py-2 disabled:opacity-50">{t("Previous")}</button>
            <span>{t("Page")} <bdi>{query.page.toLocaleString(lang)}/{pages.toLocaleString(lang)}</bdi></span>
            <button type="button" onClick={() => changeQuery({ ...query, page: query.page + 1 })} disabled={!result.has_more}
              className="rounded-lg border px-3 py-2 disabled:opacity-50">{t("Next")}</button>
          </div>
        </nav>}
      </div>

      <p className="text-xs text-slate-500">
        {t("Register totals include all selected statuses; they are not a posted ledger balance. Open a journal for authorized submission, independent approval, posting or correction.")}
      </p>
    </div>
  );
}

