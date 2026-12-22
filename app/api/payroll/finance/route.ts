import { NextResponse } from "next/server";
import { getUserAuthorization } from "@/src/lib/authorization";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

function uuid(value: unknown): value is string {
  return typeof value === "string" && UUID_REGEX.test(value);
}

function failure(status: number, error: string) {
  return NextResponse.json({ error }, { status, headers: { "Cache-Control": "no-store" } });
}

function rpcFailure(code?: string, message?: string) {
  if (code === "42501") return failure(403, "payroll_finance_forbidden");
  if (code === "P0002") return failure(404, "payroll_finance_missing");
  if (code === "23505" || code === "23514" || code?.startsWith("22")) {
    const reason = message && /^payroll_finance_[a-z_]{1,60}$/.test(message) ? message : "payroll_finance_invalid";
    return failure(code === "23505" ? 409 : 422, reason);
  }
  return failure(500, "payroll_finance_failure");
}

export async function GET(request: Request) {
  try {
    const user = await getUserAuthorization();
    if (!user?.permissions.includes("payroll.view")
        || !user.permissions.some((x) => x === "accounting.view" || x === "budget.view")) {
      return failure(403, "payroll_finance_forbidden");
    }
    const runId = new URL(request.url).searchParams.get("runId");
    if (!uuid(runId)) return failure(400, "payroll_finance_invalid");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("payroll_finance_workspace", { p_run_id: runId });
    if (error || !data || typeof data !== "object" || Array.isArray(data)) return rpcFailure(error?.code, error?.message);
    return NextResponse.json({ finance: data }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return rpcFailure();
  }
}

export async function POST(request: Request) {
  try {
    const user = await getUserAuthorization();
    if (!user || !["payroll.view", "accounting.view", "accounting.create"].every((x) => user.permissions.includes(x))) {
      return failure(403, "payroll_finance_forbidden");
    }
    const body = await request.json().catch(() => null);
    const date = body?.journalDate;
    if (!uuid(body?.eventId) || (date != null && (typeof date !== "string" || !isIsoDate(date)))) {
      return failure(400, "payroll_finance_invalid");
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("generate_payroll_source_journal", {
      p_event_id: body.eventId, p_journal_date: date ?? null,
    });
    if (error || !uuid(data)) return rpcFailure(error?.code, error?.message);
    return NextResponse.json({ journalId: data }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return rpcFailure();
  }
}
