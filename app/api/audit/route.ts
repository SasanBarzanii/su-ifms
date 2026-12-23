import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;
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
    if (!/^\d{1,9}$/.test(pageRaw) || !/^\d{1,3}$/.test(pageSizeRaw)) {
      return NextResponse.json({ error: "Invalid audit pagination." }, { status: 400 });
    }
    const page = Number(pageRaw);
    const pageSize = Number(pageSizeRaw);
    if (!Number.isSafeInteger(page) || page < 1 || (page - 1) * pageSize > 2_147_483_647 || ![25, 50].includes(pageSize)) {
      return NextResponse.json({ error: "Invalid audit pagination." }, { status: 400 });
    }

    const scope = params.get("scope") ?? "all";
    const search = params.get("q")?.trim() || null;
    const moduleFilter = params.get("module") || null;
    const action = params.get("action") || null;
    const table = params.get("table") || null;
    const recordId = params.get("record_id") || null;
    const actorId = params.get("actor_id") || null;
    const from = params.get("from") || null;
    const to = params.get("to") || null;

    if ((scope !== "all" && scope !== "administration") || (search && search.length > 150) ||
        (scope === "administration" && moduleFilter && moduleFilter !== "settings_users" && moduleFilter !== "policy_settings") ||
        (moduleFilter && !/^[a-z][a-z0-9_]{0,49}$/.test(moduleFilter)) ||
        (action && (action.length > 50 || !/^[A-Za-z0-9_. -]+$/.test(action))) ||
        (table && !/^[a-z][a-z0-9_]{0,99}$/.test(table)) ||
        (recordId && !UUID_PATTERN.test(recordId)) ||
        (actorId && !UUID_PATTERN.test(actorId)) ||
        (from && !validDate(from)) || (to && !validDate(to)) ||
        (from && to && from > to) || to === "9999-12-31") {
      return NextResponse.json({ error: "One or more audit filters are invalid." }, { status: 400 });
    }

    const supabase = await createClient();
    const { data, error } = await supabase.rpc("audit_register_page", {
      p_scope: scope, p_offset: (page - 1) * pageSize, p_limit: pageSize, p_search: search,
      p_module: moduleFilter, p_action: action, p_table: table, p_record_id: recordId,
      p_actor_id: actorId, p_from: from, p_to: to,
    });
    if (error?.code === "42501") return NextResponse.json({ error: "You do not have permission to view audit records." }, { status: 403 });
    if (error?.code === "22023") return NextResponse.json({ error: "One or more audit filters are invalid." }, { status: 400 });
    if (error || !data || !Array.isArray(data.records) || !Array.isArray(data.modules)) {
      console.error("Audit register query failed.");
      return NextResponse.json({ error: "Unable to retrieve audit records." }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      records: data.records.map((row: Record<string, unknown>) => ({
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
      total: data.total ?? 0,
      modules: data.modules,
    }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    console.error("Audit register API failed.");
    return NextResponse.json({ error: "Unable to retrieve audit records." }, { status: 500 });
  }
}
