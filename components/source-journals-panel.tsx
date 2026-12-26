"use client";

import Link from "next/link";
import { useRef, useState, type FormEvent } from "react";
import { ledgerCount, ledgerDate } from "@/src/lib/general-ledger-copy";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";
import { canViewSourceKind, sourceKinds, type SourceJournalRow, type SourceKind } from "@/src/lib/source-journals";

const copy = {
  EN: {
    title: "Source journal reconciliation", kind: "Financial event", from: "From", to: "To", search: "Find events",
    date: "Event date", reference: "Reference", source: "Source amount", journal: "Journal", status: "Status",
    mapping: "Mapping version", postingDate: "Journal date (optional)", generate: "Generate draft", pending: "Working…",
    empty: "No events were found in this date range.", reload: "Find events for the selected filters before generating a draft.", previous: "Previous", next: "Next", reversal: "Reversal",
    kinds: ["Tuition receipt", "Tuition refund", "Tuition reversal", "University grant disbursement", "Expense recognition", "Expense payment", "Asset acquisition", "Asset depreciation", "Asset disposal", "Tuition assessment", "Tuition increase", "Tuition reduction", "Tuition adjustment expiry"],
    states: { unlinked: "Unlinked", draft: "Draft", submitted: "Submitted", posted: "Posted", reversed: "Reversed", mismatch: "Difference detected", evidence_review: "Historical payment evidence needs review" },
    errors: {
      source_forbidden: "You do not have permission for this operation.", source_missing: "This event is unavailable.",
      source_invalid: "Select a valid event and journal date.", source_date_range: "Enter a valid date range of up to 366 days.",
      source_evidence_review_required: "Independently verify the historical payment evidence in the source register before accounting.",
      source_original_required: "Post the original source journal and resolve any journal reversal first.",
      source_asset_depreciation_required: "Post all required earlier depreciation journals before continuing.",
      source_mapping_required: "An approved, effective account mapping is required for this event and currency.",
      source_account_unavailable: "The mapping must use active, postable accounts.",
      source_posting_date: "The journal date does not meet the approved posting date rule.",
      source_open_period: "The journal date must fall in an open accounting period.",
      source_expiry_mapping: "The expiry must reverse the posted adjustment using the same amount and accounts.",
      source_rate_required: "An approved exchange rate and rounding rule are required.",
      source_amount_precision: "The amount cannot be posted under the approved rounding rule.",
      source_ledger_currency: "The mapping currency differs from the configured ledger currency.",
      source_draft_refresh_failed: "The draft was created, but refreshing events failed. Find events again to see its updated journal status.",
      source_failure: "Could not complete the source journal operation.",
    },
  },
  KU: {
    title: "تێکڕاکردنەوەی تۆمارە ژمێریارییەکانی سەرچاوە", kind: "ڕووداوی دارایی", from: "لە", to: "تا", search: "گەڕان بەدوای ڕووداو",
    date: "بەرواری ڕووداو", reference: "ژمارەی بەڵگە", source: "بڕی سەرچاوە", journal: "تۆماری ژمێریاری", status: "دۆخ",
    mapping: "وەشانی بەستنەوەی هەژمار", postingDate: "بەرواری تۆمار (ئارەزوومەندانە)", generate: "دروستکردنی ڕەشنووس", pending: "چاوەڕوان بە…",
    empty: "هیچ ڕووداوێک لەم ماوەیەدا نەدۆزرایەوە.", reload: "پێش دروستکردنی ڕەشنووس، ڕووداوەکان بە پێی فلتەرە هەڵبژێردراوەکان بدۆزەوە.", previous: "پێشوو", next: "دواتر", reversal: "پێچەوانەکردنەوە",
    kinds: ["پسولەی کرێی خوێندن", "گەڕاندنەوەی کرێی خوێندن", "پێچەوانەکردنەوەی کرێی خوێندن", "خەرجکردنی بەخشینی زانکۆ", "دانپێدانانی خەرجی", "پارەدانی خەرجی", "بەدەستهێنانی سامان", "دابەزینی بەهای سامان", "دەرهێنانی سامان", "هەژمارکردنی کرێی خوێندن", "زیادکردنی کرێی خوێندن", "کەمکردنەوەی کرێی خوێندن", "بەسەرچوونی هەمواری کرێی خوێندن"],
    states: { unlinked: "نەبەستراوەتەوە", draft: "ڕەشنووس", submitted: "پێشکەشکراو", posted: "تۆمارکراو", reversed: "پێچەوانە کراوەتەوە", mismatch: "جیاوازی هەیە", evidence_review: "بەڵگەی پارەدانی پێشوو پێویستی بە پێداچوونەوە هەیە" },
    errors: {
      source_forbidden: "مۆڵەتی ئەم کردارەت نییە.", source_missing: "ئەم ڕووداوە بەردەست نییە.",
      source_invalid: "ڕووداو و بەرواری تۆمارێکی دروست هەڵبژێرە.", source_date_range: "ماوەیەکی دروست تا ٣٦٦ ڕۆژ بنووسە.",
      source_evidence_review_required: "پێش تۆماری ژمێریاری بەڵگەی پارەدانی پێشوو بە سەربەخۆیی پشتڕاست بکەوە.",
      source_original_required: "سەرەتا تۆماری سەرچاوەکە تۆمار بکە و پێچەوانەکردنەوەکە چارەسەر بکە.",
      source_asset_depreciation_required: "سەرەتا هەموو تۆمارە پێویستەکانی دابەزینی بەهای پێشوو تۆمار بکە.",
      source_mapping_required: "بەستنەوەی هەژماری پەسەندکراو و کاریگەر بۆ ئەم ڕووداوە و دراوە پێویستە.",
      source_account_unavailable: "هەژمارەکان دەبێت چالاک و ئامادەی تۆمارکردن بن.",
      source_posting_date: "بەرواری تۆمار لەگەڵ یاسای پەسەندکراو ناگونجێت.",
      source_open_period: "بەروارەکە دەبێت لە ماوەیەکی ژمێریاری کراوەدا بێت.",
      source_expiry_mapping: "بەسەرچوون دەبێت هەموارە تۆمارکراوەکە بە هەمان بڕ و هەژمار پێچەوانە بکاتەوە.",
      source_rate_required: "نرخی ئاڵوگۆڕ و یاسای خڕکردنەوەی پەسەندکراو پێویستن.",
      source_amount_precision: "بڕەکە بە یاسای خڕکردنەوەی پەسەندکراو تۆمار ناکرێت.",
      source_ledger_currency: "دراوی بەستنەوە لە دراوی دەفتەری گشتی جیاوازە.",
      source_draft_refresh_failed: "ڕەشنووسەکە دروست کرا، بەڵام نوێکردنەوەی ڕووداوەکان سەرکەوتوو نەبوو. دووبارە بەدوای ڕووداوەکاندا بگەڕێ تا دۆخی نوێی تۆمارەکە ببینیت.",
      source_failure: "کرداری تۆماری سەرچاوە تەواو نەبوو.",
    },
  },
  AR: {
    title: "تسوية قيود المصادر المالية", kind: "الحدث المالي", from: "من", to: "إلى", search: "بحث عن الأحداث",
    date: "تاريخ الحدث", reference: "المرجع", source: "مبلغ المصدر", journal: "القيد", status: "الحالة",
    mapping: "إصدار ربط الحسابات", postingDate: "تاريخ القيد (اختياري)", generate: "إنشاء مسودة", pending: "جارٍ التنفيذ…",
    empty: "لم يتم العثور على أحداث في هذه الفترة.", reload: "ابحث عن الأحداث وفق عوامل التصفية المحددة قبل إنشاء مسودة.", previous: "السابق", next: "التالي", reversal: "القيد العكسي",
    kinds: ["إيصال الرسوم الدراسية", "رد الرسوم الدراسية", "عكس دفعة الرسوم الدراسية", "صرف منحة جامعية", "إثبات المصروف", "دفع المصروف", "اقتناء أصل", "إهلاك أصل", "استبعاد أصل", "تقدير الرسوم الدراسية", "زيادة الرسوم الدراسية", "تخفيض الرسوم الدراسية", "انتهاء تسوية الرسوم الدراسية"],
    states: { unlinked: "غير مرتبط", draft: "مسودة", submitted: "مقدّم", posted: "مرحّل", reversed: "معكوس", mismatch: "يوجد فرق", evidence_review: "دليل الدفع التاريخي يحتاج إلى مراجعة" },
    errors: {
      source_forbidden: "ليست لديك صلاحية لهذه العملية.", source_missing: "هذا الحدث غير متاح.",
      source_invalid: "اختر حدثاً وتاريخ قيد صالحين.", source_date_range: "أدخل فترة صالحة مدتها ٣٦٦ يوماً أو أقل.",
      source_evidence_review_required: "تحقق بصورة مستقلة من دليل الدفع التاريخي في سجل المصدر قبل المحاسبة.",
      source_original_required: "رحّل القيد الأصلي للمصدر وعالج أي قيد عكسي أولاً.",
      source_asset_depreciation_required: "رحّل جميع قيود الإهلاك السابقة المطلوبة قبل المتابعة.",
      source_mapping_required: "يلزم ربط حسابات معتمد وساري لهذا الحدث والعملة.",
      source_account_unavailable: "يلزم استخدام حسابات نشطة قابلة للترحيل.",
      source_posting_date: "تاريخ القيد لا يطابق قاعدة التاريخ المعتمدة.",
      source_open_period: "يجب أن يقع تاريخ القيد ضمن فترة محاسبية مفتوحة.",
      source_expiry_mapping: "يجب أن يعكس الانتهاء التسوية المرحّلة بالمبلغ والحسابات نفسها.",
      source_rate_required: "يلزم سعر صرف وقاعدة تقريب معتمدان.",
      source_amount_precision: "لا يمكن ترحيل المبلغ بموجب قاعدة التقريب المعتمدة.",
      source_ledger_currency: "تختلف عملة الربط عن عملة دفتر الأستاذ المحددة.",
      source_draft_refresh_failed: "تم إنشاء المسودة، لكن تعذر تحديث الأحداث. ابحث عن الأحداث مرة أخرى لمعرفة حالة القيد المحدّثة.",
      source_failure: "تعذر إتمام عملية قيد المصدر.",
    },
  },
} as const;

const inputClass = "mt-1 block w-full rounded-lg border border-slate-300 p-2 text-sm";
const buttonClass = "rounded-lg border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";

export default function SourceJournalsPanel({ language, permissions }: { language: string; permissions: string[] }) {
  const t = copy[language as keyof typeof copy] ?? copy.EN;
  const available = sourceKinds.filter((kind) => canViewSourceKind(kind, permissions));
  const [kind, setKind] = useState<SourceKind | "">("");
  const [start, setStart] = useState("");
  const [end, setEnd] = useState("");
  const [journalDate, setJournalDate] = useState("");
  const [results, setResults] = useState<{ kind: SourceKind; start: string; end: string; page: number; rows: SourceJournalRow[]; hasMore: boolean }>();
  const [busy, setBusy] = useState<"read" | "write" | null>(null);
  const [error, setError] = useState("");
  const [scopeRevision, setScopeRevision] = useState(0);
  // Filter edits invalidate both displayed results and reads already in flight.
  const revision = useRef(0);
  const operation = useRef<"read" | "write" | null>(null);
  const loaded = results && results.kind === kind && results.start === start && results.end === end
    && available.includes(results.kind) ? results : undefined;
  const canGenerate = permissions.includes("accounting.create");

  function changeFilter(change: () => void) {
    // A draft submission owns its selected scope until it finishes.
    if (operation.current === "write") return;
    revision.current += 1;
    setScopeRevision(revision.current);
    change();
    setResults(undefined);
    setJournalDate("");
    setError("");
  }
  if (!available.length) return null;

  async function load(query: { kind: SourceKind; start: string; end: string }, page: number, requestedRevision: number) {
    const params = new URLSearchParams({ kind: query.kind, start: query.start, end: query.end, page: String(page) });
    const response = await fetch(`/api/accounting/source-journals?${params}`, { cache: "no-store" });
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error);
    if (requestedRevision === revision.current) setResults({ kind: query.kind, start: query.start, end: query.end, page, rows: payload.rows, hasMore: payload.has_more });
  }

  async function run(mode: "read" | "write", perform: (requestedRevision: number) => Promise<void>) {
    if (operation.current || scopeRevision !== revision.current) return;
    operation.current = mode;
    // Every read or write invalidates previous evidence, even with identical filters.
    // Advancing the revision also prevents stale event handlers from acting after a failed refresh.
    const requestedRevision = ++revision.current;
    setScopeRevision(requestedRevision);
    setResults(undefined);
    setBusy(mode);
    setError("");
    try {
      await perform(requestedRevision);
    } catch (reason) {
      if (requestedRevision === revision.current) {
        setError(reason instanceof Error ? reason.message : "source_failure");
      }
    } finally {
      operation.current = null;
      setBusy(null);
    }
  }

  function search(event: FormEvent) {
    event.preventDefault();
    if (kind && available.includes(kind)) void run("read", (requestedRevision) => load({ kind, start, end }, 1, requestedRevision));
  }

  function generate(eventId: string) {
    if (!loaded || !canGenerate || !loaded.rows.some((row) => row.event_id === eventId && row.status === "unlinked")) return;
    void run("write", async (requestedRevision) => {
      const response = await fetch("/api/accounting/source-journals", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ kind: loaded.kind, event_id: eventId, journal_date: journalDate || null }),
      });
      if (!response.ok) throw new Error((await response.json()).error);
      try {
        await load(loaded, loaded.page, requestedRevision);
      } catch {
        throw new Error("source_draft_refresh_failed");
      }
    });
  }

  return (
    <section {...workspaceLanguage(language)} className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
      <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
      <form onSubmit={search} className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4 lg:items-end">
        <label>{t.kind}
          <select required value={kind} className={inputClass} disabled={busy === "write"} onChange={(event) => changeFilter(() => setKind(event.target.value as SourceKind | ""))}>
            <option value="">{t.kind}</option>
            {available.map((value) => <option key={value} value={value}>{t.kinds[sourceKinds.indexOf(value)]}</option>)}
          </select>
        </label>
        <label>{t.from}<input required type="date" className={inputClass} value={start} disabled={busy === "write"} onChange={(event) => changeFilter(() => setStart(event.target.value))} /></label>
        <label>{t.to}<input required type="date" min={start} className={inputClass} value={end} disabled={busy === "write"} onChange={(event) => changeFilter(() => setEnd(event.target.value))} /></label>
        <button className={buttonClass} disabled={!!busy}>{busy ? t.pending : t.search}</button>
      </form>
      {error && <p role="alert" className="text-sm text-red-700">{t.errors[error as keyof typeof t.errors] ?? t.errors.source_failure}</p>}
      {!loaded && !busy && kind && start && end && <p role="status" className="text-sm text-slate-500">{t.reload}</p>}
      {loaded && (loaded.rows.length ? <>
        {canGenerate && loaded.rows.some((row) => row.status === "unlinked") &&
          <label className="inline-block">{t.postingDate}<input type="date" className={inputClass} value={journalDate} disabled={!!busy} onChange={(event) => setJournalDate(event.target.value)} /></label>}
        <div className="overflow-x-auto">
          <table className="w-full text-start text-sm">
            <thead><tr>{[t.date, t.reference, t.source, t.journal, t.mapping, t.status].map((heading) =>
              <th key={heading} scope="col" className="whitespace-nowrap p-2 text-start">{heading}</th>)}</tr></thead>
            <tbody>
              {loaded.rows.map((row) => <tr key={row.event_id} className="border-t border-slate-200">
                <td className="p-2"><time dateTime={row.event_date}>{ledgerDate(row.event_date, language)}</time></td>
                <td className="p-2"><bdi>{row.reference}</bdi></td>
                <td className="p-2"><bdi dir="ltr">{row.source_amount} {row.source_currency}</bdi></td>
                <td className="p-2">
                  {row.journal_id && <><Link className="underline" href={`/journal-entries/${row.journal_id}`}><bdi>{row.journal_number}</bdi></Link>
                    <div>{row.journal_date && <><time dateTime={row.journal_date}>{ledgerDate(row.journal_date, language)}</time>{" · "}</>}<bdi dir="ltr">{row.journal_amount} {row.journal_currency}</bdi></div></>}
                  {row.reversal_id && row.reversal_status && <Link className="block underline" href={`/journal-entries/${row.reversal_id}`}>{t.reversal} · {t.states[row.reversal_status]}</Link>}
                  {row.status === "unlinked" && canGenerate &&
                    <button type="button" disabled={!!busy} onClick={() => generate(row.event_id)} className={buttonClass}>{t.generate}</button>}
                </td>
                <td className="p-2">{row.mapping_version === null ? "—" : ledgerCount(row.mapping_version, language)}</td>
                <td className="p-2">{t.states[row.status]}</td>
              </tr>)}
            </tbody>
          </table>
        </div>
        <div className="flex gap-2">
          <button type="button" className={buttonClass} disabled={!!busy || loaded.page <= 1} onClick={() => run("read", (requestedRevision) => load(loaded, loaded.page - 1, requestedRevision))}>{t.previous}</button>
          <button type="button" className={buttonClass} disabled={!!busy || !loaded.hasMore || loaded.page >= 2001} onClick={() => run("read", (requestedRevision) => load(loaded, loaded.page + 1, requestedRevision))}>{t.next}</button>
        </div>
      </> : <p>{t.empty}</p>)}
    </section>
  );
}
