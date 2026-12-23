import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const isUuid = (value: unknown): value is string => typeof value === "string" && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);
const isText = (value: unknown, max: number): value is string => typeof value === "string" && value.trim().length > 0 && value.trim().length <= max;
const isDate = (v: unknown): v is string => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(Date.parse(v + "T00:00:00Z")) && new Date(v + "T00:00:00Z").toISOString().slice(0, 10) === v;

const actions = { request: "request_recovery", approve: "approve_recovery", reject: "approve_recovery", confirm: "confirm_recovery", journal: "create" } as const;
type Action = keyof typeof actions;
const canView = async () => await requirePermission("student_grants", "view") && await requirePermission("student_finance", "view");
const failure = (code?: string) => {
  const errors: Record<string, [number, string]> = {
    "42501": [403, "forbidden"],
    "22023": [400, "invalid"],
    "23505": [409, "duplicate"],
    "23514": [409, "review"],
    P0002: [404, "not_found"],
    "40001": [409, "retry"],
  };
  const [status, error] = errors[code ?? ""] ?? [500, "unavailable"];
  return NextResponse.json({ error }, { status });
};

export async function GET(request: Request) {
  try {
    if (!await canView()) return failure("42501");
    const page = new URL(request.url).searchParams.get("page") ?? "0";
    if (!/^\d{1,6}$/.test(page)) return failure("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("list_student_grant_recoveries", { p_limit: 51, p_offset: Number(page) * 50 });
    if (error) return failure(error.code);
    const records = Array.isArray(data) ? data : [];
    return NextResponse.json({ records: records.slice(0, 50), more: records.length > 50 });
  } catch { return failure(); }
}

export async function POST(request: Request) {
  try {
    if (!await canView()) return failure("42501");
    let body: Record<string, unknown>;
    try { body = await request.json(); } catch { return failure("22023"); }
    if (!body || typeof body !== "object" || typeof body.action !== "string" || !Object.hasOwn(actions, body.action) || !isUuid(body.id)) return failure("22023");
    const action = body.action as Action;
    if (action === "journal") {
      if (!(await requirePermission("accounting", "view")) || !(await requirePermission("accounting", "create"))) return failure("42501");
      if (!isDate(body.date)) return failure("22023");
      const supabase = await createClient();
      const { data, error } = await supabase.rpc("generate_student_grant_recovery_journal", { p_recovery_id: body.id, p_journal_date: body.date });
      if(error?.message==="GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED") return NextResponse.json({error:"payment_evidence_review_required"},{status:409});
      return error ? failure(error.code) : NextResponse.json({ id: data });
    }
    if (!await requirePermission("student_grants", actions[action])) return failure("42501");
    if (!isText(body.reference, 120) || (action === "confirm" && !isDate(body.date)) ||
      (action === "request" && (!isText(body.reason, 1000) || (body.mode!==undefined&&body.mode!=="cash_recovery"&&body.mode!=="record_void") || typeof body.amount !== "string" ||
      !/^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(body.amount) || !/[1-9]/.test(body.amount)))) return failure("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("transition_student_grant_correction", {
      p_action: action,
      p_id: body.id,
      p_amount: action === "request" ? body.amount : null,
      p_reason: action === "request" ? body.reason : null,
      p_reference: body.reference.trim(),
      p_recovered_on: action === "confirm" ? body.date : null,
      p_mode: action === "request" ? body.mode ?? "cash_recovery" : null,
    });
    if(error?.message==="GRANT_RECOVERY_ORIGINAL_FUNDING_UNRESOLVED") return NextResponse.json({error:"funding_unresolved"},{status:409});
    if(error?.message==="GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED") return NextResponse.json({error:"payment_evidence_review_required"},{status:409});
    if(error?.message==="GRANT_RECORD_VOID_NOT_AUTHORIZED") return NextResponse.json({error:"void_not_authorized"},{status:409});
    return error ? failure(error.code) : NextResponse.json({ id: data });
  } catch { return failure(); }
}
