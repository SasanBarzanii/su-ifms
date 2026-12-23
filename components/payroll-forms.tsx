"use client";

import { useState, type FormEvent, type ReactNode } from "react";
import { isPayrollRow, type PayrollAction, type PayrollRow } from "@/src/lib/payroll-ui-contract";
import type { PayrollCopyKey } from "@/src/lib/payroll-ui-copy";

export type PayrollT = (key: PayrollCopyKey) => string;
export type ExecutePayroll = (action: PayrollAction, payload: PayrollRow) => Promise<boolean>;
export const payrollField = "mt-1 min-h-10 w-full rounded-lg border border-slate-300 bg-white px-2 py-1.5 text-sm";
export const payrollButton = "inline-flex min-h-10 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm font-medium hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-50";
export const payrollCard = "min-w-0 space-y-3 rounded-xl border border-slate-200 bg-white p-3 sm:p-4";
type Choice = { value: string; label: string };
type Field = { name: string; label: PayrollCopyKey; type?: "text" | "date" | "number"; options?: Choice[]; required?: boolean; wide?: boolean };

export function FieldInput({ field, t }: { field: Field; t: PayrollT }) {
  return <label className={field.wide ? "sm:col-span-2" : undefined}>
    <span className="text-sm text-slate-800">{t(field.label)}</span>
    {field.options ? <select name={field.name} className={payrollField} required={field.required !== false}>
      <option value="">{t("select")}</option>
      {field.options.map(option => <option key={option.value} value={option.value}>{option.label}</option>)}
    </select> : <input name={field.name} className={payrollField} type={field.type ?? "text"}
      dir={field.type === "date" || field.type === "number" || ["currency_code", "amount", "quantity", "rate"].includes(field.name) ? "ltr" : undefined}
      required={field.required !== false} maxLength={field.name === "reason" ? 1000 : 250}
      inputMode={["amount", "quantity", "rate"].includes(field.name) ? "decimal" : undefined}
      autoCapitalize={field.name === "currency_code" ? "characters" : undefined}
      min={field.name === "rounding_scale" ? 0 : undefined} max={field.name === "rounding_scale" ? 8 : undefined} />}
  </label>;
}

export function valuesOf(form: HTMLFormElement) {
  const values: PayrollRow = {};
  for (const [key, value] of new FormData(form)) if (typeof value === "string" && value.trim() !== "") {
    values[key] = key === "currency_code" ? value.trim().toUpperCase() : value.trim();
  }
  return values;
}

export function ActionForm({ t, execute, action, fixed, fields = [], busy, title }: {
  t: PayrollT; execute: ExecutePayroll; action: PayrollAction; fixed?: PayrollRow; fields?: Field[]; busy: boolean; title?: PayrollCopyKey;
}) {
  return <form className={fields.length ? "grid min-w-0 gap-2 sm:grid-cols-2" : "inline-flex"}
    onSubmit={async (event) => {
      event.preventDefault();
      const form = event.currentTarget;
      if (await execute(action, { ...valuesOf(form), ...fixed })) form.reset();
    }}>
    {fields.map(field => <FieldInput key={field.name} field={field} t={t} />)}
    <div className={fields.length ? "sm:col-span-2" : undefined}>
      <button className={payrollButton} disabled={busy}>{t(title ?? action)}</button>
    </div>
  </form>;
}

export function Disclosure({ title, children }: { title: string; children: ReactNode }) {
  return <details className={payrollCard}><summary className="cursor-pointer font-medium text-[#10294b]">{title}</summary>{children}</details>;
}

export const currencyField: Field = { name: "currency_code", label: "currency" };
const effectiveFields: Field[] = [{ name: "effective_from", label: "from", type: "date" }, { name: "effective_to", label: "to", type: "date", required: false }];
const classFields: Field[] = [
  { name: "grade", label: "grade" }, { name: "rank", label: "rank", required: false }, { name: "step", label: "step", required: false },
];
export const reasonField: Field = { name: "reason", label: "reason", wide: true };
export const referenceField: Field = { name: "reference", label: "reference" };
export const choiceFields = (t: PayrollT, keys: PayrollCopyKey[]): Choice[] => keys.map(key => ({ value: key, label: t(key) }));

type FormDraft = "draft_policy" | "draft_compensation" | "draft_scale";
export function ConfigurationDraft({ t, kind, employees, scales, currencies, policyComponents, execute, busy, invalid }: {
  t: PayrollT; kind: FormDraft; employees: Choice[]; scales: Choice[]; currencies: Choice[]; policyComponents: Choice[]; execute: ExecutePayroll;
  busy: boolean; invalid: () => void;
}) {
  const [lines, setLines] = useState<number[]>([0]);
  const [nextLine, setNextLine] = useState(1);
  const [useScale, setUseScale] = useState(false);
  const [attendanceMode, setAttendanceMode] = useState("");
  const isPolicy = kind === "draft_policy";
  const isCompensation = kind === "draft_compensation";
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const fd = new FormData(form);
    const data = valuesOf(form);
    let components: PayrollRow[] = [];
    if (!useScale) {
      try {
        components = lines.map(id => {
          const get = (key: string) => String(fd.get(key + "_" + id) ?? "").trim();
          const code = get("code");
          if (!isPolicy) return { code, amount: get("amount") };
          const component: PayrollRow = { code, label: get("label"), kind: get("kind"), method: get("method") };
          if (get("rate")) component.rate = get("rate");
          if (get("event_type")) component.event_type = get("event_type");
          if (get("report_category")) component.report_category = get("report_category");
          if (get("brackets")) {
            const brackets: unknown = JSON.parse(get("brackets"));
            if (!Array.isArray(brackets) || !brackets.every(isPayrollRow)) throw new Error();
            component.brackets = brackets;
          }
          return component;
        });
      } catch { invalid(); return; }
    }
    const payload: PayrollRow = { currency_code: data.currency_code, effective_from: data.effective_from, effective_to: data.effective_to };
    if (isPolicy) {
      const list = (key: string) => String(data[key] ?? "").split(/[,\n،]/u).map(value => value.trim()).filter(Boolean);
      const attendanceKinds = fd.getAll("attendance_required_run_kinds").map(String);
      if (data.attendance === "required" && attendanceKinds.length === 0) { invalid(); return; }
      payload.configuration = { attendance_required_run_kinds: data.attendance === "required" ? attendanceKinds : [], rounding_scale: Number(data.rounding_scale), rounding_method: data.rounding_method,
        proration: data.proration, attendance: data.attendance, employment_types: list("employment_types"),
        employment_statuses: list("employment_statuses"), contract_required: data.contract_required === "required",
        contract_statuses: list("contract_statuses"), base_component_code: data.base_component_code, components,
        ...(data.allow_recovery ? { allow_recovery: data.allow_recovery === "enabled" } : {}) };
    } else {
      if (isCompensation) payload.employee_id = data.employee_id;
      if (useScale) payload.scale_id = data.scale_id;
      else Object.assign(payload, { grade: data.grade, rank: data.rank, step: data.step, components });
    }
    if (await execute(kind, payload)) {
      form.reset();
      setLines([0]);
      setNextLine(1);
      setUseScale(false);
      setAttendanceMode("");
    }
  }
  return <Disclosure title={t(kind)}>
    <form className="grid gap-3 sm:grid-cols-2" onSubmit={submit}>
      <FieldInput field={{ ...currencyField, options: currencies }} t={t} />
      {effectiveFields.map(field => <FieldInput key={field.name} field={field} t={t} />)}
      {isCompensation && <>
        <FieldInput field={{ name: "employee_id", label: "employee", options: employees }} t={t} />
        <label className="flex min-h-10 items-center gap-2 text-sm"><input type="checkbox" checked={useScale} onChange={e => setUseScale(e.target.checked)} />{t("scales")}</label>
      </>}
      {!isPolicy && !useScale && classFields.map(field => <FieldInput key={field.name} field={field} t={t} />)}
      {useScale && <FieldInput field={{ name: "scale_id", label: "scales", options: scales }} t={t} />}
      {isPolicy && <>
        <FieldInput field={{ name: "rounding_scale", label: "roundingScale", type: "number" }} t={t} />
        <FieldInput field={{ name: "rounding_method", label: "roundingMethod", options: choiceFields(t, ["half_up", "truncate", "ceiling", "floor"]) }} t={t} />
        <FieldInput field={{ name: "proration", label: "proration", options: choiceFields(t, ["calendar_days", "none"]) }} t={t} />
        <label className="text-sm">{t("attendance")}
          <select required name="attendance" className={payrollField} value={attendanceMode}
            onChange={event => setAttendanceMode(event.target.value)}>
            <option value="">—</option>
            <option value="required">{t("required")}</option>
            <option value="optional">{t("optional")}</option>
          </select>
        </label>
        {attendanceMode === "required" && <fieldset className="space-y-1 rounded border p-2 sm:col-span-2">
          <legend className="px-1 text-sm">{t("attendanceRequiredKinds")}</legend>
          {(["regular", "supplementary", "final"] as const).map(runKind =>
            <label key={runKind} className="inline-flex gap-2 pe-4 text-sm">
              <input type="checkbox" name="attendance_required_run_kinds" value={runKind} />{t(runKind)}
            </label>)}
          <p className="text-xs text-slate-600">{t("attendanceRequiredKindsHelp")}</p>
        </fieldset>}
        <FieldInput field={{ name: "employment_types", label: "employmentTypes" }} t={t} />
        <FieldInput field={{ name: "employment_statuses", label: "employmentStatuses" }} t={t} />
        <FieldInput field={{ name: "contract_required", label: "contractRequired", options: choiceFields(t, ["required", "optional"]) }} t={t} />
        <FieldInput field={{ name: "contract_statuses", label: "contractStatuses", required: false }} t={t} />
        <FieldInput field={{ name: "base_component_code", label: "baseComponent" }} t={t} />
        <FieldInput field={{ name: "allow_recovery", label: "allowRecovery", options: choiceFields(t, ["enabled", "disabled"]), required: false }} t={t} />
        <p className="text-sm text-slate-600 sm:col-span-2">{t("codeList")}</p>
      </>}
      {!useScale && <fieldset className="min-w-0 space-y-2 rounded-lg border border-slate-200 p-2 sm:col-span-2">
        <legend className="px-1 text-sm font-semibold">{t("components")}</legend>
        {lines.map(id => <div key={id} className="grid min-w-0 gap-2 rounded-lg bg-slate-50 p-2 sm:grid-cols-2 lg:grid-cols-3">
          <FieldInput field={{ name: "code_" + id, label: "code", options: !isPolicy && policyComponents.length ? policyComponents : undefined }} t={t} />
          {isPolicy ? <>
            <FieldInput field={{ name: "label_" + id, label: "label" }} t={t} />
            <FieldInput field={{ name: "kind_" + id, label: "kind", options: choiceFields(t, ["earning", "deduction", "employer_contribution"]) }} t={t} />
            <FieldInput field={{ name: "method_" + id, label: "method", options: ["fixed", "rate_base", "entered", "quantity_rate", "attendance", "progressive", "recovery"].map(value =>
              ({ value, label: t(value as PayrollCopyKey) })) }} t={t} />
            <FieldInput field={{ name: "report_category_" + id, label: "reportCategory", required: false,
              options: [{value:"benefits_allowances",label:t("reportBenefits")},{value:"overtime",label:t("reportOvertime")}] }} t={t} />
            <FieldInput field={{ name: "rate_" + id, label: "rate", required: false }} t={t} />
            <FieldInput field={{ name: "event_type_" + id, label: "eventType", required: false }} t={t} />
            <label className="text-sm">{t("brackets")}<textarea rows={3} name={"brackets_" + id} className={payrollField} dir="ltr" /></label>
          </> : <FieldInput field={{ name: "amount_" + id, label: "amount" }} t={t} />}
          {lines.length > 1 && <button type="button" className={payrollButton} onClick={() => setLines(current => current.filter(line => line !== id))}>{t("removeComponent")}</button>}
        </div>)}
        <button type="button" className={payrollButton} disabled={lines.length >= 200}
          onClick={() => { setLines(current => [...current, nextLine]); setNextLine(value => value + 1); }}>{t("addComponent")}</button>
      </fieldset>}
      <button className={payrollButton + " justify-self-start"} disabled={busy}>{t(kind)}</button>
    </form>
  </Disclosure>;
}

export function ImportDraft({ t, execute, kind, busy, invalid }: {
  t: PayrollT; execute: ExecutePayroll; kind: "draft_policy" | "draft_compensation"; busy: boolean; invalid: () => void;
}) {
  return <Disclosure title={t(kind === "draft_policy" ? "importPolicy" : "importCompensation")}>
    <form className="space-y-2" onSubmit={async event => {
      event.preventDefault();
      const form = event.currentTarget;
      const raw = new FormData(form).get("json");
      let payload: unknown;
      try { payload = JSON.parse(String(raw)); } catch { invalid(); return; }
      if (!isPayrollRow(payload)) { invalid(); return; }
      if (await execute(kind, payload)) form.reset();
    }}>
      <p className="text-sm text-slate-600">{t("importHint")}</p>
      <label className="block text-sm">{t("jsonDraft")}<textarea rows={6} className={payrollField} dir="ltr" name="json" required maxLength={200_000} spellCheck={false} /></label>
      <button className={payrollButton} disabled={busy}>{t(kind)}</button>
    </form>
  </Disclosure>;
}

export function RecoveryDraft({ t, execute, employees, currencies, components, busy }: {
  t: PayrollT; execute: ExecutePayroll; employees: Choice[]; currencies: Choice[]; components: Choice[]; busy: boolean;
}) {
  const [lines, setLines] = useState([0]);
  const [next, setNext] = useState(1);
  return <Disclosure title={t("draft_recovery_plan")}>
    <form className="grid gap-3 sm:grid-cols-2" onSubmit={async event => {
      event.preventDefault();
      const form = event.currentTarget;
      const data = valuesOf(form);
      const payload: PayrollRow = {
        employee_id: data.employee_id, currency_code: data.currency_code, kind: data.kind, originated_on: data.originated_on,
        origination_reference: data.origination_reference, principal: data.principal, component_code: data.component_code,
        installments: lines.map(line => ({ due_on: data["due_on_" + line], amount: data["amount_" + line] })),
      };
      if (await execute("draft_recovery_plan", payload)) { form.reset(); setLines([0]); setNext(1); }
    }}>
      <FieldInput t={t} field={{ name: "employee_id", label: "employee", options: employees }} />
      <FieldInput t={t} field={{ ...currencyField, options: currencies }} />
      <FieldInput t={t} field={{ name: "kind", label: "kind", options: choiceFields(t, ["loan", "advance"]) }} />
      <FieldInput t={t} field={{ name: "originated_on", label: "originatedOn", type: "date" }} />
      <FieldInput t={t} field={{ name: "origination_reference", label: "reference" }} />
      <FieldInput t={t} field={{ name: "principal", label: "principal" }} />
      <FieldInput t={t} field={{ name: "component_code", label: "code", options: components.length ? components : undefined }} />
      <fieldset className="min-w-0 space-y-2 rounded-lg border border-slate-200 p-2 sm:col-span-2">
        <legend className="px-1 text-sm font-semibold">{t("installments")}</legend>
        {lines.map(line => <div key={line} className="grid gap-2 rounded-lg bg-slate-50 p-2 sm:grid-cols-2">
          <FieldInput t={t} field={{ name: "due_on_" + line, label: "dueOn", type: "date" }} />
          <FieldInput t={t} field={{ name: "amount_" + line, label: "amount" }} />
          {lines.length > 1 && <button className={payrollButton} type="button" onClick={() => setLines(previous => previous.filter(value => value !== line))}>{t("removeInstallment")}</button>}
        </div>)}
        <button className={payrollButton} type="button" disabled={lines.length >= 200}
          onClick={() => { setLines(previous => [...previous, next]); setNext(previous => previous + 1); }}>{t("addInstallment")}</button>
      </fieldset>
      <button className={payrollButton + " justify-self-start"} disabled={busy}>{t("draft_recovery_plan")}</button>
    </form>
  </Disclosure>;
}
