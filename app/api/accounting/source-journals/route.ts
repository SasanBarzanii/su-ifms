import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { validateGeneralLedgerDateRange } from "@/src/lib/general-ledger";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";
import { isSourceKind } from "@/src/lib/source-journals";
import { createClient } from "@/src/lib/supabase-server";

const pageSize = 50;

function errorResponse(code: string | undefined, message: string | undefined) {
  if (code === "42501") return NextResponse.json({ error: "source_forbidden" }, { status: 403 });
  if (code === "P0002") return NextResponse.json({ error: "source_missing" }, { status: 404 });
  if (code === "22023" || code === "23514") {
    const error = message?.startsWith("source_") ? message : "source_failure";
    return NextResponse.json({ error }, { status: 422 });
  }
  return NextResponse.json({ error: "source_failure" }, { status: 500 });
}

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("accounting", "view"))) return errorResponse("42501", undefined);
    const query = new URL(request.url).searchParams;
    const kind = query.get("kind");
    const start = query.get("start");
    const end = query.get("end");
    const page = Number(query.get("page") ?? "1");
    if (!isSourceKind(kind) || !start || !end || validateGeneralLedgerDateRange(start, end).error
      || !Number.isInteger(page) || page < 1 || page > 2001) {
      return NextResponse.json({ error: "source_date_range" }, { status: 400 });
    }

    const supabase = await createClient();
    const { data, error } = await supabase.rpc("reconcile_source_journals", {
      p_kind: kind, p_start: start, p_end: end, p_offset: (page - 1) * pageSize,
    });
    if (error || !Array.isArray(data)) return errorResponse(error?.code, error?.message);
    return NextResponse.json({ rows: data.slice(0, pageSize), has_more: data.length > pageSize });
  } catch {
    return errorResponse(undefined, undefined);
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("accounting", "create"))) return errorResponse("42501", undefined);
    const body = await request.json().catch(() => null);
    const date = body?.journal_date;
    if (!isSourceKind(body?.kind) || typeof body.event_id !== "string" || !UUID_REGEX.test(body.event_id)
      || (date != null && (typeof date !== "string" || validateGeneralLedgerDateRange(date, date).error))) {
      return NextResponse.json({ error: "source_invalid" }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("generate_source_journal", {
      p_kind: body.kind, p_event_id: body.event_id, p_journal_date: date ?? null,
    });
    if (error || typeof data !== "string") return errorResponse(error?.code, error?.message);
    return NextResponse.json({ journal_id: data });
  } catch {
    return errorResponse(undefined, undefined);
  }
}
