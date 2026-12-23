import { getUserAuthorization } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { mayReadRegister, privateReportHeaders, reportRegisters } from "@/src/lib/reporting-workspace";

const limit = 100; // Source RPC maximum; never present a partial page as a total.
const reply = (body: object, status = 200) => Response.json(body, { status, headers: privateReportHeaders });
const all = (permissions: readonly string[], ...keys: string[]) => keys.every(key => permissions.includes(key));

function amount(value: unknown): bigint | null {
  if (typeof value !== "string" || !/^-?\d{1,24}(?:\.\d{1,2})?$/.test(value)) return null;
  const [whole, fraction = ""] = value.replace(/^-/, "").split(".");
  return BigInt(whole + fraction.padEnd(2, "0")) * (value.startsWith("-") ? BigInt(-1) : BigInt(1));
}
function format(value: bigint) {
  const sign = value < BigInt(0) ? "-" : "";
  const digits = (value < BigInt(0) ? -value : value).toString().padStart(3, "0");
  return sign + digits.slice(0, -2) + "." + digits.slice(-2);
}

function totals(data: unknown, columns: readonly string[]) {
  if (!data || typeof data !== "object") return { state: "unavailable" } as const;
  const { rows, count } = data as { rows?: unknown; count?: unknown };
  if (typeof count !== "number" || !Number.isSafeInteger(count) || count < 0 || !Array.isArray(rows)) {
    return { state: "unavailable" } as const;
  }
  if (count > limit) return { state: "use_report" } as const;
  if (rows.length !== count) return { state: "unavailable" } as const;
  const groups = new Map<string, bigint[]>();
  for (const row of rows) {
    if (!row || typeof row !== "object" || typeof row.currency !== "string" || !/^[A-Z]{3}$/.test(row.currency)) {
      return { state: "unavailable" } as const;
    }
    const values = columns.map(key => amount(row[key]));
    if (values.some(value => value === null)) return { state: "unavailable" } as const;
    const prior = groups.get(row.currency) ?? columns.map(() => BigInt(0));
    groups.set(row.currency, prior.map((value, i) => value + values[i]!));
  }
  return { state: "ready", totals: [...groups.entries()].sort(([a], [b]) => a.localeCompare(b)).map(
    ([currency, values]) => ({ currency, ...Object.fromEntries(columns.map((column, i) => [column, format(values[i])])) })
  ) } as const;
}

export async function GET(request: Request) {
  try {
    const auth = await getUserAuthorization();
    if (!auth) return reply({ error: "dashboard_unauthenticated" }, 401);
    const { permissions, userId: actor } = auth;
    if (!permissions.includes("dashboard.view")) return reply({ error: "dashboard_forbidden" }, 403);
    const query = new URL(request.url).searchParams;
    const year = query.get("year"), date = query.get("as_of");
    if ((year !== null && (!/^[1-9]\d{0,3}$/.test(year) || Number(year) > 9998))
      || (date !== null && !isIsoDate(date))) return reply({ error: "dashboard_invalid_filters" }, 400);

    const db = await createClient();
    const canRead = (n: number) => {
      const register = reportRegisters.find(report => report.n === n);
      return !!register && mayReadRegister(register, permissions);
    };
    async function budget() {
      if (!canRead(34)) return { state: "hidden" };
      if (!year) return { state: "select_filter" };
      try {
        // Existing institution-level Budget register permission, authenticated RPC only.
        const { data, error } = await db.rpc("get_operational_report_page", {
          p_number: 34, p_filters: { financial_year: year }, p_limit: limit, p_offset: 0,
        });
        return error ? { state: error.code === "42501" ? "hidden" : "unavailable" } : totals(data, ["allocated", "spent"] as const);
      } catch { return { state: "unavailable" }; }
    }
    async function obligations() {
      if (!canRead(62)) return { state: "hidden" };
      if (!date) return { state: "select_filter" };
      try {
        // Uses the reconciled, approved as-of statement and its existing audited RPC.
        const { data, error } = await db.rpc("get_approved_statement_page", {
          n: 62, p_filters: { start_date: date, end_date: date }, p_limit: limit, p_offset: 0, p_format: "view",
        });
        if (error) {
          if (error.code === "42501") return { state: "hidden" };
          if (error.code === "23514" && error.message === "statement_approved_package_required") return { state: "not_approved" };
          return { state: "unavailable" };
        }
        if (!Number.isSafeInteger(data?.version) || data.version < 1) return { state: "unavailable" };
        return { ...totals(data, ["outstanding_amount"] as const), version: data.version };
      } catch { return { state: "unavailable" }; }
    }
    async function approvals(kind: "journals" | "expenses") {
      // These are viewable institution-level queues, not Payroll or a new organization-wide scope.
      // Expenses require both approval levels here: a regular approver cannot view a reliable
      // actionable count without evaluating each protected workflow threshold.
      const allowed = kind === "journals"
        ? all(permissions, "accounting.view", "accounting.approve")
        : all(permissions, "expenses.view", "expenses.approve", "expenses.approve_high");
      if (!allowed) return { state: "hidden" };
      if (!UUID_REGEX.test(actor)) return { state: "unavailable" };
      try {
        let query = db.from(kind === "journals" ? "journal_entries" : "expense_records")
          .select("id", { count: "exact", head: true }).eq("status", "submitted").neq("created_by", actor);
        if (kind === "expenses") query = query.or("submitted_by.is.null,submitted_by.neq." + actor);
        const { count, error } = await query;
        if (error?.code === "42501") return { state: "hidden" };
        if (error || typeof count !== "number" || !Number.isSafeInteger(count) || count < 0) return { state: "unavailable" };
        return { state: "ready", count };
      } catch { return { state: "unavailable" }; }
    }
    const [budgetResult, obligationsResult, journals, expenses] = await Promise.all([
      budget(), obligations(), approvals("journals"), approvals("expenses"),
    ]);
    return reply({ budget: budgetResult, obligations: obligationsResult, approvals: { journals, expenses } });
  } catch {
    return reply({ error: "dashboard_unavailable" }, 503);
  }
}
