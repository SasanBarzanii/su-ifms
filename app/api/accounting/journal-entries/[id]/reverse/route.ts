import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";

type RouteContext = { params: Promise<{ id: string }> };

export async function POST(request: Request, context: RouteContext) {
  try {
    if (!(await requirePermission("accounting", "reverse"))) {
      return NextResponse.json({ error: "You do not have permission to correct posted journals." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return NextResponse.json({ error: "Invalid journal entry ID." }, { status: 400 });
    let body: unknown;
    try { body = await request.json(); } catch { return NextResponse.json({ error: "Invalid correction request." }, { status: 400 }); }
    if (!body || typeof body !== "object" || Array.isArray(body)) return NextResponse.json({ error: "Invalid correction request." }, { status: 400 });
    const value = body as Record<string, unknown>;
    if (Object.keys(value).some((key) => !["entry_date", "accounting_period_id", "reason", "request_id"].includes(key))) {
      return NextResponse.json({ error: "Unsupported correction field." }, { status: 400 });
    }
    if (typeof value.entry_date !== "string" || !isIsoDate(value.entry_date)
      || typeof value.accounting_period_id !== "string" || !UUID_REGEX.test(value.accounting_period_id)
      || typeof value.request_id !== "string" || !UUID_REGEX.test(value.request_id)
      || typeof value.reason !== "string" || !value.reason.trim() || value.reason.trim().length > 2000) {
      return NextResponse.json({ error: "A valid date, period, reason and request identifier are required." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("create_journal_reversal", {
      p_original_id: id,
      p_entry_date: value.entry_date,
      p_accounting_period_id: value.accounting_period_id,
      p_reason: value.reason.trim(),
      p_request_id: value.request_id,
    });
    if (error) {
      const message = error.message.toLowerCase();
      const status = message.includes("permission denied") ? 403
        : message.includes("not found") ? 404
        : message.includes("already") || message.includes("only an unreversed") || message.includes("period") ? 409
        : 400;
      return NextResponse.json({ error: status === 403 ? "You do not have permission to correct posted journals." : status === 404 ? "Original journal not found." : status === 409 ? "The journal cannot be corrected under its current status or period." : "Unable to create the corrective journal." }, { status });
    }
    return NextResponse.json({ success: true, ...data }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the corrective journal." }, { status: 500 });
  }
}
