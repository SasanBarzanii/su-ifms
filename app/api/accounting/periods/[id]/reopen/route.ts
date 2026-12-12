import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

type RouteContext = { params: Promise<{ id: string }> };

export async function POST(request: Request, context: RouteContext) {
  try {
    if (!(await requirePermission("accounting", "reopen_period"))) {
      return NextResponse.json({ error: "You do not have permission to reopen accounting periods." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return NextResponse.json({ error: "Invalid accounting period ID." }, { status: 400 });
    let body: unknown;
    try { body = await request.json(); } catch { return NextResponse.json({ error: "A reason is required to reopen a period." }, { status: 400 }); }
    if (!body || typeof body !== "object" || Array.isArray(body) || Object.keys(body).some((key) => key !== "reason")) {
      return NextResponse.json({ error: "Invalid period reopening request." }, { status: 400 });
    }
    const reason = "reason" in body && typeof body.reason === "string" ? body.reason.trim() : "";
    if (!reason || reason.length > 2000) return NextResponse.json({ error: "A reason of 1 to 2000 characters is required." }, { status: 400 });
    const supabase = await createClient();
    const { error } = await supabase.rpc("transition_accounting_period", {
      p_period_id: id, p_target_status: "open", p_reason: reason,
    });
    if (error) {
      const status = /not found/i.test(error.message) ? 404 : /permission denied/i.test(error.message) ? 403 : /transition|cannot|not allowed/i.test(error.message) ? 409 : 500;
      return NextResponse.json({ error: status === 409 ? "Only closed or locked periods can be reopened." : status === 403 ? "You do not have permission to reopen accounting periods." : status === 404 ? "Accounting period not found." : "Unable to reopen accounting period." }, { status });
    }
    return NextResponse.json({ success: true, message: "Accounting period reopened." });
  } catch {
    return NextResponse.json({ error: "Unable to reopen accounting period." }, { status: 500 });
  }
}
