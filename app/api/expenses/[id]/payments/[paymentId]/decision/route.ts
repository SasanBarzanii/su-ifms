import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

type Context = { params: Promise<{ id: string; paymentId: string }> };

export async function POST(request: Request, context: Context) {
  try {
    if (!(await requirePermission("expenses", "confirm_payment"))) {
      return NextResponse.json({ error: "expense_forbidden" }, { status: 403 });
    }
    const { id, paymentId } = await context.params;
    const body = await request.json().catch(() => null);
    if (!UUID_REGEX.test(id) || !UUID_REGEX.test(paymentId) || !["confirmed","failed"].includes(body?.decision)
      || typeof body.reference !== "string" || !body.reference.trim() || body.reference.length > 160) {
      return NextResponse.json({ error: "expense_payment_invalid" }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("decide_expense_payment", {
      p_expense: id, p_payment: paymentId, p_decision: body.decision, p_reference: body.reference,
    });
    if (error) {
      if (error.code === "40001") return NextResponse.json({ error: "expense_transaction_retry" }, { status: 409 });
      const status = error.code === "42501" ? 403 : error.code === "P0002" ? 404 : error.code === "23505" ? 409 : 500;
      return NextResponse.json({ error: error.message.startsWith("expense_") ? error.message : "expense_failure" }, { status });
    }
    return NextResponse.json({ payment_id: data });
  } catch {
    return NextResponse.json({ error: "expense_failure" }, { status: 500 });
  }
}
