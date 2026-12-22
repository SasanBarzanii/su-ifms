import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { createClient } from "@/src/lib/supabase-server";

type Context = { params: Promise<{ id: string }> };

function failure(code?: string, message?: string) {
  const status = code === "42501" ? 403 : code === "P0002" ? 404 : code === "23505" ? 409
    : code === "23514" || code?.startsWith("22") ? 422 : 500;
  return NextResponse.json({
    error: message?.startsWith("asset_") ? message : status === 422 ? "asset_invalid" : "asset_failure",
  }, { status });
}

export async function GET(_request: Request, context: Context) {
  try {
    if (!(await requirePermission("assets","view"))) return failure("42501","asset_forbidden");
    const { id } = await context.params;
    if (!UUID_REGEX.test(id)) return failure("22023");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("read_asset_lifecycle", { p_asset:id });
    return error ? failure(error.code,error.message) : NextResponse.json(data);
  } catch {
    return failure();
  }
}

export async function POST(request: Request, context: Context) {
  try {
    if (!(await requirePermission("assets","view"))) return failure("42501","asset_forbidden");
    const { id } = await context.params;
    const body = await request.json().catch(() => null);
    if (!UUID_REGEX.test(id) || !body) return failure("22023");
    const supabase = await createClient();
    if (body.action === "decide") {
      if (!UUID_REGEX.test(body.request_id ?? "") || !["approved","rejected"].includes(body.decision)
        || typeof body.reference !== "string" || !body.reference.trim() || body.reference.length > 200) return failure("22023");
      const { data,error } = await supabase.rpc("decide_asset_lifecycle", {
        p_asset:id,p_request:body.request_id,p_decision:body.decision,p_reference:body.reference,
      });
      return error ? failure(error.code,error.message) : NextResponse.json({ id:data });
    }
    if (!["capitalize","transfer","depreciate","dispose"].includes(body.action)
      || !UUID_REGEX.test(body.request_id ?? "") || typeof body.event_date !== "string" || !isIsoDate(body.event_date)) {
      return failure("22023");
    }
    const { data,error } = await supabase.rpc("request_asset_lifecycle", {
      p_asset:id,p_action:body.action,p_payload:body,
    });
    return error ? failure(error.code,error.message) : NextResponse.json({ id:data }, { status:201 });
  } catch {
    return failure();
  }
}
