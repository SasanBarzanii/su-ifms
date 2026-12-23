"use client";

import { useEffect, useState, type FormEvent } from "react";
import { mayReadRegister, reportRegisters, tReport } from "@/src/lib/reporting-workspace";

export type DashboardTarget = "General Ledger" | "Budgets & Assets" | "Financial Reports" | "Journal Entries" | "Expenses & Suppliers";
type State = "ready" | "hidden" | "select_filter" | "not_approved" | "unavailable" | "use_report";
type AmountRow = { currency: string; allocated?: string; spent?: string; outstanding_amount?: string };
type Metric = { state: State; totals?: AmountRow[]; version?: number; count?: number };
type Overview = { budget: Metric; obligations: Metric; approvals: { journals: Metric; expenses: Metric } };
const labels = {
  title: ["Executive overview", "پوختەی بەڕێوەبەری", "الملخص التنفيذي"],
  budget: ["Budget vs actual spending", "بودجە و خەرجیی ڕاستەقینە", "الموازنة مقابل الإنفاق الفعلي"],
  obligations: ["Outstanding obligations", "پابەندییە ماوەکان", "الالتزامات القائمة"],
  approvals: ["Awaiting review", "چاوەڕوانی پێداچوونەوە", "بانتظار المراجعة"],
  budgetBasis: ["Current approved allocations and recorded spending for the selected financial year.", "دابەشکراوە پەسەندکراوەکانی ئێستا و خەرجیی تۆمارکراو بۆ ساڵی داراییی هەڵبژێردراو.", "التخصيصات المعتمدة الحالية والإنفاق المسجل للسنة المالية المختارة."],
  obligationBasis: ["From the approved statement for the selected date.", "لە بەیاننامەی پەسەندکراوی بەرواری هەڵبژێردراوەوە.", "من الكشف المعتمد للتاريخ المحدد."],
  approvalsBasis: ["Submitted items from other users in the queues you can review. Includes items from any date.", "بڕگە نێردراوەکانی بەکارهێنەرانی تر لە لیستەکانی پێداچوونەوە کە مۆڵەتت بۆیان هەیە. هەموو بەروارەکان دەگرێتەوە.", "العناصر المقدمة من مستخدمين آخرين في قوائم المراجعة المتاحة لك، من أي تاريخ."],
  year: ["Financial year", "ساڵی دارایی", "السنة المالية"],
  date: ["Obligations as of", "پابەندییەکان تا بەرواری", "الالتزامات كما في"],
  refresh: ["Update overview", "نوێکردنەوەی پوختە", "تحديث الملخص"],
  loading: ["Loading overview…", "پوختەکە بار دەکرێت…", "جارٍ تحميل الملخص…"],
  unavailable: ["Could not load this summary. Try again.", "ئەم پوختەیە بار نەکرا. دووبارە هەوڵ بدە.", "تعذّر تحميل هذا الملخص. حاول مرة أخرى."],
  invalid: ["Enter a valid financial year or date.", "ساڵێکی دارایی یان بەروارێکی دروست بنووسە.", "أدخل سنة مالية أو تاريخاً صالحاً."],
  chooseYear: ["Choose a financial year to see the comparison.", "ساڵێکی دارایی هەڵبژێرە بۆ بینینی بەراوردەکە.", "اختر سنة مالية لعرض المقارنة."],
  chooseDate: ["Choose a date to view the approved statement summary.", "بەروارێک هەڵبژێرە بۆ بینینی پوختەی بەیاننامەی پەسەندکراو.", "اختر تاريخاً لعرض ملخص الكشف المعتمد."],
  notApproved: ["No approved obligations statement for this date. This does not mean there are no obligations.", "بەیاننامەی پەسەندکراوی پابەندییەکان بۆ ئەم بەروارە نییە. ئەمە بە مانای نەبوونی پابەندی نییە.", "لا يوجد كشف التزامات معتمد لهذا التاريخ. هذا لا يعني عدم وجود التزامات."],
  emptyBudget: ["No approved allocations for this financial year.", "هیچ دابەشکردنێکی پەسەندکراو بۆ ئەم ساڵە دارایییە نییە.", "لا توجد تخصيصات معتمدة لهذه السنة المالية."],
  emptyObligations: ["No open items in this approved statement.", "هیچ بڕگەیەکی ماوە لەم بەیاننامە پەسەندکراوەدا نییە.", "لا توجد بنود مفتوحة في هذا الكشف المعتمد."],
  tooLarge: ["Use Financial Reports to review these records. The overview will not show partial totals.", "بۆ پێداچوونەوە بە تۆمارەکان، ڕاپۆرتە داراییەکان بەکاربهێنە. پوختەکە کۆی ناتەواو پیشان نادات.", "راجع هذه السجلات في التقارير المالية. لا يعرض الملخص إجماليات جزئية."],
  budgetLink: ["Open Budgets & Assets", "کردنەوەی بودجە و سامانەکان", "فتح الموازنات والأصول"],
  reportsLink: ["Open Financial Reports", "کردنەوەی ڕاپۆرتە داراییەکان", "فتح التقارير المالية"],
  journalsLink: ["Open Journal Entries", "کردنەوەی تۆمارەکانی ڕۆژنامە", "فتح قيود اليومية"],
  expensesLink: ["Open Expenses & Suppliers", "کردنەوەی خەرجی و دابینکەران", "فتح المصروفات والموردين"],
   currency: ["Currency", "دراو", "العملة"],
  allocated: ["Approved budget", "بودجەی پەسەندکراو", "الموازنة المعتمدة"],
  spent: ["Recorded spending", "خەرجیی تۆمارکراو", "الإنفاق المسجل"],
  outstanding_amount: ["Outstanding amount", "بڕی ماوە", "المبلغ المتبقي"],
  version: ["Approved version", "وەشانی پەسەندکراو", "الإصدار المعتمد"],
  journals: ["Submitted journal entries", "تۆمارە نێردراوەکانی ڕۆژنامە", "قيود اليومية المقدمة"],
  expenses: ["Submitted expenses", "خەرجییە نێردراوەکان", "المصروفات المقدمة"],
} as const;
const card = "min-w-0 rounded-xl border border-slate-200 bg-white p-4 shadow-sm";
const control = "w-full min-w-0 rounded-lg border border-slate-300 bg-white px-3 py-2";
const action = "mt-4 block min-h-11 w-fit rounded-md px-1 py-2 text-start text-sm font-semibold text-[#193b66] underline underline-offset-4 hover:text-[#10294b]";
const canRead = (n: number, permissions: readonly string[]) => {
  const report = reportRegisters.find(report => report.n === n);
  return !!report && mayReadRegister(report, permissions);
};

async function loadOverview(year: string, date: string, signal?: AbortSignal) {
  const query = new URLSearchParams();
  if (year) query.set("year", year);
  if (date) query.set("as_of", date);
  const response = await fetch("/api/dashboard/overview?" + query, { cache: "no-store", signal });
  if (!response.ok) throw new Error(response.status === 400 ? "invalid" : "unavailable");
  return await response.json() as Overview;
}

export default function ExecutiveDashboardOverview({ language, permissions, onNavigate }: {
  language: string; permissions: readonly string[]; onNavigate?: (target: DashboardTarget) => void;
}) {
  const t = (key: keyof typeof labels) => tReport(labels[key], language);
  const showBudget = canRead(34, permissions), showObligations = canRead(62, permissions);
  const showJournals = ["accounting.view", "accounting.approve"].every(x => permissions.includes(x));
  const showExpenses = ["expenses.view", "expenses.approve", "expenses.approve_high"].every(x => permissions.includes(x));
  const showApprovals = showJournals || showExpenses;
  const [year, setYear] = useState(""), [date, setDate] = useState("");
  const [result, setResult] = useState<{ data: Overview; year: string; date: string } | null>(null);
  const [failure, setFailure] = useState<"invalid" | "unavailable" | null>(null);
  const [busy, setBusy] = useState(showApprovals);
  const [request, setRequest] = useState(showApprovals ? { year: "", date: "" } : null);

  useEffect(() => {
    if (!request) return;
    const controller = new AbortController();
    void loadOverview(request.year, request.date, controller.signal).then(data => {
      if (!controller.signal.aborted) setResult({ data, ...request });
    }).catch(error => {
      if (!controller.signal.aborted) setFailure(error instanceof Error && error.message === "invalid" ? "invalid" : "unavailable");
    }).finally(() => { if (!controller.signal.aborted) setBusy(false); });
    return () => controller.abort();
  }, [request]);

  if (!showBudget && !showObligations && !showApprovals) return null;
  const budget = result?.data.budget, obligations = result?.data.obligations, approvals = result?.data.approvals;
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true); setFailure(null); setResult(null);
    setRequest({ year: showBudget ? year : "", date: showObligations ? date : "" });
  }

  function link(label: keyof typeof labels, target: DashboardTarget) {
    return onNavigate && <button type="button" onClick={() => onNavigate(target)} className={action}>{t(label)}</button>;
  }

  function financialSummary(metric: Metric | undefined, kind: "budget" | "obligations") {
    if (!metric || metric.state === "select_filter") return <p>{t(kind === "budget" ? "chooseYear" : "chooseDate")}</p>;
    if (metric.state === "hidden") return null;
    if (metric.state === "not_approved") return <p>{t("notApproved")}</p>;
    if (metric.state === "use_report") return <p>{t("tooLarge")}</p>;
    if (metric.state !== "ready" || !Array.isArray(metric.totals)) return <p>{t("unavailable")}</p>;
    if (metric.totals.length === 0) return <p>{t(kind === "budget" ? "emptyBudget" : "emptyObligations")}</p>;
    const cols = kind === "budget" ? ["allocated", "spent"] as const : ["outstanding_amount"] as const;
    return <div className="max-w-full overflow-x-auto"><table className="w-full min-w-max border-collapse text-sm">
      <thead><tr><th scope="col" className="p-2 text-start">{t("currency")}</th>{cols.map(key => <th key={key} scope="col" className="p-2 text-start">{t(key)}</th>)}</tr></thead>
      <tbody>{metric.totals.map(row => <tr key={row.currency} className="border-t border-slate-200">
        <th scope="row" className="p-2 text-start"><bdi>{row.currency}</bdi></th>
        {cols.map(key => <td key={key} className="p-2 text-start tabular-nums"><bdi>{row[key]}</bdi></td>)}
      </tr>)}</tbody></table></div>;
  }

  return <section className="min-w-0 rounded-xl border border-slate-200 bg-slate-50 p-4 sm:p-6" aria-labelledby="executive-overview-heading">
    <h3 id="executive-overview-heading" className="text-lg font-bold text-[#10294b]">{t("title")}</h3>
    <form onSubmit={submit} className="mt-4 flex flex-wrap items-end gap-3">
      {showBudget && <label className="min-w-0 grow basis-36 text-sm">{t("year")}
        <input className={control} type="number" inputMode="numeric" min="1" max="9998" step="1" value={year} onChange={event => setYear(event.target.value)} />
      </label>}
      {showObligations && <label className="min-w-0 grow basis-36 text-sm">{t("date")}
        <input className={control} type="date" value={date} onChange={event => setDate(event.target.value)} />
      </label>}
      <button className="min-h-11 rounded-lg bg-[#10294b] px-4 py-2 font-semibold text-white disabled:opacity-50" disabled={busy}>{t("refresh")}</button>
    </form>
    {busy && <p role="status" className="mt-2 text-sm">{t("loading")}</p>}
    {failure && <p role="alert" className="mt-2 text-sm text-red-800">{t(failure)}</p>}
    <div className="mt-4 grid gap-3 md:grid-cols-2 2xl:grid-cols-3">
      {showBudget && budget?.state !== "hidden" && <article className={card}>
        <h4 className="font-bold text-[#10294b]">{t("budget")}</h4>
        <p className="my-2 text-sm text-slate-600">{t("budgetBasis")}{result?.year && <> <bdi>{result.year}</bdi></>}</p>
        <div className="text-sm">{financialSummary(budget, "budget")}</div>
        {budget?.state === "use_report" ? link("reportsLink", "Financial Reports") : link("budgetLink", "Budgets & Assets")}
      </article>}
      {showObligations && obligations?.state !== "hidden" && <article className={card}>
        <h4 className="font-bold text-[#10294b]">{t("obligations")}</h4>
        <p className="my-2 text-sm text-slate-600">{t("obligationBasis")}{result?.date && <> <bdi>{result.date}</bdi></>}</p>
        <div className="text-sm">{financialSummary(obligations, "obligations")}</div>
        {obligations?.state === "ready" && obligations.version && <p className="mt-2 text-xs text-slate-600">{t("version")}: <bdi>{obligations.version}</bdi></p>}
        {link("reportsLink", "Financial Reports")}
      </article>}
      {showApprovals && <article className={card}>
        <h4 className="font-bold text-[#10294b]">{t("approvals")}</h4>
        <p className="my-2 text-sm text-slate-600">{t("approvalsBasis")}</p>
        <dl className="space-y-2 text-sm">
          {showJournals && approvals?.journals.state !== "hidden" && <div>
            <dt>{t("journals")}</dt>
            <dd className="font-semibold">{approvals?.journals.state === "ready" ? <bdi>{approvals.journals.count}</bdi> : approvals && t("unavailable")}</dd>
            <dd>{link("journalsLink", "Journal Entries")}</dd>
          </div>}
          {showExpenses && approvals?.expenses.state !== "hidden" && <div>
            <dt>{t("expenses")}</dt>
            <dd className="font-semibold">{approvals?.expenses.state === "ready" ? <bdi>{approvals.expenses.count}</bdi> : approvals && t("unavailable")}</dd>
            <dd>{link("expensesLink", "Expenses & Suppliers")}</dd>
          </div>}
        </dl>
      </article>}
    </div>
  </section>;
}
