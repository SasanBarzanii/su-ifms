import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";

export type PayrollLanguage = "EN" | "KU" | "AR";
export type PayrollRow = Record<string, unknown>;
export type PayrollPermission = "view" | "configure" | "prepare" | "approve" | "settle" | "scope_admin" | "export";

export const payrollPermissions = {
  draft_scale: "configure", approve_scale: "approve", draft_policy: "configure", approve_policy: "approve", draft_compensation: "configure", approve_compensation: "approve",
  open_period: "prepare", close_period: "approve", reopen_period: "approve", create_run: "prepare",
  add_input: "prepare", approve_input: "approve", void_input: "approve", attach_attendance: "prepare", detach_attendance: "prepare", calculate_run: "prepare",
  submit_run: "prepare", approve_run: "approve", reject_run: "approve", return_run: "approve", finalize_run: "approve",
  prepare_payment: "settle", authorize_payment: "settle", confirm_settlement: "settle", reconcile_run: "settle",
  request_reversal: "settle", reverse_run: "approve", request_cancel_payment: "settle", cancel_payment: "approve",
  request_scope_grant: "scope_admin", approve_scope_grant: "scope_admin", revoke_scope_grant: "scope_admin",
  request_unit_mapping: "scope_admin", approve_unit_mapping: "scope_admin",
  draft_recovery_plan: "configure", approve_recovery_plan: "approve", attach_recovery_installment: "prepare",
} as const satisfies Record<string, PayrollPermission>;

export type PayrollAction = keyof typeof payrollPermissions;

export interface PayrollRegister {
  actor?: string;
  units?: PayrollRow[];
  scope_admin_units?: PayrollRow[];
  employees?: PayrollRow[];
  currencies?: PayrollRow[];
  hr_units?: PayrollRow[];
  policies?: PayrollRow[];
  compensation?: PayrollRow[];
  scales?: PayrollRow[];
  exceptions?: PayrollRow[];
  recovery_plans?: PayrollRow[];
  periods?: PayrollRow[];
  runs?: PayrollRow[];
  results?: PayrollRow[];
  inputs?: PayrollRow[];
  audit?: PayrollRow[];
  payments?: PayrollRow[];
  attendance_batches?: PayrollRow[];
  attendance_links?: PayrollRow[];
  scope_grants?: PayrollRow[];
  unit_mappings?: PayrollRow[];
  finance?: PayrollRow;
}

export const isUuid = (value: unknown): value is string => typeof value === "string" && UUID_REGEX.test(value);
export const isPayrollRow = (value: unknown): value is PayrollRow => value !== null && typeof value === "object" && !Array.isArray(value);
const isText = (value: unknown, max = 250): value is string => typeof value === "string" && value.trim().length > 0 && value.length <= max;
const isDate = (value: unknown) => typeof value === "string" && isIsoDate(value);
const isCurrency = (value: unknown) => typeof value === "string" && /^[A-Z]{3}$/.test(value);
const isDecimal = (value: unknown) => typeof value === "string" && /^-?(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,12})?$/.test(value);
const present = (row: PayrollRow, name: string, test: (value: unknown) => boolean) => row[name] == null || test(row[name]);

export function parsePayrollCommand(body: unknown) {
  if (!isPayrollRow(body) || !isUuid(body.org_unit_id) || typeof body.action !== "string"
      || !Object.hasOwn(payrollPermissions, body.action) || !isPayrollRow(body.payload)) return null;
  const action = body.action as PayrollAction;
  const row = body.payload;
  if (!isUuid(row.request_id) || !present(row, "reason", (v) => isText(v, 1000))
      || !present(row, "reference", (v) => isText(v, 240))) return null;
  let valid: boolean;
  switch (action) {
    case "draft_policy":
    case "draft_compensation":
    case "draft_scale": {
      const window = isCurrency(row.currency_code) && isDate(row.effective_from) && present(row, "effective_to", isDate)
        && (row.effective_to == null || String(row.effective_to) >= String(row.effective_from));
      valid = window && (action === "draft_policy" ? isPayrollRow(row.configuration) :
        (action === "draft_scale" || isUuid(row.employee_id)) && (action === "draft_compensation" && isUuid(row.scale_id)
          || isText(row.grade, 100) && present(row, "rank", (v) => isText(v, 100))
            && present(row, "step", (v) => isText(v, 100)) && Array.isArray(row.components) && row.components.length <= 200
            && row.components.every((item) => isPayrollRow(item) && isText(item.code, 100) && isDecimal(item.amount))));
      break;
    }
    case "approve_scale": valid = isUuid(row.scale_id); break;
    case "approve_policy": valid = isUuid(row.policy_id); break;
    case "approve_compensation": valid = isUuid(row.compensation_id); break;
    case "open_period": valid = isText(row.name, 150) && isDate(row.starts_on) && isDate(row.ends_on) && String(row.ends_on) >= String(row.starts_on); break;
    case "close_period":
    case "reopen_period": valid = isUuid(row.period_id) && isText(row.reason, 1000); break;
    case "create_run": valid = isUuid(row.period_id) && isCurrency(row.currency_code) && ["regular", "supplementary", "correction", "final"].includes(String(row.kind)) && present(row, "replaces_run_id", isUuid) && ((row.kind === "correction") === (row.replaces_run_id != null)); break;
    case "add_input": valid = isUuid(row.run_id) && isUuid(row.employee_id) && isText(row.component_code, 100)
      && isDate(row.effective_on) && isText(row.reference) && present(row, "quantity", isDecimal) && present(row, "amount", isDecimal)
      && ((row.amount == null) !== (row.quantity == null)) && present(row, "historical_period_id", isUuid); break;
    case "draft_recovery_plan": valid = isUuid(row.employee_id) && isCurrency(row.currency_code)
      && ["loan", "advance"].includes(String(row.kind)) && isDate(row.originated_on) && isText(row.origination_reference, 240)
      && isDecimal(row.principal) && isText(row.component_code, 100) && Array.isArray(row.installments)
      && row.installments.length > 0 && row.installments.length <= 200 && row.installments.every(item =>
        isPayrollRow(item) && isDate(item.due_on) && isDecimal(item.amount)); break;
    case "approve_recovery_plan": valid = isUuid(row.recovery_plan_id); break;
    case "attach_recovery_installment": valid = isUuid(row.run_id) && isUuid(row.installment_id); break;
    case "void_input": valid = isUuid(row.run_id) && isUuid(row.input_id) && isText(row.reason, 1000); break;
    case "approve_input": valid = isUuid(row.run_id) && isUuid(row.input_id); break;
    case "detach_attendance":
    case "attach_attendance": valid = isUuid(row.run_id) && isUuid(row.batch_id); break;
    case "prepare_payment":
    case "confirm_settlement":
    case "reconcile_run":
    case "reverse_run":
    case "cancel_payment": valid = isUuid(row.run_id) && isText(row.reference); break;
    case "reject_run":
    case "return_run":
    case "request_cancel_payment":
    case "request_reversal": valid = isUuid(row.run_id) && isText(row.reason, 1000); break;
    case "request_scope_grant": valid = isUuid(row.user_id); break;
    case "approve_scope_grant": valid = isUuid(row.grant_id); break;
    case "revoke_scope_grant": valid = isUuid(row.grant_id) && isText(row.reason, 1000); break;
    case "request_unit_mapping": valid = isUuid(row.hr_unit_id); break;
    case "approve_unit_mapping": valid = isUuid(row.mapping_id); break;
    default: valid = isUuid(row.run_id);
  }
  return valid ? { orgUnit: body.org_unit_id, action, permission: payrollPermissions[action], payload: row } : null;
}

export function payrollQuery(url: string) {
  const params = new URL(url).searchParams;
  const orgUnit = params.get("unit");
  const period = params.get("period");
  if ((orgUnit !== null && !isUuid(orgUnit)) || (period !== null && (!orgUnit || !isUuid(period)))) return null;
  return { orgUnit, period, params };
}

export const payrollPrivateHeaders = { "Cache-Control": "private, no-store, max-age=0", "X-Content-Type-Options": "nosniff" };

export function payrollFailure(code?: string, message?: string) {
  const status = code === "42501" ? 403 : code === "P0002" ? 404 : code === "23505" ? 409
    : code === "23514" || code === "P0001" || code?.startsWith("22") ? 422 : code === "PGRST202" ? 503 : 500;
  // Do not echo driver details, user/employee data or arbitrary messages.
  const safeCode = status < 500 && typeof message === "string" && /^payroll_[a-z0-9_]{1,80}$/.test(message) ? message : null;
  const error = safeCode ?? ({ 403: "payroll_forbidden", 404: "payroll_not_found", 409: "payroll_conflict",
    422: "payroll_invalid", 500: "payroll_failed", 503: "payroll_not_available" }[status] ?? "payroll_failed");
  return Response.json({ error }, { status, headers: payrollPrivateHeaders });
}

export function textValue(row: PayrollRow | undefined, ...keys: string[]): string {
  for (const key of keys) {
    const value = row?.[key];
    if (typeof value === "string" || (typeof value === "number" && Number.isSafeInteger(value))) return String(value);
  }
  return "";
}

export function records(value: unknown): PayrollRow[] {
  return Array.isArray(value) ? value.filter(isPayrollRow) : [];
}

export function csvPayrollCell(value: string, decimal = false) {
  // Quote every field and neutralize spreadsheet formulas in free text.
  const formula = /^[\s\u0000-\u001f]*[=+@\-]/u.test(value) || /^[\t\r\n]/u.test(value);
  const safe = formula && !(decimal && isDecimal(value)) ? "'" + value : value;
  return '"' + safe.replaceAll('"', '""') + '"';
}
