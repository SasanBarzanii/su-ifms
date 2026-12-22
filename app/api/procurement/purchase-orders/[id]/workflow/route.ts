import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

const actions = ["save_lines", "submit", "approve", "reject", "cancel", "receive"];
type Context = { params: Promise<{ id: string }> };

function failure(code?: string, message?: string) {
  const status = code === "42501" ? 403 : code === "P0002" ? 404 : code === "23505" ? 409
    : code === "23514" || code?.startsWith("22") ? 422 : 500;
  const error = message?.startsWith("procurement_") || message?.startsWith("budget_") || message?.startsWith("requisition_") ? message
    : status === 422 ? "procurement_invalid" : "procurement_failure";
  return NextResponse.json({ error }, { status });
}

export async function GET(_request: Request, context: Context) {
  try {
    if (!(await requirePermission("procurement", "view"))) return failure("42501", "procurement_forbidden");
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return failure("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("read_purchase_order_workflow", { p_order: id });
    return error ? failure(error.code, error.message) : NextResponse.json(data);
  } catch {
    return failure();
  }
}

export async function POST(request: Request, context: Context) {
  try {
    if (!(await requirePermission("procurement", "view"))) return failure("42501", "procurement_forbidden");
    const { id } = await context.params;
    const body = await request.json().catch(() => null);
    if (!UUID_REGEX.test(id) || !actions.includes(body?.action) || !body.data || typeof body.data !== "object") {
      return failure("22023");
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("purchase_order_operation", {
      p_order: id, p_action: body.action, p_data: body.data,
    });
    return error ? failure(error.code, error.message) : NextResponse.json({ id: data });
  } catch {
    return failure();
  }
}
