import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

const DATE_PATTERN = /^\\d{4}-\\d{2}-\\d{2}$/;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function validDate(value: string | null) {
  if (!value || !DATE_PATTERN.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("audit", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view audit records." }, { status: 403 });
    }

    const params = new URL(request.url).searchParams;
    const pageRaw = params.get("page") ?? "1";
    const pageSizeRaw = params.get("page_size") ?? "25";
    if (!/^\\d{1,6}$/.test(pageRaw) || !/^\\d{1,3}$/.test(pageSizeRaw)) {
      return NextResponse.json({ error: "Invalid audit pagination." }, { status: 400 });
    }
    const page = Number(pageRaw);
    const pageSize = Number(pageSizeRaw);
    if (!Number.isSafeInteger(page) || page < 1 || page > 10000 || ![25, 50].includes(pageSize)) {
      return NextResponse.json({ error: "Invalid audit pagination." }, { status: 400 });
    }

    const moduleFilter = params.get("module");
    const action = params.get("action");
    const table = params.get("table");
    const recordId = params.get("record_id");
    const actorId = params.get("actor_id");
    const from = params.get("from");
    const to = params.get("to");

    if ((moduleFilter && !/^[a-z][a-z0-9_]{0,39}$/.test(moduleFilter)) ||
        (action && (action.length > 80 || !/^[A-Za-z0-9_. -]+$/.test(action))) ||
        (table && !/^[a-z][a-z0-9_]{0,62}$/.test(table)) ||
        (recordId && recordId.length > 100) ||
        (actorId && !UUID_PATTERN.test(actorId)) ||
        (from && !validDate(from)) || (to && !validDate(to)) ||
        (from && to && from > to) || to === "9999-12-31") {
      return NextResponse.json({ error: "One or more audit filters are invalid." }, { status: 400 });
    }

    const supabase = await createClient();
    const start = (page - 1) * pageSize;
    let query = supabase
      .from("audit_logs")
      .select("id,user_id,action,module,table_name,record_id,description,created_at", { count: "exact" });

    if (moduleFilter) query = query.eq("module", moduleFilter);
    if (action) query = query.eq("action", action);
    if (table) query = query.eq("table_name", table);
    if (recordId) query = query.eq("record_id", recordId);
    if (actorId) query = query.eq("user_id", actorId);
    if (from) query = query.gte("created_at", `${from}T00:00:00.000Z`);
    if (to) query = query.lt("created_at", new Date(new Date(`${to}T00:00:00.000Z`).getTime() + 86400000).toISOString());

    const { data, error, count } = await query
      .order("created_at", { ascending: false })
      .order("id", { ascending: false })
      .range(start, start + pageSize - 1);
    if (error) {
      console.error("Audit register query failed.");
      return NextResponse.json({ error: "Unable to retrieve audit records." }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      records: (data ?? []).map((row) => ({
        id: row.id,
        user_id: row.user_id,
        action: row.action,
        module: row.module,
        table_name: row.table_name,
        record_id: row.record_id,
        description: row.description,
        created_at: row.created_at,
      })),
      page,
      page_size: pageSize,
      total: count ?? 0,
    });
  } catch {
    console.error("Audit register API failed.");
    return NextResponse.json({ error: "Unable to retrieve audit records." }, { status: 500 });
  }
}
