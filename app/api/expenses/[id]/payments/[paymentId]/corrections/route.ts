import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

type Context = { params: Promise<{ id: string; paymentId: string }> };
const correctionsPerPage = 50;
const actions = {
  request: "request_correction",
  approve: "decide_correction",
  reject: "decide_correction",
  record: "record_correction",
  confirm: "confirm_correction",
  fail: "confirm_correction",
  journal: "view",
  replace: "pay",
} as const;
const visibleErrors = new Set([
  "expense_correction_forbidden", "expense_correction_missing", "expense_correction_invalid",
  "expense_correction_requires_settlement", "expense_correction_conflict", "expense_correction_policy",
  "expense_correction_limit", "expense_correction_independent", "expense_correction_transition",
  "expense_correction_budget", "expense_correction_original_journal", "expense_correction_precision",
  "expense_correction_period", "expense_payment_invalid", "expense_payment_duplicate", "expense_payment_balance",
  "expense_policy_required",
]);
const replyError = (error: string, status: number) => NextResponse.json({ error }, { status });
const safeDate = (value: unknown): value is string =>
  typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value) && Number.isFinite(Date.parse(value))
  && new Date(value).toISOString().slice(0, 10) === value;
const money = (value: unknown): value is string =>
  typeof value === "string" && /^(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?$/.test(value) && /[1-9]/.test(value);
const trimmed = (value: unknown, length: number): value is string =>
  typeof value === "string" && !!value.trim() && value.trim().length <= length;
const uuid = (value: unknown): value is string => typeof value === "string" && UUID_REGEX.test(value);
const mapError = ({ code, message }: { code: string; message: string }) => {
  if (code === "40001") return replyError("expense_transaction_retry", 409);
  const status = code === "42501" ? 403 : code === "P0002" ? 404 : code === "22023" ? 400
    : code === "23505" || code === "23514" ? 409 : 500;
  const generic = status === 403 ? "expense_correction_forbidden" : status === 404 ? "expense_correction_missing"
    : status === 409 ? "expense_correction_conflict" : "expense_correction_failure";
  return replyError(visibleErrors.has(message) ? message : generic, status);
};

export async function GET(request: Request, { params }: Context) {
  try {
    if (!(await requirePermission("expenses", "view"))) return replyError("expense_correction_forbidden", 403);
    const { id, paymentId } = await params;
    const page = new URL(request.url).searchParams.get("offset") ?? "0";
    if (!uuid(id) || !uuid(paymentId) || !/^\d{1,6}$/.test(page) || Number(page) > 100000) {
      return replyError("expense_correction_invalid", 400);
    }
    const client = await createClient();
    const offset = Number(page);
    const { data, error } = await client.rpc("read_expense_corrections", { p_expense: id, p_payment: paymentId, p_offset: offset });
    if (error) return mapError(error);
    if (!Array.isArray(data?.corrections)) return replyError("expense_correction_failure", 500);
    return NextResponse.json({ ...data, corrections: data.corrections.slice(0, correctionsPerPage),
      next_offset: data.corrections.length > correctionsPerPage ? offset + correctionsPerPage : null });
  } catch {
    return replyError("expense_correction_failure", 500);
  }
}

export async function POST(request: Request, { params }: Context) {
  try {
    const { id, paymentId } = await params;
    const input = await request.json().catch(() => null);
    const action = input?.action;
    if (!uuid(id) || !uuid(paymentId) || typeof action !== "string" || !Object.hasOwn(actions, action)) {
      return replyError("expense_correction_invalid", 400);
    }
    const permission = actions[action as keyof typeof actions];
    if (!(await requirePermission("expenses", "view"))
      || (permission !== "view" && !(await requirePermission("expenses", permission)))
      || (action === "journal" && (!(await requirePermission("accounting", "view")) || !(await requirePermission("accounting", "create"))))) {
      return replyError("expense_correction_forbidden", 403);
    }
    if (action !== "request" && !uuid(input.correction_id)) return replyError("expense_correction_invalid", 400);
    let rpc: string;
    const args: Record<string, unknown> = { p_expense: id, p_payment: paymentId };
    if (action === "journal") {
      if (input.effective_on && !safeDate(input.effective_on)) return replyError("expense_correction_invalid", 400);
      rpc = "generate_expense_correction_journals";
      args.p_correction = input.correction_id;
      args.p_date = input.effective_on || null;
    } else if (action === "replace") {
      if (!money(input.amount) || !safeDate(input.effective_on) || !/^[A-Z]{3}$/.test(input.currency)
           || !trimmed(input.method, 80) || !trimmed(input.reference, 100)) return replyError("expense_correction_invalid", 400);
      rpc = "record_expense_replacement_payment";
      delete args.p_payment;
      Object.assign(args, { p_original_payment: paymentId, p_correction: input.correction_id, p_amount: input.amount,
        p_currency: input.currency, p_payment_date: input.effective_on, p_method: input.method.trim(), p_reference: input.reference.trim() });
    } else {
      if (!trimmed(input.reference, 160)) return replyError("expense_correction_invalid", 400);
      const payload: Record<string, unknown> = { reference: input.reference.trim() };
      if (action === "request") {
        if (!money(input.amount) || !uuid(input.request_key) || !trimmed(input.reason, 500)
          || !["recovery", "reissue"].includes(input.mode)) return replyError("expense_correction_invalid", 400);
        Object.assign(payload, { amount: input.amount, request_key: input.request_key, reason: input.reason.trim(), mode: input.mode });
      } else {
        payload.correction_id = input.correction_id;
        if (["record", "confirm", "fail"].includes(action)) {
          if (!safeDate(input.effective_on)) return replyError("expense_correction_invalid", 400);
          payload.effective_on = input.effective_on;
        }
      }
      rpc = "change_expense_correction";
      Object.assign(args, { p_action: action, p_input: payload });
    }
    const client = await createClient();
    const { data, error } = await client.rpc(rpc, args);
    if (error) return mapError(error);
    return NextResponse.json({ result: data }, { status: action === "request" ? 201 : 200 });
  } catch {
    return replyError("expense_correction_failure", 500);
  }
}
