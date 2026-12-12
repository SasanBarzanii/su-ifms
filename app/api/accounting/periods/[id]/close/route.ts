import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

type RouteContext = { params: Promise<{ id: string }> };

export async function POST(_request: Request, context: RouteContext) {
  try {
    if (!(await requirePermission("accounting", "close_period"))) {
      return NextResponse.json({ error: "You do not have permission to close accounting periods." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return NextResponse.json({ error: "Invalid accounting period ID." }, { status: 400 });
    const supabase = await createClient();
    const { error } = await supabase.rpc("transition_accounting_period", {
      p_period_id: id, p_target_status: "closed", p_reason: null,
    });
    if (error) {
      const status = /not found/i.test(error.message) ? 404 : /permission denied/i.test(error.message) ? 403 : /pending|transition|cannot|not allowed/i.test(error.message) ? 409 : 500;
      return NextResponse.json({ error: status === 409 ? "The period cannot be closed in its current state or while pending journals remain." : status === 403 ? "You do not have permission to close accounting periods." : status === 404 ? "Accounting period not found." : "Unable to close accounting period." }, { status });
    }
    return NextResponse.json({ success: true, message: "Accounting period closed." });
  } catch {
    return NextResponse.json({ error: "Unable to close accounting period." }, { status: 500 });
  }
}
