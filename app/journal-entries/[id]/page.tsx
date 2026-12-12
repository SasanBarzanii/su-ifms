"use client";

import { Suspense, useEffect, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  formatMonetaryAmount,
  formatMonetaryTotal,
} from "@/src/lib/journal-entry-validation";
import { JournalEntryAuditHistory } from "@/components/journal-entry-audit-history";
import {
  handleJournalActionResponse,
  JournalEntryWorkflowActions,
  loadJournalActionPermissions,
} from "@/components/journal-entry-workflow-actions";

type JournalLine = {
  id: string;
  line_number: number;
  description: string | null;
  debit: string;
  credit: string;
  chart_of_accounts: {
    id: string;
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
  reversal_of_id: string | null;
  reversal_reason: string | null;
  journal_entry_lines: JournalLine[];
};

type AccountingPeriod = {
  id: string;
  period_name: string;
  financial_year: number;
  start_date: string;
  end_date: string;
  status: string;
};

type DetailsResponse = {
  success: boolean;
  entry: JournalEntry;
  period: AccountingPeriod | null;
  reversal_exists: boolean;
  error?: string;
};

function formatDate(value: string) {
  if (!value) return "—";
  const date = new Date(`${value.slice(0, 10)}T00:00:00`);
  return Number.isNaN(date.getTime())
    ? "—"
    : date.toLocaleDateString("en-GB");
}

function JournalEntryDetailsContent() {
  const params = useParams<{ id: string }>();
  const router = useRouter();
  const id = params.id;
  const [data, setData] = useState<DetailsResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [posting, setPosting] = useState(false);
  const [postingError, setPostingError] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [submissionError, setSubmissionError] = useState("");
  const [refreshKey, setRefreshKey] = useState(0);
  const [openPeriods, setOpenPeriods] = useState<AccountingPeriod[]>([]);
  const [correctionDate, setCorrectionDate] = useState("");
  const [correctionPeriod, setCorrectionPeriod] = useState("");
  const [correctionReason, setCorrectionReason] = useState("");
  const [correctionError, setCorrectionError] = useState("");
  const [correcting, setCorrecting] = useState(false);
  const [actionPermissions, setActionPermissions] = useState({
    canSubmit: false,
    canApprove: false,
    canReverse: false,
  });

  useEffect(() => {
    let active = true;

    void loadJournalActionPermissions().then((permissions) => {
      if (active) {
        setActionPermissions(permissions);
        if (permissions.canReverse) {
          void fetch("/api/accounting/periods", { cache: "no-store" })
            .then((response) => response.json())
            .then((result) => setOpenPeriods((result.periods ?? []).filter((period: AccountingPeriod) => period.status === "open")))
            .catch(() => setOpenPeriods([]));
        }
      }
    });

    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    if (!id) return;

    async function loadDetails() {
      try {
        setLoading(true);
        setError("");
        const response = await fetch(
          `/api/accounting/journal-entries/${id}`,
          { cache: "no-store" }
        );
        const result = await response.json();

        if (!response.ok) {
          throw new Error(
            result.error || "Unable to load journal entry details."
          );
        }

        setData(result);
      } catch (err) {
        setError(
          err instanceof Error
            ? err.message
            : "Unable to load journal entry details."
        );
      } finally {
        setLoading(false);
      }
    }

    void loadDetails();
  }, [id, refreshKey]);

  if (loading) {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-100">
        <p className="text-sm font-medium text-slate-600">
          Loading journal entry details...
        </p>
      </main>
    );
  }

  if (error || !data) {
    return (
      <main className="min-h-screen bg-slate-100 p-6">
        <div className="mx-auto max-w-6xl">
          <Link
            href="/"
            className="text-sm font-semibold text-blue-700 hover:underline"
          >
            ← Back to Dashboard
          </Link>
          <div className="mt-6 rounded-xl border border-red-200 bg-red-50 p-6">
            <p className="font-semibold text-red-800">
              Unable to display journal entry
            </p>
            <p className="mt-2 text-sm text-red-700">
              {error || "Journal entry information was not found."}
            </p>
          </div>
        </div>
      </main>
    );
  }

  const entry = data.entry;
  const lines = entry.journal_entry_lines
    .slice()
    .sort((a, b) => a.line_number - b.line_number);
  const totalDebit = formatMonetaryTotal(lines.map((line) => line.debit));
  const totalCredit = formatMonetaryTotal(lines.map((line) => line.credit));

  async function postJournalEntry() {
    setPosting(true);
    setPostingError("");

    try {
      const response = await fetch(
        `/api/accounting/journal-entries/${entry.id}/post`,
        { method: "POST" }
      );
      await handleJournalActionResponse(
        response,
        "Unable to post the journal entry.",
        () => setRefreshKey((current) => current + 1)
      );
    } catch (err) {
      setPostingError(
        err instanceof Error
          ? err.message
          : "Unable to post the journal entry."
      );
    } finally {
      setPosting(false);
    }
  }

  async function submitJournalEntry() {
    setSubmitting(true);
    setSubmissionError("");

    try {
      const response = await fetch(
        `/api/accounting/journal-entries/${entry.id}/submit`,
        { method: "POST" }
      );
      await handleJournalActionResponse(
        response,
        "Unable to submit the journal entry.",
        () => setRefreshKey((current) => current + 1)
      );
    } catch (err) {
      setSubmissionError(
        err instanceof Error
          ? err.message
          : "Unable to submit the journal entry."
      );
    } finally {
      setSubmitting(false);
    }
  }

  async function createFullReversal() {
    setCorrectionError("");
    setCorrecting(true);
    try {
      const response = await fetch(`/api/accounting/journal-entries/${entry.id}/reverse`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ entry_date: correctionDate, accounting_period_id: correctionPeriod, reason: correctionReason, request_id: crypto.randomUUID() }),
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.error || "Unable to create corrective journal.");
      router.push(`/journal-entries/${result.journal_entry_id}`);
    } catch (err) {
      setCorrectionError(err instanceof Error ? err.message : "Unable to create corrective journal.");
    } finally {
      setCorrecting(false);
    }
  }

  return (
    <main className="min-h-screen bg-slate-100 text-slate-800">
      <header className="bg-[#10294b] px-5 py-6 text-white md:px-8">
        <div className="mx-auto max-w-6xl">
          <Link href="/" className="text-sm text-blue-200 hover:text-white">
            ← Back to Dashboard
          </Link>
          <p className="mt-5 text-xs tracking-widest text-blue-200">
            SORAN UNIVERSITY · SU-IFMS
          </p>
          <h1 className="mt-2 text-2xl font-bold md:text-3xl">
            Journal Entry {entry.entry_number}
          </h1>
        </div>
      </header>

      <div className="mx-auto max-w-6xl space-y-5 p-5 md:p-8">
        <section className="grid gap-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:grid-cols-2 lg:grid-cols-4">
          <div>
            <p className="text-xs font-semibold uppercase text-slate-500">Date</p>
            <p className="mt-2 text-sm font-semibold">
              {formatDate(entry.entry_date)}
            </p>
          </div>
          <div>
            <p className="text-xs font-semibold uppercase text-slate-500">Status</p>
            <p className="mt-2 text-sm font-semibold capitalize">{entry.status}</p>
          </div>
          <div>
            <p className="text-xs font-semibold uppercase text-slate-500">Reference</p>
            <p className="mt-2 text-sm font-semibold">
              {entry.reference_number || "—"}
            </p>
          </div>
          <div>
            <p className="text-xs font-semibold uppercase text-slate-500">Period</p>
            <p className="mt-2 text-sm font-semibold">
              {data.period?.period_name || "Not assigned"}
            </p>
          </div>
        </section>

        <JournalEntryWorkflowActions
          status={entry.status}
          canSubmit={actionPermissions.canSubmit}
          canApprove={actionPermissions.canApprove}
          submitting={submitting}
          posting={posting}
          submissionError={submissionError}
          postingError={postingError}
          onSubmit={() => void submitJournalEntry()}
          onPost={() => void postJournalEntry()}
        />

        {actionPermissions.canReverse && entry.status === "posted" && !entry.reversal_of_id && (
          <section className="space-y-3 rounded-xl border border-amber-200 bg-amber-50 p-5">
            <h2 className="font-bold text-amber-950">Full journal correction</h2>
            {data.reversal_exists ? <p className="text-sm">A full correction is already linked to this journal.</p> : (
              <>
                <p className="text-sm text-amber-900">Creates a new draft with opposite lines. The original remains unchanged. Choose an open period and date; submission and posting permissions still apply.</p>
                <div className="grid gap-3 md:grid-cols-3">
                  <label className="text-sm">Correction date<input type="date" value={correctionDate} onChange={(event) => setCorrectionDate(event.target.value)} className="mt-1 w-full rounded border p-2" /></label>
                  <label className="text-sm">Open period<select value={correctionPeriod} onChange={(event) => setCorrectionPeriod(event.target.value)} className="mt-1 w-full rounded border p-2"><option value="">Choose period</option>{openPeriods.map((period) => <option key={period.id} value={period.id}>{period.period_name} ({period.start_date}–{period.end_date})</option>)}</select></label>
                  <label className="text-sm">Reason<textarea value={correctionReason} onChange={(event) => setCorrectionReason(event.target.value)} maxLength={2000} className="mt-1 w-full rounded border p-2" /></label>
                </div>
                <button type="button" disabled={correcting || !correctionDate || !correctionPeriod || !correctionReason.trim()} onClick={() => void createFullReversal()} className="rounded bg-amber-900 px-4 py-2 font-semibold text-white disabled:opacity-50">{correcting ? "Creating…" : "Create full corrective draft"}</button>
                {correctionError && <p role="alert" className="text-sm text-red-700">{correctionError}</p>}
              </>
            )}
          </section>
        )}

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold text-[#10294b]">Description</h2>
          <p className="mt-2 text-sm text-slate-700">
            {entry.description || "—"}
          </p>
          {entry.reversal_of_id && (
            <p className="mt-3 text-sm text-amber-900">
              Full corrective entry for <Link className="font-semibold underline" href={`/journal-entries/${entry.reversal_of_id}`}>the original journal</Link>. Reason: {entry.reversal_reason}
            </p>
          )}
        </section>

        <section className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
          <table className="w-full min-w-[700px] text-left text-sm">
            <thead className="bg-slate-100 text-xs text-slate-500">
              <tr>
                <th className="p-3">Line</th>
                <th className="p-3">Account</th>
                <th className="p-3">Description</th>
                <th className="p-3 text-right">Debit</th>
                <th className="p-3 text-right">Credit</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {lines.map((line) => (
                <tr key={line.id}>
                  <td className="p-3">{line.line_number}</td>
                  <td className="p-3">
                    {line.chart_of_accounts
                      ? `${line.chart_of_accounts.account_code} — ${line.chart_of_accounts.account_name}`
                      : "—"}
                  </td>
                  <td className="p-3">{line.description || "—"}</td>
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
                <td colSpan={3} className="p-3 text-right">Entry Total</td>
                <td className="p-3 text-right">
                  {totalDebit ?? "Unable to calculate"}
                </td>
                <td className="p-3 text-right">
                  {totalCredit ?? "Unable to calculate"}
                </td>
              </tr>
            </tfoot>
          </table>
        </section>

        <p className="text-xs text-slate-400">
          Posted at: {entry.posted_at
            ? new Date(entry.posted_at).toLocaleString()
            : "Not posted"}
        </p>

        <JournalEntryAuditHistory key={entry.id} journalEntryId={entry.id} />
      </div>
    </main>
  );
}

export default function JournalEntryDetailsPage() {
  return (
    <Suspense
      fallback={
        <main className="flex min-h-screen items-center justify-center bg-slate-100">
          <p className="text-sm font-medium text-slate-600">
            Loading journal entry details...
          </p>
        </main>
      }
    >
      <JournalEntryDetailsContent />
    </Suspense>
  );
}
