"use client";
import { currentRegisterSnapshot } from "@/src/lib/workforce-register-freshness";

import { useCallback, useEffect, useRef, useState, type FormEvent, type ReactNode } from "react";
import AttendanceRegisterNav from "@/components/attendance-register-nav";
import { ActionForm, ConfigurationDraft, Disclosure, ImportDraft, RecoveryDraft, choiceFields, currencyField, payrollButton, payrollCard, payrollField, reasonField, referenceField, type ExecutePayroll, type PayrollT } from "@/components/payroll-forms";
import { isPayrollRow, payrollPermissions, records, textValue as value, type PayrollAction, type PayrollRegister, type PayrollRow } from "@/src/lib/payroll-ui-contract";
import { payrollCopy, payrollDynamicCopy, payrollLanguage, type PayrollCopyKey } from "@/src/lib/payroll-ui-copy";

const tabs = ["overview", "configuration", "periods", "processing", "payments", "reports", "history", "scope"] as const;
type Tab = typeof tabs[number];
const id = (row: PayrollRow) => value(row, "id");
const status = (row: PayrollRow) => value(row, "status");
const amountKeys = [
  ["gross", "gross_pay", "gross_amount"], ["deductions", "total_deductions", "deduction_amount", "deductions_amount"],
  ["net", "net_pay", "net_amount"], ["employer_contributions", "employer_total", "employer_amount", "total_employer_contributions"],
] as const;
const signoffStates = ["draft", "pending", "pending_approval", "submitted"];
const paymentStates = ["finalized", "payment_prepared", "payment_authorized", "payment_cancel_requested", "settled", "confirmed", "reconciled", "reversal_requested", "reversed", "payment_cancelled"];
type Options = { value: string; label: string }[];

function ErrorAlert({ children }: { children: ReactNode }) {
  return <p role="alert" className="rounded-lg bg-red-50 p-2 text-sm text-red-900">{children}</p>;
}

function Rows({ rows, headings, empty, render }: { rows: PayrollRow[]; headings: string[]; empty: string; render: (row: PayrollRow) => ReactNode[] }) {
  if (!rows.length) return <p className="text-sm text-slate-600">{empty}</p>;
  return <div className="max-w-full overflow-x-auto">
    <table className="min-w-full border-collapse text-sm"><thead className="text-slate-700"><tr>
      {headings.map((heading, index) => <th className="border-b border-slate-200 p-2 text-start font-semibold" key={index} scope="col">{heading}</th>)}
    </tr></thead><tbody>
      {rows.map((row, index) => <tr className="align-top" key={id(row) || index}>
        {render(row).map((cell, column) => <td key={column} className="max-w-md border-b border-slate-100 p-2">{cell || "—"}</td>)}
      </tr>)}
    </tbody></table>
  </div>;
}

const cells = (...content: ReactNode[]) => content;

function Item({ text }: { text: string }) { return <bdi className="break-all">{text || "—"}</bdi>; }

function OptionsSelect({ name, label, options, selection, setSelection, t, disabled }: {
  name: string; label: string; options: Options; selection: string; setSelection: (value: string) => void; t: PayrollT; disabled?: boolean;
}) {
  return <label className="block min-w-0 text-sm">{label}
    <select name={name} aria-label={label} className={payrollField} value={selection} disabled={disabled} onChange={event => setSelection(event.target.value)}>
      <option value="">{t("select")}</option>
      {options.map(option => <option key={option.value} value={option.value}>{option.label}</option>)}
    </select>
  </label>;
}

function options(rows: PayrollRow[], label: (row: PayrollRow) => string): Options {
  return rows.filter(row => id(row)).map(row => ({ value: id(row), label: label(row) || id(row) }));
}

function isCurrentRecord(row: PayrollRow, actor?: string) {
  return (value(row, "created_by", "requested_by", "submitted_by") || "#") === actor;
}

function exactTotal(strings: string[]) {
  // Totals are presentation-only and are computed from the exact decimal text returned by SQL.
  const parsed = strings.map(amount => /^(-?)([0-9]{1,24})(?:\.([0-9]{1,12}))?$/.exec(amount));
  if (parsed.some(match => !match)) return "";
  const scale = Math.max(0, ...parsed.map(match => match?.[3]?.length ?? 0));
  const sum = parsed.reduce((total, match) => {
    if (!match) return total;
    const [, sign, integer, fraction = ""] = match;
    return total + BigInt(sign + integer + fraction.padEnd(scale, "0"));
  }, BigInt(0));
  if (!scale) return sum.toString();
  const digits = (sum < BigInt(0) ? -sum : sum).toString().padStart(scale + 1, "0");
  return (sum < BigInt(0) ? "-" : "") + digits.slice(0, -scale) + "." + digits.slice(-scale);
}

export function PayrollFinance({ run, t, translate, busy, beginWrite, endWrite }: {
  run: string; t: PayrollT; translate: (key: string, fallback?: PayrollCopyKey) => string;
  busy: boolean; beginWrite: () => boolean; endWrite: () => void;
}) {
  const [loadedFinance, setLoadedFinance] = useState<{ key: string; data: PayrollRow }>();
  const [readFailed, setReadFailed] = useState<string>();
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [version, refresh] = useState(0);
  const key = JSON.stringify([run, version]);
  const currentFinance = currentRegisterSnapshot(loadedFinance, key, snapshot => snapshot.key, readFailed);
  const ready = !!currentFinance;
  const loading = !ready && readFailed !== key;
  const finance = currentFinance?.data ?? {};
  useEffect(() => {
    const controller = new AbortController();
    void fetch("/api/payroll/finance?runId=" + encodeURIComponent(run), { cache: "no-store", signal: controller.signal })
      .then(async response => {
        const payload = await response.json();
        if (!response.ok) throw new Error(payload.error);
        if (!isPayrollRow(payload.finance) || !Array.isArray(payload.finance.events) || !Array.isArray(payload.finance.budget)) {
          throw new Error("payroll_finance_failure");
        }
        if (!controller.signal.aborted) {
          setLoadedFinance({ key, data: payload.finance });
          setReadFailed(undefined);
        }
      }).catch((reason: unknown) => {
        if (!controller.signal.aborted) { setReadFailed(key); setError(reason instanceof Error ? reason.message : "payroll_failed"); }
      });
    return () => controller.abort();
  }, [run, key]);

  async function generate(event: FormEvent<HTMLFormElement>, eventId: string) {
    event.preventDefault();
    const form = event.currentTarget;
    const date = new FormData(form).get("date");
    if (!ready || finance.can_generate !== true || !records(finance.events).some(row => id(row) === eventId && !value(row, "journal_id") && value(row, "status") !== "cancelled")) return;
    if (!beginWrite()) return;
    setError(""); setNotice("");
    try {
      const response = await fetch("/api/payroll/finance", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ eventId, ...(date ? { journalDate: date } : {}) }) });
      if (!response.ok) throw new Error((await response.json()).error);
      setNotice("generationSuccess");
      refresh(previous => previous + 1);
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : "payroll_failed");
      refresh(previous => previous + 1);
    } finally { endWrite(); }
  }
  return <section className={payrollCard}>
    <h4 className="font-semibold text-[#10294b]">{t("finance")}</h4>
    {loading && <p role="status" className="text-sm">{t("loading")}</p>}
    {error && <ErrorAlert>{translate(error, "payroll_failed")}</ErrorAlert>}
    {readFailed === key && <button type="button" className={payrollButton} disabled={busy} onClick={() => {setError(""); refresh(previous => previous + 1);}}>{t("load")}</button>}
    {notice && <p role="status" className="text-sm">{translate(notice)}</p>}
    {ready && <>
    <h5 className="font-medium">{t("financeEvents")}</h5>
    <Rows rows={records(finance.events)} headings={[t("kind"), t("date"), t("amount"), t("journal"), t("status"), t("manage")]}
      empty={t("noData")} render={row => cells(translate(value(row, "kind")), <Item text={value(row, "event_date")} />,
        <Item text={[value(row, "amount"), value(row, "currency")].filter(Boolean).join(" ")} />,
        <Item text={value(row, "journal_id")} />, translate(value(row, "status", "journal_status")),
        finance.can_generate === true && !value(row, "journal_id") && value(row, "status") !== "cancelled" && <form className="min-w-44 space-y-2" onSubmit={event => void generate(event, id(row))}>
          <label className="block">{t("date")}<input type="date" className={payrollField} name="date" dir="ltr" /></label>
          <button className={payrollButton} disabled={busy || !ready}>{t("generateJournal")}</button>
        </form>)} />
    <h5 className="font-medium">{t("budgetEntries")}</h5>
    <Rows rows={records(finance.budget)} headings={[t("account"), t("allocation"), t("amount"), t("reference")]} empty={t("noData")}
      render={row => cells(<Item text={value(row, "account_id")} />, <Item text={value(row, "allocation_id")} />,
        <Item text={[value(row, "amount"), value(row, "currency")].filter(Boolean).join(" ")} />,
        <Item text={value(row, "reversal_id", "release_id", "spend_id", "commitment_id", "reserve_id")} />)} />
    </>}
  </section>;
}

function PayrollHistoryPage({unit,period,lang}:{unit:string;period:string;lang:"EN"|"KU"|"AR"}){
  const t: PayrollT=key=>payrollCopy(lang,key);
  const [page,setPage]=useState(1);
  const [loaded,setLoaded]=useState<{page:number;rows:PayrollRow[];more:boolean;error?:string}>();
  useEffect(()=>{
    const controller=new AbortController();
    const query=new URLSearchParams({unit,period,page:String(page)});
    void fetch("/api/payroll/history?"+query,{cache:"no-store",signal:controller.signal})
      .then(async response=>{const data=await response.json();if(!response.ok)throw new Error(data.error);return data;})
      .then(data=>{if(!controller.signal.aborted)setLoaded({page,rows:records(data.rows),more:data.has_more===true});})
      .catch(reason=>{if(!controller.signal.aborted)setLoaded({page,rows:[],more:false,error:reason instanceof Error?reason.message:"payroll_failed"});});
    return()=>controller.abort();
  },[page,period,unit]);
  const shown=loaded?.page===page?loaded:undefined;
  if(!shown)return <p role="status">{t("loading")}</p>;
  if(shown.error)return <ErrorAlert>{payrollDynamicCopy(lang,shown.error,"payroll_failed")}</ErrorAlert>;
  return <>
    <Rows rows={shown.rows} headings={[t("date"),t("action"),t("actor"),t("reference"),t("reason")]} empty={t("noData")}
      render={row=>cells(<Item text={value(row,"created_at")}/>,value(row,"action")==="export_print"?t("printPayslip"):value(row,"action")==="export_csv"?(lang==="KU"?"دەرهێنانی CSV":lang==="AR"?"تصدير CSV":"Export CSV"):payrollDynamicCopy(lang,value(row,"action")),
        <Item text={value(row,"actor")}/>,<Item text={value(row,"reference")}/>,<Item text={value(row,"reason")}/>)} />
    <AttendanceRegisterNav page={page} more={shown.more} onPage={setPage} language={lang}/>
  </>;
}

export default function PayrollPanel({ language, permissions }: { language: string; permissions: string[] }) {
  const lang = payrollLanguage(language);
  const t: PayrollT = key => payrollCopy(lang, key);
  const translate = (key: string, fallback?: PayrollCopyKey) => payrollDynamicCopy(lang, key, fallback);
  const [active, setActive] = useState<Tab>("overview");
  const [unit, setUnit] = useState("");
  const [period, setPeriod] = useState("");
  const [run, setRun] = useState("");
  const [refreshNo, refresh] = useState(0);
  const [loaded, setLoaded] = useState<{ key: string; data: PayrollRegister }>({ key: "#", data: {} });
  const [directory, setDirectory] = useState<PayrollRegister>({});
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  const [readError, setReadError] = useState<{ key: string; error: string }>();
  const currentKey = unit + ":" + period + ":" + refreshNo;
  const current = currentRegisterSnapshot(loaded, currentKey, snapshot => snapshot.key, readError?.key);
  const ready = !!current;
  const loading = !ready && readError?.key !== currentKey;
  const data = current?.data ?? {};
  const writeLock = useRef(false);
  const attempted = useRef(new Map<string, string>());
  const access = (permission: string) => permissions.includes("payroll." + permission);
  const hasView = permissions.includes("payroll.view");
  const query = useCallback((selectedUnit: string, selectedPeriod: string) => {
    const query = new URLSearchParams();
    if (selectedUnit) query.set("unit", selectedUnit);
    if (selectedPeriod) query.set("period", selectedPeriod);
    return query;
  }, []);

  useEffect(() => {
    if (!hasView) return;
    const controller = new AbortController();
    void fetch("/api/payroll?" + query(unit, period), { cache: "no-store", signal: controller.signal })
      .then(async response => {
        const payload = await response.json();
        if (!response.ok) throw new Error(payload.error);
        if (controller.signal.aborted) return;
        setLoaded({ key: currentKey, data: payload });
        setReadError(undefined);
        if (!unit || Array.isArray(payload.units)) setDirectory(previous => ({ ...previous,
          units: payload.units ?? previous.units, scope_admin_units: payload.scope_admin_units ?? previous.scope_admin_units }));
      }).catch((reason: unknown) => {
        if (!controller.signal.aborted) setReadError({ key: currentKey, error: reason instanceof Error ? reason.message : "payroll_failed" });
      });
    return () => controller.abort();
  }, [currentKey, hasView, query, unit, period]);

  function beginWrite() {
    if (writeLock.current) return false;
    writeLock.current = true;
    setBusy(true);
    return true;
  }

  function endWrite() {
    writeLock.current = false;
    setBusy(false);
  }

  const execute: ExecutePayroll = async (action, payload) => {
    if (!ready || !unit || !access(payrollPermissions[action])) return false;
    if (!beginWrite()) return false;
    setError(""); setNotice("");
    const key = JSON.stringify([unit, action, payload]);
    let requestId = attempted.current.get(key);
    if (!requestId) {
      requestId = crypto.randomUUID();
      if (attempted.current.size >= 20) attempted.current.delete(attempted.current.keys().next().value ?? "");
      attempted.current.set(key, requestId);
    }
    try {
      const response = await fetch("/api/payroll", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ org_unit_id: unit, action, payload: { ...payload, request_id: requestId } }) });
      if (!response.ok) throw new Error((await response.json()).error);
      attempted.current.delete(key);
      setNotice("success");
      refresh(value => value + 1);
      return true;
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : "payroll_failed");
      return false;
    } finally {
      endWrite();
    }
  };

  if (!hasView) return null;
  const units = records(directory.units).filter(row => row.can_read !== false);
  const scopeUnits = [...records(directory.units).filter(row => row.can_read === false), ...records(directory.scope_admin_units)];
  const offeredUnits = active === "scope" ? [...new Map([...units, ...scopeUnits].map(row => [id(row), row])).values()] : units;
  const periodRows = records(data.periods);
  const runRows = records(data.runs);
  const selectedRun = runRows.find(row => id(row) === run);
  const selectedPeriod = periodRows.find(row => id(row) === period);
  const employeeRows = records(data.employees);
  const employeeMap = new Map(employeeRows.map(row => [id(row), row]));
  const employee = (employeeId: string) => {
    const row = employeeMap.get(employeeId);
    return row ? [value(row, "name", "employee_name"), value(row, "employee_number")].filter(Boolean).join(" · ") : employeeId;
  };
  const employeeOptions = options(employeeRows, row => employee(id(row)));
  const scales = records(data.scales);
  const scaleOptions = options(scales.filter(row => status(row) === "approved"), row => [value(row, "name"), value(row, "grade"), value(row, "currency_code")].filter(Boolean).join(" · "));
  const policies = records(data.policies);
  const currencyOptions = records(data.currencies).map(row => ({ value: value(row, "code"), label: [value(row, "code"), value(row, "name")].filter(Boolean).join(" · ") })).filter(row => row.value);
  const componentOptions: Options = [];
  const uniqueCodes = new Map<string, string>();
  for (const policy of policies.filter(row => status(row) === "approved")) {
    const configuration = isPayrollRow(policy.configuration) ? policy.configuration : {};
    for (const component of records(configuration.components)) uniqueCodes.set(value(component, "code"), value(component, "label", "code"));
  }
  for (const [code, label] of uniqueCodes) if (code) componentOptions.push({ value: code, label: label + " · " + code });
  const runOption = (row: PayrollRow) => [translate(value(row, "kind")), value(row, "currency_code", "currency"), translate(status(row)), value(row, "created_at").slice(0, 10)].filter(Boolean).join(" · ");
  const runActions = (names: PayrollAction[], fixed: PayrollRow, row?: PayrollRow) =>
    <div className="space-y-2">
      {names.filter(action => access(payrollPermissions[action]) && (!row || !isCurrentRecord(row, data.actor) || (!action.startsWith("approve") && action !== "return_run")))
        .filter(action => action !== "return_run" || status(row ?? {}) !== "approved" || value(row, "approved_by") !== data.actor).map(action =>
        <ActionForm key={JSON.stringify([action, fixed])} t={t} execute={execute} action={action} fixed={fixed} busy={busy || loading} fields={
          ["reject_run", "return_run", "void_input", "request_reversal", "request_cancel_payment", "close_period", "reopen_period", "revoke_scope_grant"].includes(action) ? [reasonField]
              : ["prepare_payment", "confirm_settlement", "reconcile_run", "reverse_run", "cancel_payment"].includes(action) ? [referenceField] : []} />)}
    </div>;
  const actionForDraft = (row: PayrollRow, action: PayrollAction, fk: string) =>
    signoffStates.includes(status(row)) && runActions([action], { [fk]: id(row) }, row);
  const recoveries = records(data.recovery_plans);
  const results = records(data.results).filter(row => value(row, "run_id") === run);
  const inputs = records(data.inputs).filter(row => value(row, "run_id") === run);
  const exceptions = records(data.exceptions ?? selectedRun?.exceptions).filter(row => !value(row, "run_id") || value(row, "run_id") === run);
  const payments = records(data.payments).filter(row => !value(row, "run_id") || value(row, "run_id") === run);
  const runStatus = selectedRun && status(selectedRun);
  const processActions: Record<string, PayrollAction[]> = {
    draft: ["calculate_run"], calculated: ["calculate_run", "submit_run"], returned: ["calculate_run"], rejected: ["calculate_run"],
    submitted: ["approve_run", "return_run", "reject_run"], approved: ["finalize_run", "return_run"],
  };
  const paymentStatus = payments[0] ? status(payments[0]) : "";
  const cancellationPending = !!value(selectedRun, "cancellation_requested_by");
  const reversalPending = !!value(selectedRun, "reversal_requested_by");
  const paymentActions: PayrollAction[] = runStatus === "reversal_requested" || reversalPending && ["settled", "reconciled"].includes(runStatus ?? "") ? ["reverse_run"]
    : cancellationPending && ["finalized", "payment_prepared", "payment_authorized"].includes(runStatus ?? "") ? ["cancel_payment"]
    : runStatus === "reconciled" ? ["request_reversal"]
    : runStatus === "settled" || runStatus === "confirmed" || paymentStatus === "settled" || paymentStatus === "confirmed" ? ["reconcile_run", "request_reversal"]
    : paymentStatus === "cancel_requested" || runStatus === "payment_cancel_requested" ? ["cancel_payment"]
    : paymentStatus === "authorized" || runStatus === "payment_authorized" ? ["confirm_settlement", "request_cancel_payment"]
    : paymentStatus === "prepared" || runStatus === "payment_prepared" ? ["authorize_payment", "request_cancel_payment"]
    : runStatus === "finalized" ? ["prepare_payment", "request_cancel_payment"] : [];
  const exportHref = (format: "csv" | "print", employeeId?: string) => {
    const params = query(unit, period);
    params.set("format", format); params.set("run", run); params.set("lang", lang);
    if (employeeId) params.set("employee", employeeId);
    return "/api/payroll/export?" + params.toString();
  };
  const canExport = access("export") && !!runStatus && paymentStates.includes(runStatus);
  const displayPeriod = selectedPeriod && (value(selectedPeriod, "name") || value(selectedPeriod, "starts_on"));
  const pickTab = (tab: Tab) => {
    if (writeLock.current) return;
    if (tab !== "scope" && unit && !units.some(row => id(row) === unit)) { setUnit(""); setPeriod(""); setRun(""); refresh(value => value + 1); }
    setActive(tab); setError(""); setNotice("");
  };
  const empty = t("noData");
  const postedTable = (rows: PayrollRow[], first: (row: PayrollRow) => ReactNode, action: PayrollAction, key: string) =>
    <Rows rows={rows} headings={[t("label"), t("currency"), t("from"), t("to"), t("status"), t("manage")]} empty={empty}
      render={row => cells(first(row), <Item text={value(row, "currency_code", "currency")} />,
        <Item text={value(row, "effective_from")} />, <Item text={value(row, "effective_to")} />, translate(status(row)), actionForDraft(row, action, key))} />;

  return <section dir={lang === "EN" ? "ltr" : "rtl"} lang={lang === "EN" ? "en" : lang === "KU" ? "ckb" : "ar"}
    className="min-w-0 space-y-4 rounded-2xl border border-slate-200 bg-slate-50 p-3 sm:p-4" aria-label={t("payroll")}>
    <header className="space-y-1">
      <h3 className="text-xl font-bold text-[#10294b]">{t("payroll")}</h3>
      <p className="text-sm text-slate-700">{t("intro")}</p>
    </header>
    <nav className="flex flex-wrap gap-2" aria-label={t("payroll")}>
      {tabs.filter(tab => tab !== "scope" || access("scope_admin")).map(tab => <button key={tab} type="button"
        className={payrollButton + (tab === active ? " !border-[#10294b] !bg-[#10294b] !text-white" : "")}
        aria-pressed={active === tab} onClick={() => pickTab(tab)} disabled={busy}>{t(tab)}</button>)}
    </nav>
    <fieldset className="grid min-w-0 gap-2 sm:grid-cols-3" disabled={busy}>
      <OptionsSelect name="payroll-unit" label={t("unit")} options={options(offeredUnits, row => value(row, "name", "code"))} selection={unit}
        setSelection={selected => { if (writeLock.current) return; setUnit(selected); setPeriod(""); setRun(""); setError(""); setNotice(""); refresh(value => value + 1); }} t={t} />
      {unit && active !== "scope" && <OptionsSelect name="payroll-period" label={t("period")}
        options={options(periodRows, row => [value(row, "name"), value(row, "starts_on"), value(row, "ends_on")].filter(Boolean).join(" · "))}
        selection={period} setSelection={selected => { if (writeLock.current) return; setPeriod(selected); setRun(""); setError(""); setNotice(""); refresh(value => value + 1); }} t={t} />}
      <button className={payrollButton + " self-end justify-self-start"} type="button" disabled={loading}
        onClick={() => { if (writeLock.current) return; setError(""); setNotice(""); refresh(current => current + 1); }}>{t("load")}</button>
    </fieldset>
    {loading && <p role="status" className="text-sm">{t("loading")}</p>}
    {readError?.key === currentKey && <ErrorAlert>{translate(readError.error, "payroll_failed")}</ErrorAlert>}
    {error && <ErrorAlert>{translate(error, "payroll_failed")}</ErrorAlert>}
    {notice && <p role="status" className="rounded bg-emerald-50 p-2 text-sm text-emerald-900">{translate(notice)}</p>}
    {!unit && !loading && !readError && <p>{t(offeredUnits.length ? "chooseUnit" : "noUnits")}</p>}

    {unit && ready && <>
      {active === "overview" && <div className="grid min-w-0 gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {([["employee", employeeRows.length], ["policyVersions", policies.length], ["periods", periodRows.length], ["processing", runRows.length]] as const)
          .map(([heading, count]) => <div key={heading} className={payrollCard}><h4>{t(heading)}</h4><p className="text-2xl font-bold text-[#10294b]">{count}</p></div>)}
        <p className="text-sm text-slate-700 sm:col-span-2">{t("attendanceNote")}</p>
      </div>}
      {active === "configuration" && <>
        <section className={payrollCard}><h4 className="font-semibold">{t("policyVersions")}</h4>
          {postedTable(policies, row => <div className="space-y-1"><Item text={value(row, "version", "id")} />
            {isPayrollRow(row.configuration) && <details><summary className="cursor-pointer">{t("breakdown")}</summary><pre className="max-w-72 overflow-auto text-xs" dir="ltr">
              {JSON.stringify(row.configuration, null, 2)}</pre></details>}</div>, "approve_policy", "policy_id")}
          {access("configure") && <>
            <ConfigurationDraft t={t} kind="draft_policy" execute={execute} employees={employeeOptions} scales={scaleOptions} currencies={currencyOptions} policyComponents={componentOptions}
              busy={busy || loading} invalid={() => setError("payroll_invalid")} />
            <ImportDraft t={t} kind="draft_policy" execute={execute} busy={busy || loading} invalid={() => setError("payroll_invalid")} />
          </>}
        </section>
        <section className={payrollCard}><h4 className="font-semibold">{t("scales")}</h4>
          {postedTable(scales, row => <Item text={[value(row, "name"), value(row, "grade"), value(row, "rank"), value(row, "step")].filter(Boolean).join(" · ")} />, "approve_scale", "scale_id")}
          {access("configure") && <ConfigurationDraft t={t} kind="draft_scale" execute={execute} employees={employeeOptions} scales={scaleOptions} currencies={currencyOptions} policyComponents={componentOptions}
            busy={busy || loading} invalid={() => setError("payroll_invalid")} />}
        </section>
        <section className={payrollCard}><h4 className="font-semibold">{t("compensation")}</h4>
          {postedTable(records(data.compensation), row => <div><Item text={employee(value(row, "employee_id"))} />
            <p className="text-xs"><Item text={[value(row, "grade"), value(row, "rank"), value(row, "step")].filter(Boolean).join(" · ")} /></p>
            {!!records(row.components).length && <details><summary className="cursor-pointer">{t("breakdown")}</summary><ul>{records(row.components).map((line, index) =>
              <li key={index}><Item text={value(line, "code", "component_code") + " · " + value(line, "amount")} /></li>)}</ul></details>}
          </div>, "approve_compensation", "compensation_id")}
          {access("configure") && <>
            <ConfigurationDraft t={t} kind="draft_compensation" execute={execute} employees={employeeOptions} scales={scaleOptions} currencies={currencyOptions} policyComponents={componentOptions}
              busy={busy || loading} invalid={() => setError("payroll_invalid")} />
            <ImportDraft t={t} kind="draft_compensation" execute={execute} busy={busy || loading} invalid={() => setError("payroll_invalid")} />
          </>}
        </section>
        <section className={payrollCard}><h4 className="font-semibold">{t("recoveryPlans")}</h4>
          <Rows rows={recoveries} headings={[t("employee"), t("kind"), t("principal"), t("installments"), t("status"), t("manage")]} empty={empty}
            render={row => cells(<Item text={employee(value(row, "employee_id"))} />, translate(value(row, "kind")),
              <Item text={[value(row, "principal"), value(row, "currency_code")].filter(Boolean).join(" ")} />,
              <ul className="space-y-1">{records(row.installments).map((item, index) => <li key={id(item) || index}>
                <Item text={[value(item, "due_on"), value(item, "amount")].filter(Boolean).join(" · ")} /></li>)}</ul>,
              translate(status(row)), actionForDraft(row, "approve_recovery_plan", "recovery_plan_id"))} />
          {access("configure") && <RecoveryDraft t={t} execute={execute} employees={employeeOptions} currencies={currencyOptions}
            components={componentOptions} busy={busy || loading} />}
        </section>
      </>}
      {active === "periods" && <section className={payrollCard}>
        <h4 className="font-semibold">{t("periods")}</h4>
        <Rows rows={periodRows} headings={[t("label"), t("start"), t("end"), t("status"), t("manage")]} empty={empty}
          render={row => cells(<Item text={value(row, "name")} />, <Item text={value(row, "starts_on")} />, <Item text={value(row, "ends_on")} />, translate(status(row)),
            runActions(status(row) === "closed" ? ["reopen_period"] : status(row) === "open" ? ["close_period"] : [], { period_id: id(row) }))} />
        {access("prepare") && <Disclosure title={t("open_period")}><ActionForm t={t} execute={execute} busy={busy || loading} action="open_period"
          fields={[{ name: "name", label: "label" }, { name: "starts_on", label: "start", type: "date" }, { name: "ends_on", label: "end", type: "date" }]} /></Disclosure>}
      </section>}
      {["processing", "payments", "reports"].includes(active) && <>
        {!period && <p>{t("choosePeriod")}</p>}
        {period && <section className={payrollCard}>
          <OptionsSelect name="payroll-run" label={t("run")} options={options(runRows, runOption)} selection={run} disabled={busy}
            setSelection={selected => { if (writeLock.current) return; setRun(selected); setError(""); setNotice(""); }} t={t} />
          {displayPeriod && <p className="text-sm text-slate-700"><Item text={displayPeriod} /></p>}
          {active === "processing" && selectedPeriod && status(selectedPeriod) === "open" && access("prepare") &&
            <Disclosure title={t("create_run")}><ActionForm t={t} execute={execute} busy={busy || loading} action="create_run" fixed={{ period_id: period }}
              fields={[{ ...currencyField, options: currencyOptions }, { name: "kind", label: "kind", options: choiceFields(t, ["regular", "supplementary", "correction", "final"]) },
                { name: "replaces_run_id", label: "replaces", options: options(runRows.filter(row => ["reversed", "payment_cancelled"].includes(status(row))), runOption), required: false }]} /></Disclosure>}
          {!run && <p className="text-sm">{t("chooseRun")}</p>}
        </section>}
      </>}
      {active === "processing" && selectedRun && <>
        <section key={`processing:${run}`} className={payrollCard}>
          <h4 className="font-semibold">{t("review")}</h4>
          <p className="text-sm">{translate(status(selectedRun))} · <Item text={id(selectedRun)} /></p>
          {runActions(processActions[status(selectedRun)] ?? [], { run_id: run }, selectedRun)}
          <h5 className="font-medium">{t("exceptions")}</h5>
          <Rows rows={exceptions} headings={[t("employee"), t("reason")]} empty={empty}
            render={row => cells(<Item text={employee(value(row, "employee_id"))} />, translate(value(row, "code", "reason"), "payroll_invalid"))} />
          <h5 className="font-medium">{t("input")}</h5>
          <Rows rows={inputs} headings={[t("employee"), t("code"), t("amount"), t("quantity"), t("status"), t("manage")]} empty={empty}
            render={row => cells(<Item text={employee(value(row, "employee_id"))} />, <Item text={value(row, "component_code")} />,
              <Item text={value(row, "amount")} />, <Item text={value(row, "quantity")} />, translate(status(row)),
              ["draft", "calculated", "rejected"].includes(status(selectedRun)) && status(row) !== "voided" && runActions(signoffStates.includes(status(row)) ? ["approve_input", "void_input"] : ["void_input"], { run_id: run, input_id: id(row) }, row))} />
          {["draft", "calculated", "returned", "rejected"].includes(status(selectedRun)) && access("prepare") && <>
            <Disclosure title={t("add_input")}><ActionForm t={t} execute={execute} busy={busy || loading} action="add_input" fixed={{ run_id: run }}
              fields={[{ name: "employee_id", label: "employee", options: employeeOptions }, { name: "component_code", label: "code", options: componentOptions.length ? componentOptions : undefined },
                { name: "quantity", label: "quantity", required: false }, { name: "amount", label: "amount", required: false },
                { name: "effective_on", label: "date", type: "date" }, referenceField,
                { name: "historical_period_id", label: "historicalPeriod", required: false,
                  options: options(periodRows.filter(row => value(row, "ends_on") < value(selectedPeriod, "starts_on")), row => value(row, "name")) }]} /></Disclosure>
            <Disclosure title={t("attach_recovery_installment")}><ActionForm t={t} execute={execute} busy={busy || loading}
              action="attach_recovery_installment" fixed={{ run_id: run }} fields={[
                { name: "installment_id", label: "installment", options: recoveries.filter(row => status(row) === "approved"
                  && value(row, "currency_code") === value(selectedRun, "currency_code")).flatMap(plan =>
                    options(records(plan.installments).filter(line => value(line, "due_on") <= value(selectedPeriod, "ends_on") && value(line, "status") === "scheduled"), line =>
                        [employee(value(plan, "employee_id")), value(line, "due_on"), value(line, "amount")].filter(Boolean).join(" · "))) },
              ]} /></Disclosure>
            <Disclosure title={t("attach_attendance")}><p className="text-sm text-slate-700">{t("attendanceNote")}</p>
              <ActionForm t={t} execute={execute} busy={busy || loading} action="attach_attendance" fixed={{ run_id: run }}
                fields={[{ name: "batch_id", label: "attendanceBatch", options: options(records(data.attendance_batches).filter(row => status(row) !== "rejected"), row => [value(row, "reference", "batch_reference"),
                  value(row, "period_start", "starts_on"), value(row, "period_end", "ends_on")].filter(Boolean).join(" · ")) }]} />
              {records(data.attendance_links).filter(row => value(row, "run_id") === run).map(row => {
                const batch = value(row, "batch_id");
                const display = records(data.attendance_batches).find(item => id(item) === batch);
                return <div key={batch} className="space-y-1"><Item text={value(display, "reference") || batch} />
                  <ActionForm t={t} execute={execute} busy={busy || loading} action="detach_attendance" fixed={{ run_id: run, batch_id: batch }} /></div>;
              })}
            </Disclosure>
          </>}
        </section>
      </>}
      {active === "payments" && selectedRun && <>
        <section key={`payments:${run}`} className={payrollCard}><h4 className="font-semibold">{t("payments")}</h4>
          {exceptions.filter(row => value(row, "code").startsWith("payroll_attendance_")).map((row, index) =>
            <p key={index} role="alert" className="text-sm text-amber-900">{translate(value(row, "code"))} <Item text={employee(value(row, "employee_id"))} /></p>)}
          {runActions(paymentActions, { run_id: run })}
          <Rows rows={payments} headings={[t("reference"), t("date"), t("status"), t("amount")]} empty={empty}
            render={row => cells(<Item text={value(row, "settlement_reference", "preparation_reference", "reference", "payment_reference")} />,
              <Item text={value(row, "settled_at", "authorized_at", "prepared_at", "created_at")} />, translate(status(row) || runStatus || ""),
              <Item text={value(row, "amount", "total", "net_amount") || exactTotal(results.map(result => value(result, "net_pay")))} />)} />
        </section>
        {(permissions.includes("accounting.view") || permissions.includes("budget.view")) &&
          <PayrollFinance key={run} run={run} t={t} translate={translate} busy={busy} beginWrite={beginWrite} endWrite={endWrite} />}
      </>}
      {["processing", "reports"].includes(active) && selectedRun && <section key={`register:${run}`} className={payrollCard}>
        <h4 className="font-semibold">{t("register")}</h4>
        {active === "reports" && canExport && <a className={payrollButton} href={exportHref("csv")}>{t("reportsExport")}</a>}
        <Rows rows={results} headings={[t("employee"), t("currency"), t("gross"), t("deductions"), t("net"), t("employer"), t("breakdown")]}
          empty={empty} render={row => cells(<Item text={value(row, "employee_name") || employee(value(row, "employee_id"))} />,
            <Item text={value(row, "currency_code", "currency") || value(selectedRun, "currency_code", "currency")} />,
            ...amountKeys.map(keys => <Item key={keys[0]} text={value(row, ...keys)} />),
            <details className="min-w-44"><summary className="cursor-pointer">{t("breakdown")}</summary>
              <ul className="space-y-1">{records(row.components ?? row.breakdown ?? row.lines ?? row.component_breakdown).map((line, index) =>
                <li key={id(line) || index}><Item text={[value(line, "label", "code", "component_code"), value(line, "amount")].filter(Boolean).join(" · ")} /></li>)}</ul>
              {active === "reports" && canExport && <a className={payrollButton} href={exportHref("print", value(row, "employee_id"))} target="_blank" rel="noreferrer">{t("printPayslip")}</a>}
            </details>)} />
        {active === "reports" && !!results.length && <section className={payrollCard}>
          <h5 className="font-medium">{t("summary")}</h5>
          <Rows headings={[t("currency"), t("gross"), t("deductions"), t("net"), t("employer")]} empty={empty}
            rows={[...new Set(results.map(row => value(row, "currency_code", "currency") || value(selectedRun, "currency_code", "currency")))].map(currency => ({ id: currency }))}
            render={row => cells(<Item text={id(row)} />, ...amountKeys.map(keys => <Item key={keys[0]} text={exactTotal(results.filter(result =>
              (value(result, "currency_code", "currency") || value(selectedRun, "currency_code", "currency")) === id(row)).map(result => value(result, ...keys)))} />))} />
        </section>}
      </section>}
      {active === "history" && <section className={payrollCard}>
        <h4 className="font-semibold">{t("history")}</h4>
        {unit&&period?<PayrollHistoryPage key={currentKey} unit={unit} period={period} lang={lang}/>:<p>{empty}</p>}
      </section>}
      {active === "scope" && access("scope_admin") && <section className={payrollCard}>
        <h4 className="font-semibold">{t("scope")}</h4>
        <Rows rows={records(data.scope_grants)} headings={[t("user"), t("status"), t("manage")]} empty={empty}
          render={row => cells(<Item text={value(row, "user_id")} />, translate(status(row)),
            runActions(signoffStates.includes(status(row)) ? ["approve_scope_grant"] : status(row) === "approved" ? ["revoke_scope_grant"] : [],
              { grant_id: id(row) }, row))} />
        <Rows rows={records(data.unit_mappings)} headings={[t("hrUnit"), t("status"), t("manage")]} empty={empty}
          render={row => cells(<Item text={value(row, "hr_unit_id")} />, translate(status(row) || (value(row, "approved_by") ? "approved" : "draft")), !value(row, "approved_by") && runActions(["approve_unit_mapping"], { mapping_id: id(row) }, row))} />
        <Disclosure title={t("request_scope_grant")}><ActionForm t={t} execute={execute} action="request_scope_grant" busy={busy || loading}
          fields={[{ name: "user_id", label: "user" }]} /></Disclosure>
        <Disclosure title={t("request_unit_mapping")}><ActionForm t={t} execute={execute} action="request_unit_mapping" busy={busy || loading}
          fields={[{ name: "hr_unit_id", label: "hrUnit", options: options(records(data.hr_units), row => [value(row, "name"), value(row, "code")].filter(Boolean).join(" · ")) }]} /></Disclosure>
      </section>}
    </>}
  </section>;
}
