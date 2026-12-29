
"use client";

import { accountingAccountName, useAccountingUi } from "@/components/accounting-ui-language";
import { useEffect, useRef, useState, type FormEvent } from "react";
import Link from "next/link";
import { checkPendingAiProposal,takePendingAiProposal,type PendingAiProposal } from "@/src/lib/ai-sib/pending-proposal";
import { aiCopy } from "@/src/lib/ai-sib/copy";
import { getJournalDraftTotals, parseJournalDraftAmount } from "@/src/lib/journal-entry-validation";

type Account = {
  id: string;
  account_code: string;
  account_name: string;
  account_name_ku: string | null;
  account_name_ar: string | null;
};

type Period = {
  id: string;
  period_name: string;
  financial_year: number;
  start_date: string;
  end_date: string;
};

type EntryLine = {
  id: number;
  account_id: string;
  description: string;
  debit: string;
  credit: string;
};

function localDate() {
  const now = new Date();
  const year = now.getFullYear();
  const month = String(now.getMonth() + 1).padStart(2, "0");
  const day = String(now.getDate()).padStart(2, "0");

  return `${year}-${month}-${day}`;
}

export default function NewJournalEntryPage() {
  const { t, dir, lang, language } = useAccountingUi();
  const initialAiCopy=useRef(aiCopy[language]);
  const pendingRequest = useRef<{ fingerprint: string; key: string } | null>(null);
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [periods, setPeriods] = useState<Period[]>([]);
  const [entryDate, setEntryDate] = useState("");
  const [description, setDescription] = useState("");
  const [reference, setReference] = useState("");
  const [periodId, setPeriodId] = useState("");
  const [lines, setLines] = useState<EntryLine[]>([
    { id: 1, account_id: "", description: "", debit: "", credit: "" },
    { id: 2, account_id: "", description: "", debit: "", credit: "" },
  ]);
  const [loading, setLoading] = useState(true);
  const [optionsFailed,setOptionsFailed]=useState(false),[optionsRevision,setOptionsRevision]=useState(0);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");
  const [aiProposal,setAiProposal]=useState<PendingAiProposal|null>(null);

  useEffect(() => {
    const controller=new AbortController();
    const timeoutId = window.setTimeout(() => {
      setEntryDate(current=>current||localDate());
    }, 0);

    async function loadOptions() {
      try {
        const response = await fetch(
          "/api/accounting/journal-entry-options",
          { cache: "no-store",signal:controller.signal }
        );

        const data = await response.json();
        if(controller.signal.aborted)return;

        if (!response.ok||!Array.isArray(data.accounts)||!Array.isArray(data.periods)) {
          throw new Error("Unable to load accounting options.");
        }

        setAccounts(data.accounts ?? []);
        setPeriods(data.periods ?? []);
        const pending=takePendingAiProposal();
        if(pending){
          const p=pending.proposal;
          if(await checkPendingAiProposal(pending)&&!controller.signal.aborted&&
            (data.periods??[]).some((period:Period)=>period.id===p.accounting_period_id&&period.start_date<=p.entry_date&&period.end_date>=p.entry_date)&&
            p.lines.every(line=>(data.accounts??[]).some((account:Account)=>account.id===line.account_id))){
            setEntryDate(p.entry_date);setDescription(p.description);setReference(p.reference_number);setPeriodId(p.accounting_period_id);
            setLines(p.lines.map((line,index)=>({id:index+1,account_id:line.account_id,description:line.description,debit:line.debit,credit:line.credit})));
            setAiProposal(pending);
          }else if(!controller.signal.aborted)setError("AI-S.I.B: "+initialAiCopy.current.policyChanged);
        }
      } catch {
        if(!controller.signal.aborted){setAccounts([]);setPeriods([]);setOptionsFailed(true);}
      } finally {
        if(!controller.signal.aborted)setLoading(false);
      }
    }

    loadOptions();

    return () => {window.clearTimeout(timeoutId);controller.abort();};
  }, [optionsRevision]);

  const { totalDebit, totalCredit, balanced } = getJournalDraftTotals(lines);

  function updateLine(
    id: number,
    field: keyof EntryLine,
    value: string
  ) {
    setLines((current) =>
      current.map((line) =>
        line.id === id ? { ...line, [field]: value } : line
      )
    );
  }

  function addLine() {
    setLines((current) => [
      ...current,
      {
        id: Math.max(0, ...current.map((line) => line.id)) + 1,
        account_id: "",
        description: "",
        debit: "",
        credit: "",
      },
    ]);
  }

  function removeLine(id: number) {
    if (lines.length <= 2) return;
    setLines((current) => current.filter((line) => line.id !== id));
  }

  async function saveDraft(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");
    setSuccess("");

    if (!entryDate) {
      setError("Please select a journal date.");
      return;
    }

    if (accounts.length === 0) {
      setError("There are no active, postable accounts available.");
      return;
    }

    const draftLines = [];
    for (const line of lines) {
      const debit = parseJournalDraftAmount(line.debit);
      const credit = parseJournalDraftAmount(line.credit);

      if (!line.account_id) {
        setError("Please select an account for every journal line.");
        return;
      }
      if (debit === null || credit === null) {
        setError("Amounts must be valid, exactly representable numbers with no more than two decimal places.");
        return;
      }
      if ((debit.cents === "0") === (credit.cents === "0")) {
        setError("Each line must contain either a positive debit or a positive credit, not both.");
        return;
      }
      draftLines.push({
        account_id: line.account_id,
        description: line.description.trim() || null,
        debit: debit.decimal,
        credit: credit.decimal,
      });
    }

    if (!balanced) {
      setError("Total debit and total credit must be equal and greater than zero.");
      return;
    }

    setSaving(true);

    try {
      if(aiProposal&&(entryDate!==aiProposal.effectiveDate||!(await checkPendingAiProposal(aiProposal)))) {
        throw new Error(aiCopy[language].policyChanged);
      }
      const payload = JSON.stringify({
        entry_date: entryDate,
        description: description.trim(),
        reference_number: reference.trim() || null,
        accounting_period_id: periodId || null,
        lines: draftLines,
      });
      if (pendingRequest.current?.fingerprint !== payload) {
        pendingRequest.current = { fingerprint: payload, key: crypto.randomUUID() };
      }
      const response = await fetch("/api/accounting/journal-entries", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Idempotency-Key": pendingRequest.current.key,
        },
        body: payload,
      });

      const data = await response.json();

      if (!response.ok) {
        throw new Error(data.error || "Unable to save journal entry.");
      }

      setSuccess(
        `Draft saved successfully. Journal ID: ${data.journal_entry_id}`
      );

      setDescription("");
      setReference("");
      setPeriodId("");
      setEntryDate(localDate());
      setLines([
        { id: 1, account_id: "", description: "", debit: "", credit: "" },
        { id: 2, account_id: "", description: "", debit: "", credit: "" },
      ]);
      pendingRequest.current = null;
      setAiProposal(null);
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : "An unexpected error occurred."
      );
    } finally {
      setSaving(false);
    }
  }

  return (
    <main dir={dir} lang={lang} className="min-h-screen bg-slate-100 text-slate-800">
      <header className="border-b border-slate-200 bg-[#10294b] px-5 py-5 text-white md:px-8">
        <div className="mx-auto max-w-6xl">
          <p className="text-xs tracking-widest text-blue-200">
            {t("SORAN UNIVERSITY · SU-IFMS")}
          </p>
          <h1 className="mt-2 text-2xl font-bold">
            {t("Create Journal Entry")}
          </h1>
          <p className="mt-1 text-sm text-blue-100">
            {t("General Ledger · Double-entry accounting")}
          </p>
        </div>
      </header>

      <div className="mx-auto max-w-6xl space-y-6 p-5 md:p-8">
        <Link
          href="/"
          className="inline-flex rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-[#10294b] hover:bg-slate-50"
        >
          {t("← Back to Dashboard")}
        </Link>

        {loading ? (
          <div className="rounded-xl border bg-white p-10 text-center">
            {t("Loading accounts and accounting periods...")}
          </div>
        ) : optionsFailed ? (
          <div role="alert" className="rounded-xl border border-red-300 bg-white p-6">
            <p>{t("Unable to load accounting options.")}</p>
            <button type="button" className="mt-3 rounded border px-3 py-2" onClick={()=>{setOptionsFailed(false);setLoading(true);setError("");setOptionsRevision(n=>n+1);}}>{language==="KU"?"دووبارە هەوڵ بدە":language==="AR"?"إعادة المحاولة":"Retry"}</button>
          </div>
        ) : (
          <form onSubmit={saveDraft} className="space-y-6">
            {aiProposal&&<section role="status" className="rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm text-amber-900">
              <h2 className="font-semibold">{aiCopy[language].proposal}</h2>
              <p>{aiCopy[language].proposalNotice}</p>
              <button type="button" disabled={saving} onClick={()=>{setAiProposal(null);setDescription("");setReference("");setPeriodId("");setEntryDate(localDate());setLines([{id:1,account_id:"",description:"",debit:"",credit:""},{id:2,account_id:"",description:"",debit:"",credit:""}]);setError("");pendingRequest.current=null;}} className="mt-2 rounded-lg border border-amber-400 px-3 py-2">{aiCopy[language].discardProposal}</button>
            </section>}
            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm md:p-7">
              <h2 className="mb-5 text-lg font-bold text-[#10294b]">
                {t("Journal Information")}
              </h2>

              <div className="grid gap-5 md:grid-cols-2">
                <label className="block">
                  <span className="mb-2 block text-sm font-semibold">
                    {t("Journal Date *")}
                  </span>
                  <input
                    type="date"
                    required
                    value={entryDate}
                    onChange={(e) => setEntryDate(e.target.value)}
                    className="w-full rounded-lg border border-slate-300 p-3"
                  />
                </label>

                <label className="block">
                  <span className="mb-2 block text-sm font-semibold">
                    {t("Reference Number")}
                  </span>
                  <input
                    value={reference}
                    onChange={(e) => setReference(e.target.value)}
                    maxLength={100}
                    placeholder={t("Optional reference")}
                    className="w-full rounded-lg border border-slate-300 p-3"
                  />
                </label>

                <label className="block md:col-span-2">
                  <span className="mb-2 block text-sm font-semibold">
                    {t("Description *")}
                  </span>
                  <textarea
                    required
                    value={description}
                    onChange={(e) => setDescription(e.target.value)}
                    maxLength={2000}
                    rows={3}
                    placeholder={t("Describe the purpose of this journal entry")}
                    className="w-full rounded-lg border border-slate-300 p-3"
                  />
                </label>

                <label className="block md:col-span-2">
                  <span className="mb-2 block text-sm font-semibold">
                    {t("Accounting Period")}
                  </span>
                  <select
                    value={periodId}
                    onChange={(e) => setPeriodId(e.target.value)}
                    className="w-full rounded-lg border border-slate-300 bg-white p-3"
                  >
                    <option value="">{t("No period assigned yet")}</option>
                    {periods.map((period) => (
                      <option key={period.id} value={period.id}>
                        {period.period_name} · {period.financial_year} (
                        {period.start_date}{t("to")} {period.end_date})
                      </option>
                    ))}
                  </select>
                  <p className="mt-2 text-xs text-slate-500">
                    {t("A period must be assigned before this entry can be submitted.")}
                  </p>
                </label>
              </div>
            </section>

            <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm md:p-7">
              <div className="mb-5 flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h2 className="text-lg font-bold text-[#10294b]">
                    {t("Journal Lines")}
                  </h2>
                  <p className="mt-1 text-sm text-slate-500">
                    {t("Enter the debit and credit sides of the transaction.")}
                  </p>
                </div>

                <button
                  type="button"
                  onClick={addLine}
                  disabled={accounts.length === 0}
                  className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66] disabled:opacity-50"
                >
                  {t("+ Add Line")}
                </button>
              </div>

              {accounts.length === 0 ? (
                <div className="rounded-lg border border-amber-200 bg-amber-50 p-5 text-sm text-amber-900">
                  {t("No active, postable accounts are available. Add the institution's approved Chart of Accounts before creating journal entries.")}
                </div>
              ) : (
                <div className="space-y-5">
                  {lines.map((line, index) => (
                    <div
                      key={line.id}
                      className="rounded-lg border border-slate-200 bg-slate-50 p-4"
                    >
                      <div className="mb-4 flex items-center justify-between">
                        <h3 className="font-bold text-[#10294b]">
                          {t("Line")} {index + 1}
                        </h3>

                        <button
                          type="button"
                          onClick={() => removeLine(line.id)}
                          disabled={lines.length <= 2}
                          className="text-sm font-semibold text-red-600 disabled:opacity-30"
                        >
                          {t("Remove")}
                        </button>
                      </div>

                      <div className="grid gap-4 md:grid-cols-2">
                        <label className="block md:col-span-2">
                          <span className="mb-2 block text-sm font-semibold">
                            {t("Account *")}
                          </span>
                          <select
                            required
                            value={line.account_id}
                            onChange={(e) =>
                              updateLine(line.id, "account_id", e.target.value)
                            }
                            className="w-full rounded-lg border border-slate-300 bg-white p-3"
                          >
                            <option value="">{t("Select an account")}</option>
                            {accounts.map((account) => (
                              <option key={account.id} value={account.id}>
                                {account.account_code} — {accountingAccountName(account, language)}
                              </option>
                            ))}
                          </select>
                        </label>

                        <label className="block md:col-span-2">
                          <span className="mb-2 block text-sm font-semibold">
                            {t("Line Description")}
                          </span>
                          <input
                            value={line.description}
                            onChange={(e) =>
                              updateLine(line.id, "description", e.target.value)
                            }
                            maxLength={1000}
                            placeholder={t("Optional line description")}
                            className="w-full rounded-lg border border-slate-300 bg-white p-3"
                          />
                        </label>

                        <label className="block">
                          <span className="mb-2 block text-sm font-semibold">
                            {t("Debit")}
                          </span>
                          <input
                            type="text"
                            inputMode="decimal"
                            value={line.debit}
                            onChange={(e) =>
                              updateLine(line.id, "debit", e.target.value)
                            }
                            placeholder="0.00"
                            className="w-full rounded-lg border border-slate-300 bg-white p-3"
                          />
                        </label>

                        <label className="block">
                          <span className="mb-2 block text-sm font-semibold">
                            {t("Credit")}
                          </span>
                          <input
                            type="text"
                            inputMode="decimal"
                            value={line.credit}
                            onChange={(e) =>
                              updateLine(line.id, "credit", e.target.value)
                            }
                            placeholder="0.00"
                            className="w-full rounded-lg border border-slate-300 bg-white p-3"
                          />
                        </label>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section className="grid gap-4 sm:grid-cols-2">
              <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                <p className="text-sm text-slate-500">{t("Total Debit")}</p>
                <p className="mt-2 text-2xl font-bold text-[#10294b]">
                  {totalDebit ?? "—"}
                </p>
              </div>

              <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
                <p className="text-sm text-slate-500">{t("Total Credit")}</p>
                <p className="mt-2 text-2xl font-bold text-[#10294b]">
                  {totalCredit ?? "—"}
                </p>
              </div>
            </section>

            <div
              className={`rounded-lg border p-4 text-sm font-semibold ${
                balanced
                  ? "border-green-200 bg-green-50 text-green-800"
                  : "border-amber-200 bg-amber-50 text-amber-800"
              }`}
            >
              {balanced
                ? t("✓ Journal entry is balanced.")
                : totalDebit === null || totalCredit === null
                  ? t("Amounts must be valid, exactly representable numbers with no more than two decimal places.")
                  : t("Journal entry is not balanced yet. Debit and credit totals must match.")}
            </div>

            {error && (
              <div className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-700">
                {t(error)}
              </div>
            )}

            {success && (
              <div className="break-all rounded-lg border border-green-200 bg-green-50 p-4 text-sm text-green-800">
                {t(success)}
              </div>
            )}

            <div className="flex flex-wrap justify-end gap-3">
              <Link
                href="/"
                className="rounded-lg border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700"
              >
                {t("Cancel")}
              </Link>

              <button
                type="submit"
                disabled={
                  saving ||
                  loading ||
                  accounts.length === 0 ||
                  !balanced
                }
                className="rounded-lg bg-[#10294b] px-6 py-3 text-sm font-bold text-white hover:bg-[#193b66] disabled:cursor-not-allowed disabled:opacity-50"
              >
                {saving ? t("Saving...") : t("Save as Draft")}
              </button>
            </div>
          </form>
        )}

        <footer className="border-t border-slate-200 pt-5 text-center text-xs text-slate-400">
          {t("SU-IFMS · Soran University · Development Preview")}
        </footer>
      </div>
    </main>
  );
}
