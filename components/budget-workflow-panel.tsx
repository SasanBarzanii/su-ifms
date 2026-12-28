"use client";

import BudgetRegisterPicker from "@/components/budget-register-picker";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { fetchRegistryOptions } from "@/src/lib/operational-registry";
import { useEffect, useRef, useState, type FormEvent } from "react";

type Operation = "allocate" | "revise" | "transfer" | "close";
type Allocation = { id: string; fiscal_year: number; account_code: string; account_name: string; account_name_ku: string | null; account_name_ar: string | null;
  unit_id: string | null; currency: string; allocated: string; reserved: string; committed: string; spent: string; available: string; closed: boolean };
type BudgetRequest = { id: string; action: Operation; amount: string | null; reference: string; effective_date: string;
  approval_action: string; decision: "approved" | "rejected" | null; decision_reference: string | null;
  created_by: string; policy_version: number; account_code: string; currency: string };
type BudgetEvent = { id: string; action: keyof typeof words.EN.events; event_date: string; source_type: "purchase_order" | "expense" | "payroll";
  source_id: string; amount: string; currency: string; account_code: string; policy_version: number };
type Register = { actor: string; allocations: Allocation[]; requests: BudgetRequest[]; events: BudgetEvent[];
  currency_options: string[]; units: { id: string; name: string }[] };
type DatePolicy = { effective_date: string; currency_options: string[]; allocation_scope: "account" | "account_unit"; policy_version: number };
type Account = { account_id: string; account_code: string; account_name: string };

const words = {
  EN: {
    title: "Budget Management", requestRecorded: "Budget request recorded.", decisionRecorded: "Budget decision recorded.", loadedYear: "Loaded fiscal year", reloadYear: "Load the selected fiscal year before making changes.", selectDate: "Select an effective date to load approved options.", loadingPolicy: "Loading effective policy…", year: "Fiscal year", load: "Load budget", busy: "Working…", allocation: "Budget allocation", account: "Account",
    destination: "Destination allocation ID", unit: "Organizational unit", currency: "Currency", amount: "Amount", date: "Effective date",
    reference: "Reference", action: "Operation", submit: "Submit request", requests: "Budget requests", activity: "Budget activity",
    allocated: "Allocated", reserved: "Reserved", committed: "Committed", spent: "Spent", available: "Available", closed: "Closed",
    approved: "Approved", rejected: "Rejected", awaiting: "Awaiting approval", approve: "Approve", reject: "Reject", decision: "Decision reference",
    previous: "Previous", next: "Next", empty: "No entries for this fiscal year.", policy: "Policy version",
    ops: { allocate: "New allocation", revise: "Revise allocation", transfer: "Transfer or carry forward", close: "Close allocation" },
    events: { reserve: "Reserve", commit: "Commit", release_reservation: "Release reservation", release_commitment: "Release commitment", spend: "Use commitment", spend_direct: "Use allocation", recover_spend: "Recover expense", reverse_spend: "Reverse payroll expenditure" },
    sources: { payroll: "Payroll", purchase_order: "Purchase order", expense: "Expense" },
    errors: {
      budget_forbidden: "You do not have permission for this operation.", budget_invalid: "Check the request fields.",
      budget_policy_required: "An approved, effective Budget Management policy is required.",
      budget_dimensions: "Use an eligible account, organizational unit, currency and fiscal year.",
      budget_allocation_unavailable: "The allocation is unavailable for this operation.",
      budget_transfer_unavailable: "The transfer is outside the approved currency, unit or carry-forward rules.",
      budget_close_too_early: "The fiscal year has not ended.", budget_independent_decision: "A different user with the required approval level must decide.",
      budget_request_conflict: "The request was already processed or the allocation changed. Reload the register.",
      budget_funds: "The balance or open commitments prevent this operation.", budget_failure: "The budget operation could not be completed.",
      budget_unconfirmed: "The outcome could not be confirmed. Load the selected fiscal year and verify the register before trying again.",
    },
  },
  KU: {
    title: "بەڕێوەبردنی بودجە", requestRecorded: "داواکاری بودجە تۆمار کرا.", decisionRecorded: "بڕیاری بودجە تۆمار کرا.", loadedYear: "ساڵی دارایی بارکراو", reloadYear: "پێش گۆڕانکاری ساڵی دارایی هەڵبژێردراو بار بکە.", selectDate: "بەرواری کاریگەری هەڵبژێرە بۆ بارکردنی هەڵبژاردە پەسەندکراوەکان.", loadingPolicy: "بارکردنی سیاسەتی کاریگەر…", year: "ساڵی دارایی", load: "بارکردنی بودجە", busy: "چاوەڕوان بە…", allocation: "تەرخانکراوی بودجە", account: "هەژمار",
    destination: "ناسنامەی تەرخانکراوی مەبەست", unit: "یەکەی ڕێکخراوەیی", currency: "دراو", amount: "بڕ", date: "بەرواری کاریگەری",
    reference: "بەڵگە", action: "کردار", submit: "پێشکەشکردنی داواکاری", requests: "داواکارییەکانی بودجە", activity: "چالاکییەکانی بودجە",
    allocated: "تەرخانکراو", reserved: "پاشەکەوتکراو", committed: "پابەندکراو", spent: "خەرجکراو", available: "بەردەست", closed: "داخراو",
    approved: "پەسەندکراو", rejected: "ڕەتکراوە", awaiting: "چاوەڕێی پەسەندکردن", approve: "پەسەندکردن", reject: "ڕەتکردنەوە", decision: "بەڵگەی بڕیار",
    previous: "پێشوو", next: "دواتر", empty: "هیچ تۆمارێک بۆ ئەم ساڵە داراییە نییە.", policy: "وەشانی سیاسەت",
    ops: { allocate: "تەرخانکردنی نوێ", revise: "هەموارکردنی تەرخانکراو", transfer: "گواستنەوە بۆ هەژمار یان ساڵی داهاتوو", close: "داخستنی تەرخانکراو" },
    events: { reserve: "پاشەکەوتکردن", commit: "پابەندکردن", release_reservation: "ئازادکردنی پاشەکەوت", release_commitment: "ئازادکردنی پابەندی", spend: "بەکارهێنانی پابەندی", spend_direct: "بەکارهێنانی تەرخانکراو", recover_spend: "گەڕاندنەوەی خەرجی", reverse_spend: "پێچەوانەکردنەوەی خەرجی مووچە" },
    sources: { payroll: "مووچە", purchase_order: "فەرمانی کڕین", expense: "خەرجی" },
    errors: {
      budget_forbidden: "مۆڵەتی ئەم کردارەت نییە.", budget_invalid: "خانەکانی داواکاری بپشکنە.",
      budget_policy_required: "سیاسەتێکی پەسەندکراو و کاریگەری بودجە پێویستە.",
      budget_dimensions: "هەژمار، یەکەی ڕێکخراوەیی، دراو و ساڵی دارایی گونجاو بەکاربهێنە.",
      budget_allocation_unavailable: "تەرخانکراوەکە بۆ ئەم کردارە بەردەست نییە.",
      budget_transfer_unavailable: "گواستنەوەکە لەگەڵ ڕێساکانی دراو، یەکە یان ساڵی داهاتوو ناگونجێت.",
      budget_close_too_early: "ساڵی دارایی کۆتایی نەهاتووە.", budget_independent_decision: "بەکارهێنەرێکی جیاواز بە ئاستی مۆڵەتی پێویست دەبێت بڕیار بدات.",
      budget_request_conflict: "داواکاری بڕیاری لەسەر دراوە یان تەرخانکراو گۆڕاوە. تۆمارەکە نوێ بکەوە.",
      budget_funds: "باڵانس یان پابەندییە کراوەکان ڕێگری لەم کردارە دەکەن.", budget_failure: "کرداری بودجە تەواو نەبوو.",
      budget_unconfirmed: "نەتوانرا ئەنجامەکە پشتڕاست بکرێتەوە. پێش هەوڵدانەوە ساڵی دارایی هەڵبژێردراو بار بکە و تۆمارەکە بپشکنە.",
    },
  },
  AR: {
    title: "إدارة الموازنة", requestRecorded: "تم تسجيل طلب الموازنة.", decisionRecorded: "تم تسجيل قرار الموازنة.", loadedYear: "السنة المالية المعروضة", reloadYear: "اعرض السنة المالية المحددة قبل إجراء أي تغييرات.", selectDate: "حدّد تاريخ السريان لتحميل الخيارات المعتمدة.", loadingPolicy: "جارٍ تحميل السياسة السارية…", year: "السنة المالية", load: "عرض الموازنة", busy: "جارٍ التنفيذ…", allocation: "مخصص الموازنة", account: "الحساب",
    destination: "معرّف المخصص المستلم", unit: "الوحدة التنظيمية", currency: "العملة", amount: "المبلغ", date: "تاريخ السريان",
    reference: "المرجع", action: "العملية", submit: "تقديم طلب", requests: "طلبات الموازنة", activity: "حركات الموازنة",
    allocated: "المخصص", reserved: "المحجوز", committed: "الملتزم به", spent: "المنفق", available: "المتاح", closed: "مغلق",
    approved: "معتمد", rejected: "مرفوض", awaiting: "بانتظار الاعتماد", approve: "اعتماد", reject: "رفض", decision: "مرجع القرار",
    previous: "السابق", next: "التالي", empty: "لا توجد سجلات لهذه السنة المالية.", policy: "إصدار السياسة",
    ops: { allocate: "مخصص جديد", revise: "تعديل المخصص", transfer: "مناقلة أو ترحيل للسنة التالية", close: "إقفال المخصص" },
    events: { reserve: "حجز", commit: "التزام", release_reservation: "تحرير حجز", release_commitment: "تحرير التزام", spend: "استخدام التزام", spend_direct: "استخدام المخصص", recover_spend: "استرداد مصروف", reverse_spend: "عكس إنفاق الرواتب" },
    sources: { payroll: "الرواتب", purchase_order: "أمر شراء", expense: "مصروف" },
    errors: {
      budget_forbidden: "ليست لديك صلاحية لهذه العملية.", budget_invalid: "تحقق من حقول الطلب.",
      budget_policy_required: "يلزم وجود سياسة موازنة معتمدة وسارية.",
      budget_dimensions: "استخدم حساباً ووحدة تنظيمية وعملة وسنة مالية مؤهلة.",
      budget_allocation_unavailable: "المخصص غير متاح لهذه العملية.",
      budget_transfer_unavailable: "المناقلة تخالف قواعد العملة أو الوحدة أو الترحيل المعتمدة.",
      budget_close_too_early: "لم تنته السنة المالية.", budget_independent_decision: "يجب أن يتخذ القرار مستخدم آخر بمستوى الاعتماد المطلوب.",
      budget_request_conflict: "اتُخذ قرار بشأن الطلب أو تغير المخصص. أعد تحميل السجل.",
      budget_funds: "يمنع الرصيد أو الالتزامات المفتوحة تنفيذ العملية.", budget_failure: "تعذر إتمام عملية الموازنة.",
      budget_unconfirmed: "تعذّر تأكيد نتيجة العملية. اعرض السنة المالية المحددة وتحقق من السجل قبل إعادة المحاولة.",
    },
  },
} as const;

const field = "mt-1 block w-full rounded border border-slate-300 p-2 text-sm";
const button = "rounded border border-slate-300 px-3 py-2 text-sm disabled:opacity-50";

export default function BudgetWorkflowPanel({ language, permissions }: { language: string; permissions: string[] }) {
  const t = words[language as keyof typeof words] ?? words.EN;
  const [year, setYear] = useState(String(new Date().getFullYear()));
  const [activeYear, setActiveYear] = useState("");
  const [page, setPage] = useState(1);
  const [register, setRegister] = useState<Register>();
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [effectiveDate, setEffectiveDate] = useState("");
  const [datePolicy, setDatePolicy] = useState<DatePolicy>();
  const [policyError, setPolicyError] = useState("");
  const [currency, setCurrency] = useState("");
  const [operation, setOperation] = useState<Operation>("allocate");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState<"requestRecorded" | "decisionRecorded" | null>(null);
  const currentRegister = useRef<Register | undefined>(undefined);
  const currentPolicy = useRef<DatePolicy | undefined>(undefined);
  const selectedYear = useRef(year);
  const selectedDate = useRef(effectiveDate);
  const busyRef = useRef(false);
  const usedKey = useRef<{ body: string; id: string } | null>(null);
  const canEdit = permissions.includes("budget.edit");
  const canView = permissions.includes("budget.view");
  const yearMatches = !!register && year === activeYear;
  const usablePolicy = datePolicy?.effective_date === effectiveDate ? datePolicy : undefined;
  useEffect(() => {
    if (!canView || !canEdit || !yearMatches || !effectiveDate) return;
    const controller = new AbortController();
    void (async () => {
      try {
        const response = await fetch(`/api/budget/workflow?effective_date=${encodeURIComponent(effectiveDate)}`, { cache: "no-store", signal: controller.signal });
        const data = await response.json();
        if (!response.ok) throw new Error(data?.error ?? "budget_failure");
        if (data?.effective_date !== effectiveDate || !Array.isArray(data?.currency_options) || !["account", "account_unit"].includes(data?.allocation_scope)) throw new Error("budget_failure");
        if (!controller.signal.aborted && currentRegister.current === register && selectedDate.current === effectiveDate) {
          currentPolicy.current = data;
          setDatePolicy(data);
          setPolicyError("");
        }
      } catch (reason) {
        if (!controller.signal.aborted && currentRegister.current === register && selectedDate.current === effectiveDate) {
          currentPolicy.current = undefined;
          setDatePolicy(undefined);
          setPolicyError(reason instanceof Error ? reason.message : "budget_failure");
        }
      }
    })();
    return () => controller.abort();
  }, [canView, canEdit, yearMatches, effectiveDate, register]);
  function changeDate(value: string) {
    selectedDate.current = value;
    currentPolicy.current = undefined;
    setEffectiveDate(value);
    setDatePolicy(undefined);
    setCurrency("");
    setPolicyError("");
  }
  if (!canView) return null;

  async function read(requestedYear: string, nextPage: number, loadAccounts = false) {
    // Do not keep mutable evidence available while a replacement read is
    // pending, including a same-year refresh or pagination.
    currentRegister.current = undefined;
    currentPolicy.current = undefined;
    setRegister(undefined);
    setDatePolicy(undefined);
    setCurrency("");
    setPolicyError("");
    if (requestedYear !== activeYear) changeDate("");
    const [response, accountOptions] = await Promise.all([
      fetch(`/api/budget/workflow?year=${encodeURIComponent(requestedYear)}&page=${nextPage}`, { cache: "no-store" }),
      loadAccounts && canEdit ? fetchRegistryOptions<Account>("/api/budget/accounts", "accounts") : Promise.resolve(null),
    ]);
    const data = await response.json();
    if (!response.ok || !Array.isArray(data?.allocations) || !Array.isArray(data?.requests) || !Array.isArray(data?.events) || !Array.isArray(data?.units) || data.allocations.some((row: Allocation) => row.fiscal_year !== Number(requestedYear))) throw new Error(data?.error ?? "budget_failure");
    if (requestedYear !== selectedYear.current) return;
    if (accountOptions) setAccounts(accountOptions);
    currentRegister.current = data;
    setRegister(data);
    setActiveYear(requestedYear);
    setPage(nextPage);
  }

  async function run(task: () => Promise<void>) {
    if (busyRef.current) return;
    busyRef.current = true;
    setError("");
    setSuccess(null);
    setBusy(true);
    try { await task(); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "budget_failure"); }
    finally { busyRef.current = false; setBusy(false); }
  }

  async function write(payload: Record<string, unknown>) {
    let response: Response, data;
    try {
      response = await fetch("/api/budget/workflow", {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(payload),
      });
      data = await response.json();
      if (response.status >= 500 || (response.ok && (typeof data?.id !== "string" || !UUID_REGEX.test(data.id) || (payload.action === "decide" && data.id !== payload.id)))) throw new Error("budget_unconfirmed");
    } catch {
      // Financial writes might have committed before the transport failed.
      currentRegister.current = undefined;
      setRegister(undefined);
      changeDate("");
      throw new Error("budget_unconfirmed");
    }
    if (!response.ok) throw new Error(data?.error ?? "budget_failure");
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busyRef.current || busy || !yearMatches || register !== currentRegister.current || activeYear !== selectedYear.current || !usablePolicy || usablePolicy !== currentPolicy.current || effectiveDate !== selectedDate.current || (operation === "allocate" && !usablePolicy.currency_options.includes(currency))) return;
    const form = event.currentTarget;
    const formFields = Object.fromEntries(new FormData(form).entries());
    const body = { ...formFields, action: operation, fiscal_year: Number(activeYear), unit_id: formFields.unit_id || null };
    const fingerprint = JSON.stringify(body);
    if (usedKey.current?.body !== fingerprint) usedKey.current = { body: fingerprint, id: crypto.randomUUID() };
    const requestId = usedKey.current.id;
    void run(async () => {
      await write({ ...body, request_id: requestId });
      // Acknowledge the recorded write separately from a failing refresh.
      usedKey.current = null;
      setSuccess("requestRecorded");
      form.reset();
      changeDate("");
      await read(activeYear, 1);
    });
  }

  function decide(event: FormEvent<HTMLFormElement>, id: string) {
    event.preventDefault();
    if (busyRef.current || busy || !yearMatches || register !== currentRegister.current || activeYear !== selectedYear.current || !register?.requests.some(request => request.id === id && !request.decision)) return;
    const { submitter } = event.nativeEvent as SubmitEvent;
    const decision = submitter instanceof HTMLButtonElement ? submitter.value : "";
    const reference = new FormData(event.currentTarget).get("reference");
    void run(async () => {
      await write({ action: "decide", id, decision, reference });
      setSuccess("decisionRecorded");
      await read(activeYear, page);
    });
  }

  const allocations = register?.allocations.slice(0, 50) ?? [];
  function unitName(id: string | null) { return register?.units.find((unit) => unit.id === id)?.name ?? id; }
  function accountName(row: Allocation) {
    return (language === "KU" ? row.account_name_ku : language === "AR" ? row.account_name_ar : row.account_name) ?? row.account_code;
  }

  return <section dir={language === "EN" ? "ltr" : "rtl"} className="space-y-4 rounded-xl border border-slate-200 bg-white p-4">
    <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
    <form className="flex flex-wrap items-end gap-3" onSubmit={(event) => { event.preventDefault(); void run(() => read(year, 1, true)); }}>
      <label>{t.year}<input type="number" required min="1" max="9998" className={field} disabled={busy} value={year} onChange={(event) => { selectedYear.current = event.target.value; setYear(event.target.value); }} /></label>
      <button className={button} disabled={busy}>{busy ? t.busy : t.load}</button>
    </form>
    {error && <p role="alert" className="text-sm text-red-700">{t.errors[error as keyof typeof t.errors] ?? t.errors.budget_failure}</p>}
    {success && <p role="status" className="text-sm text-green-800">{t[success]}</p>}
    {register && <>
      <p className="font-medium">{t.loadedYear}: <bdi>{activeYear}</bdi></p>
      {!yearMatches && <p role="alert" className="text-sm text-amber-800">{t.reloadYear}</p>}
      {canEdit && yearMatches && <form key={activeYear} className="grid gap-3 rounded border p-3 sm:grid-cols-2 lg:grid-cols-3" onSubmit={submit}>
        <label>{t.action}<select className={field} disabled={busy} value={operation} onChange={(event) => setOperation(event.target.value as Operation)}>
          {(Object.keys(t.ops) as Operation[]).map((key) => <option key={key} value={key}>{t.ops[key]}</option>)}
        </select></label>
        <label>{t.date}<input required type="date" name="effective_date" className={field} disabled={busy} value={effectiveDate} onChange={(event) => changeDate(event.target.value)} /></label>
        <p role="status" className="self-end text-sm">{!effectiveDate ? t.selectDate : policyError ? t.errors[policyError as keyof typeof t.errors] ?? t.errors.budget_failure : !usablePolicy ? t.loadingPolicy : `${t.policy}: ${usablePolicy.policy_version}`}</p>
        {operation === "allocate" ? <>
          <BudgetRegisterPicker key={effectiveDate + "-account"} label={t.account} language={language} name="account_id" className={field} required disabled={busy || !usablePolicy}
            options={accounts.map(account => ({id:account.account_id,label:`${account.account_code} · ${account.account_name}`}))}/>
          <label>{t.currency}<select required name="currency" className={field} value={currency} disabled={busy || !usablePolicy} onChange={(event) => setCurrency(event.target.value)}><option value="" />{(usablePolicy?.currency_options ?? []).map((currency) =>
            <option key={currency} value={currency}>{currency}</option>)}</select></label>
          <BudgetRegisterPicker key={effectiveDate + "-unit"} label={t.unit} language={language} name="unit_id" className={field}
            disabled={busy || usablePolicy?.allocation_scope !== "account_unit"} required={usablePolicy?.allocation_scope === "account_unit"}
            options={register.units.map(unit => ({id:unit.id,label:unit.name}))}/>
        </> : <label>{t.allocation}<select required name="allocation_id" className={field} disabled={busy || !usablePolicy}><option value="" />
          {allocations.filter((item) => !item.closed).map((item) =>
            <option key={item.id} value={item.id}>{item.account_code} · {item.currency} · {unitName(item.unit_id)}</option>)}</select></label>}
        {operation === "transfer" && <label>{t.destination}<input required name="destination_id" className={field} disabled={busy || !usablePolicy} dir="ltr" /></label>}
        {operation !== "close" && <label>{t.amount}<input required name="amount" inputMode="decimal" className={field} disabled={busy || !usablePolicy} dir="ltr" /></label>}
        <label>{t.reference}<input required name="reference" maxLength={200} className={field} disabled={busy} /></label>
        <button disabled={busy || !usablePolicy || (operation === "allocate" && !usablePolicy.currency_options.includes(currency))} className={`${button} self-end`}>{t.submit}</button>
      </form>}
      {allocations.length ? <div className="overflow-x-auto"><table className="w-full text-sm">
        <thead><tr>{[t.allocation,t.currency,t.allocated,t.reserved,t.committed,t.spent,t.available].map((caption) =>
          <th scope="col" key={caption} className="p-2 text-start">{caption}</th>)}</tr></thead>
        <tbody>{allocations.map((item) => <tr className="border-t" key={item.id}>
          <td className="p-2">{accountName(item)} {unitName(item.unit_id)} {item.closed && <strong>{t.closed}</strong>}<div className="select-all text-xs"><bdi>{item.id}</bdi></div></td>
          {[item.currency,item.allocated,item.reserved,item.committed,item.spent,item.available].map((value, index) =>
            <td className="whitespace-nowrap p-2" key={index}><bdi>{value}</bdi></td>)}
        </tr>)}</tbody>
      </table></div> : <p>{t.empty}</p>}
      {register.requests.length > 0 && <div className="space-y-2">
        <h4 className="font-medium">{t.requests}</h4>
        {register.requests.slice(0, 50).map((request) => <article key={request.id} className="rounded border p-3 text-sm">
          <p>{t.ops[request.action]} · <bdi>{request.account_code}</bdi> · {request.decision ? t[request.decision] : t.awaiting}</p>
          <p><bdi>{request.amount} {request.currency} · {request.effective_date} · {request.reference}</bdi> · {t.policy} {request.policy_version}</p>
          {request.decision_reference && <p>{t.decision} <bdi>{request.decision_reference}</bdi></p>}
          {yearMatches && !request.decision && request.created_by !== register.actor && permissions.includes(`budget.${request.approval_action}`) &&
            <form className="mt-2 flex flex-wrap items-end gap-2" onSubmit={(event) => decide(event, request.id)}>
              <label>{t.decision}<input name="reference" required maxLength={200} className={field} disabled={busy} /></label>
              <button className={button} disabled={busy} value="approved">{t.approve}</button>
              <button className={button} disabled={busy} value="rejected">{t.reject}</button>
            </form>}
        </article>)}
      </div>}
      {register.events.length > 0 && <div className="space-y-2">
        <h4 className="font-medium">{t.activity}</h4>
        {register.events.slice(0, 50).map((event) => <p key={event.id} className="rounded border p-2 text-sm">
          {t.events[event.action]} · <bdi>{event.account_code} · {event.event_date} · {event.amount} {event.currency}</bdi> ·
          {t.sources[event.source_type]} <bdi>{event.source_id}</bdi> · {t.policy} {event.policy_version}
        </p>)}
      </div>}
      <div className="flex gap-2">
        <button className={button} disabled={busy || !yearMatches || page === 1} onClick={() => run(() => read(activeYear, page - 1))}>{t.previous}</button>
        <button className={button} disabled={busy || !yearMatches || page >= 2001 || Math.max(register.allocations.length, register.requests.length, register.events.length) <= 50}
          onClick={() => run(() => read(activeYear, page + 1))}>{t.next}</button>
      </div>
    </>}
  </section>;
}
