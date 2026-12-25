import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

const amountPattern = /^(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?$/;
const uuid = (value: unknown) => typeof value === "string" && UUID_REGEX.test(value);
const year = (value: unknown) => typeof value === "number" && Number.isInteger(value) && value >= 1 && value <= 9998;

function failure(code?: string, message?: string) {
  const status = code === "42501" ? 403 : code === "P0002" ? 404 : code === "23505" ? 409
    : code === "23514" || code?.startsWith("22") ? 422 : 500;
  const error = message?.startsWith("budget_") ? message : status === 422 ? "budget_invalid" : "budget_failure";
  return NextResponse.json({ error }, { status });
}

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("budget", "view"))) return failure("42501", "budget_forbidden");
    const query = new URL(request.url).searchParams;
    const policyDate = query.get("effective_date");
    if (policyDate !== null) {
      if (!(await requirePermission("budget", "edit"))) return failure("42501", "budget_forbidden");
      if (!isIsoDate(policyDate)) return failure("22023");
      const supabase = await createClient();
      const { data, error } = await supabase.rpc("budget_transaction_policy_options", { p_date: policyDate });
      if (error) return failure(error.code, error.message);
      return NextResponse.json(data, { headers: { "Cache-Control": "private, no-store" } });
    }
    const requestedYear = Number(query.get("year"));
    const page = Number(query.get("page") ?? 1);
    if (!year(requestedYear) || !Number.isInteger(page) || page < 1 || page > 2001) return failure("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("read_budget_workflow", { p_year: requestedYear, p_offset: (page - 1) * 50 });
    if (error) return failure(error.code, error.message);
    return NextResponse.json(data);
  } catch {
    return failure();
  }
}

export async function POST(request: Request) {
  try {
    const body = await request.json().catch(() => null);
    if (typeof body?.reference !== "string" || !body.reference.trim() || body.reference.length > 200) return failure("22023");
    const supabase = await createClient();
    if (body.action === "decide") {
      if (!uuid(body.id) || !["approved", "rejected"].includes(body.decision)) return failure("22023");
      if (!(await requirePermission("budget", "approve")) && !(await requirePermission("budget", "approve_high"))) {
        return failure("42501", "budget_forbidden");
      }
      const { data, error } = await supabase.rpc("decide_budget_request", {
        p_id: body.id, p_decision: body.decision, p_reference: body.reference,
      });
      return error ? failure(error.code, error.message) : NextResponse.json({ id: data });
    }
    if (!(await requirePermission("budget", "edit"))) return failure("42501", "budget_forbidden");
    if (!["allocate", "revise", "transfer", "close"].includes(body.action)
      || !uuid(body.request_id) || typeof body.effective_date !== "string" || !isIsoDate(body.effective_date)
      || (body.action !== "close" && (typeof body.amount !== "string" || !amountPattern.test(body.amount)))
      || (body.action !== "allocate" && !uuid(body.allocation_id))
      || (body.action === "transfer" && !uuid(body.destination_id))
      || (body.action === "allocate" && (!year(body.fiscal_year) || !uuid(body.account_id)
        || (body.unit_id != null && !uuid(body.unit_id)) || !/^[A-Z]{3}$/.test(body.currency)))) {
      return failure("22023");
    }
    const { data, error } = await supabase.rpc("submit_budget_request", { p_input: body });
    return error ? failure(error.code, error.message) : NextResponse.json({ id: data }, { status: 201 });
  } catch {
    return failure();
  }
}
