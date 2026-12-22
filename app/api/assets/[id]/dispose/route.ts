import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;
const MONEY_PATTERN = /^(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?$/;

function validDate(value: unknown): value is string {
  if (typeof value !== "string" || !DATE_PATTERN.test(value)) return false;
  const date = new Date(value + "T00:00:00Z");
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

export async function POST(request: Request, context: { params: Promise<{ id: string }> }) {
  try {
    if (!(await requirePermission("assets", "dispose"))) {
      return NextResponse.json({ error: "You do not have permission to dispose of fixed assets." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) {
      return NextResponse.json({ error: "A valid asset identifier is required." }, { status: 400 });
    }
    const body = await request.json();
    if (!validDate(body?.disposal_date) || typeof body?.proceeds !== "string" ||
        !MONEY_PATTERN.test(body.proceeds) || body.proceeds.startsWith("-") ||
        typeof body?.reason !== "string" || body.reason.trim().length < 1 || body.reason.length > 2000) {
      return NextResponse.json({ error: "Enter a valid disposal date, proceeds amount, and reason." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("request_asset_lifecycle", {
      p_asset: id.toLowerCase(), p_action: "dispose",
      p_payload: { event_date: body.disposal_date, proceeds: body.proceeds, reason: body.reason.trim(),
        evidence: body.evidence ?? null, request_id: body.request_id ?? crypto.randomUUID() },
    });
    if (error) {
      if (error.code === "P0002") return NextResponse.json({ error: "Fixed asset not found." }, { status: 404 });
      if (error.code === "22023" || error.code === "23514") return NextResponse.json({ error: error.message }, { status: 400 });
      if (error.code === "23505") return NextResponse.json({ error: error.message }, { status: 409 });
      if (error.code === "42501") return NextResponse.json({ error: "You do not have permission to dispose of this asset." }, { status: 403 });
      console.error("Fixed asset disposal failed.");
      return NextResponse.json({ error: "Unable to dispose of the fixed asset." }, { status: 500 });
    }
    return NextResponse.json({ success: true, request_id: data }, { status: 202 });
  } catch {
    return NextResponse.json({ error: "Unable to dispose of the fixed asset." }, { status: 500 });
  }
}
