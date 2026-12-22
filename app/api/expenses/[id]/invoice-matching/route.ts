
import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

type Context = { params: Promise<{ id: string }> };
const actions = new Set(["save_lines", "authorize_variance", "submit_legacy", "approve_legacy", "reject_legacy"]);

function responseError(code?: string, message?: string) {
  const status = code === "42501" ? 403 : code === "P0002" ? 404
    : code === "23505" ? 409 : code === "23514" ? 422
    : code?.startsWith("22") ? 400 : 500;
  const namespaced = message?.startsWith("expense_invoice_") || message === "expense_receipt_match";
  const fallback = status === 400 ? "expense_invoice_invalid" : status === 409
    ? "expense_invoice_duplicate_allocation" : "expense_invoice_failure";
  return NextResponse.json({ error: namespaced ? message : fallback }, { status });
}

export async function GET(_request: Request, context: Context) {
  try {
    if (!(await requirePermission("expenses", "view"))) return responseError("42501", "expense_invoice_forbidden");
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return responseError("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("read_procurement_invoice_match", { p_expense: id });
    return error ? responseError(error.code, error.message) : NextResponse.json(data, {
      headers: { "Cache-Control": "private, no-store" },
    });
  } catch {
    return responseError();
  }
}

export async function POST(request: Request, context: Context) {
  try {
    if (!(await requirePermission("expenses", "view"))) return responseError("42501", "expense_invoice_forbidden");
    const { id } = await context.params;
    const body: { action?: unknown; data?: unknown } | null = await request.json().catch(() => null);
    if (!UUID_REGEX.test(id) || typeof body?.action !== "string" || !actions.has(body.action)
        || !body.data || typeof body.data !== "object" || Array.isArray(body.data)) return responseError("22023");
    const [module,permission]=body.action==="save_lines"?["expenses","create"]:
      body.action==="authorize_variance"?["procurement","approve_invoice_variance"]:
      body.action==="submit_legacy"?["procurement","reconcile_historical_invoice"]:["procurement","approve_historical_invoice"];
    if (!(await requirePermission(module,permission))) return responseError("42501","expense_invoice_forbidden");
    const supabase = await createClient();
    const fn=body.action.endsWith("_legacy")?"reconcile_historical_invoice":"mutate_procurement_invoice_match";
    const { data, error } = await supabase.rpc(fn, {
      p_expense: id, p_action: body.action, p_data: body.data,
    });
    return error ? responseError(error.code, error.message) : NextResponse.json(data);
  } catch {
    return responseError();
  }
}
