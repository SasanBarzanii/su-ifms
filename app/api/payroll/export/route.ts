import { brandCopy, PRINT_BRAND_CSS, printBrandMarks } from "@/src/lib/brand";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { csvPayrollCell, isPayrollRow, isUuid, payrollFailure, payrollPrivateHeaders, payrollQuery, records, textValue } from "@/src/lib/payroll-ui-contract";
import { payrollCopy, payrollDynamicCopy, payrollLanguage } from "@/src/lib/payroll-ui-copy";

const safeEscape = (input: string) => input.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;").replaceAll("'", "&#39;");
// Payroll output always reflects a preserved finalized calculation; no calculated drafts are exportable.
const finalStates = new Set(["finalized", "payment_prepared", "payment_authorized", "payment_cancel_requested", "settled", "confirmed", "reconciled", "reversal_requested", "reversed", "payment_cancelled"]);
const columns = ["employee", "employeeNumber", "currency", "gross", "deductions", "net", "employer"] as const;
const contextColumns = ["run", "period", "periodStart", "periodEnd", "status", "kind", "priorRun"] as const;
const amounts = [
  ["gross", "gross_pay", "gross_amount"],
  ["deductions", "total_deductions", "deduction_amount", "deductions_amount"],
  ["net", "net_pay", "net_amount"],
  ["employer_contributions", "employer_total", "employer_amount", "total_employer_contributions"],
] as const;

export async function GET(request: Request) {
  try {
    const query = payrollQuery(request.url);
    if (!query || !query.orgUnit || !query.period) return payrollFailure("22023");
    const format = query.params.get("format");
    const runId = query.params.get("run");
    const employeeId = query.params.get("employee");
    if (!isUuid(runId) || (format !== "csv" && format !== "print")
        || (format === "print" ? !isUuid(employeeId) : employeeId !== null)) return payrollFailure("22023");
    if (!(await requirePermission("payroll", "view")) || !(await requirePermission("payroll", "export"))) {
      return payrollFailure("42501");
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("payroll_export_document", { p_org_unit_id: query.orgUnit, p_period_id: query.period, p_run_id: runId, p_format: format, p_employee_id: employeeId });
    if (error) return payrollFailure(error.code, error.message);
    if (!isPayrollRow(data)) return payrollFailure();
    const run = records(data.runs).find(row => textValue(row, "id") === runId);
    if (!run) return payrollFailure("P0002");
    if (!finalStates.has(textValue(run, "status"))) return payrollFailure("23514", "payroll_export_not_final");
    if (data.results_truncated === true) return payrollFailure("23514", "payroll_export_not_final");

    const language = payrollLanguage(query.params.get("lang"));
    const t = (key: Parameters<typeof payrollCopy>[1]) => payrollCopy(language, key);
    const directory = new Map(records(data.employees).map(row => [textValue(row, "id"), row]));
    const rows = records(data.results).filter(row => textValue(row, "run_id") === runId
      && (!employeeId || textValue(row, "employee_id") === employeeId));
    const period = records(data.periods).find(item => textValue(item, "id") === query.period);
    if (!period || textValue(run, "period_id") !== query.period) return payrollFailure();
    const status = textValue(run, "status");
    const notPayable = new Set(["reversed", "payment_cancelled"]).has(status);
    const context = [runId, textValue(period, "name"), textValue(period, "starts_on"), textValue(period, "ends_on"),
      status, textValue(run, "kind"), textValue(run, "replaces_run_id")];
    const currency = textValue(run, "currency_code", "currency");
    const values = (row: Record<string, unknown>) => {
      const employee = directory.get(textValue(row, "employee_id"));
      return [textValue(row, "employee_name") || textValue(employee, "name", "employee_name"),
        textValue(row, "employee_number") || textValue(employee, "employee_number"),
        textValue(row, "currency_code", "currency") || currency,
        ...amounts.map(keys => textValue(row, ...keys))];
    };

    if (format === "csv") {
      const csv = [[...contextColumns, ...columns].map(key => csvPayrollCell(t(key))).join(","),
        ...rows.map(row => [...context.map(cell => csvPayrollCell(cell)), ...values(row).map((cell, index) => csvPayrollCell(cell, index >= 3))].join(","))].join("\r\n");
      return new Response("\uFEFF" + csv, { headers: { ...payrollPrivateHeaders, "Content-Type": "text/csv; charset=utf-8",
        "Content-Disposition": 'attachment; filename="su-ifms-payroll-register.csv"' } });
    }

    if (rows.length !== 1) return payrollFailure("P0002");
    const row = rows[0];
    const unit = records(data.units).find(item => textValue(item, "id") === query.orgUnit);
    const currentValues = values(row);
    const details = columns.map((key, index) =>
      "<dt>" + safeEscape(t(key)) + "</dt><dd><bdi>" + safeEscape(currentValues[index] || "—") + "</bdi></dd>").join("");
    const breakdown = records(row.components ?? row.breakdown ?? row.lines ?? row.component_breakdown);
    const components = breakdown.map(item => "<tr><td><bdi>" + safeEscape(textValue(item, "label", "code", "component_code")) +
      "</bdi></td><td>" + safeEscape(payrollDynamicCopy(language, textValue(item, "component_kind"))) +
      "</td><td><bdi>" + safeEscape(textValue(item, "amount")) + "</bdi></td></tr>").join("");
    const markup = '<!doctype html><html lang="' + (language === "EN" ? "en" : language === "KU" ? "ckb" : "ar") +
      '" dir="' + (language === "EN" ? "ltr" : "rtl") + '"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">' +
      '<title>SU-IFMS · ' + safeEscape(t("payslip")) + '</title><style>' +
      'body{max-width:52rem;margin:1.5rem auto;padding:0 1rem;font:1rem/1.5 system-ui,sans-serif;color:#10294b}header{border-block-end:2px solid #d6b45a;margin-block-end:1rem}dl{display:grid;grid-template-columns:minmax(8rem,1fr) 2fr;gap:.4rem}dd{margin:0;overflow-wrap:anywhere}table{width:100%;border-collapse:collapse}td,th{text-align:start;padding:.4rem;border-block-end:1px solid #cad5e2}small{display:block;margin-block-start:1rem}@media print{.print-hint{display:none}body{margin:0;padding:0}}' +
      PRINT_BRAND_CSS + '</style></head><body><header>' + printBrandMarks(language) + '<div>' + safeEscape(brandCopy(language).institution) + ' · SU-IFMS</div><h1>' + safeEscape(t("payslip")) +
      '</h1><p>' + safeEscape(t("restricted")) + '</p></header><p><bdi>' + safeEscape(textValue(unit, "name", "code")) +
      '</bdi> · <bdi>' + safeEscape(textValue(period, "name")) + '</bdi></p><p><bdi>' + safeEscape(textValue(period, "starts_on")) +
      ' / ' + safeEscape(textValue(period, "ends_on")) + '</bdi> · ' + safeEscape(payrollDynamicCopy(language, textValue(run, "status"))) +
      '</p>' + (notPayable ? '<p><strong>' + safeEscape(t("notPayable")) + '</strong></p>' : '') + '<dl>' + details + '</dl><h2>' + safeEscape(t("breakdown")) + '</h2><table><thead><tr><th>' + safeEscape(t("label")) +
      '</th><th>' + safeEscape(t("kind")) + '</th><th>' + safeEscape(t("amount")) + '</th></tr></thead><tbody>' + components +
      '</tbody></table><small>' + safeEscape(t("run")) + ': <bdi>' + safeEscape(runId) + '</bdi></small>' +
      (context[6] ? '<small>' + safeEscape(t("priorRun")) + ': <bdi>' + safeEscape(context[6]) + '</bdi></small>' : '') + '<small class="print-hint">' + safeEscape(t("printHint")) + '</small></body></html>';
    return new Response(markup, { headers: { ...payrollPrivateHeaders, "Content-Type": "text/html; charset=utf-8",
      "Content-Security-Policy": "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
      "X-Robots-Tag": "noindex, noarchive", "Referrer-Policy": "no-referrer" } });
  } catch {
    return payrollFailure();
  }
}
