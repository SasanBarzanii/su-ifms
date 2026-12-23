import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

export async function GET(_request: Request, context: { params: Promise<{ id: string }> }) {
  try {
    if (!(await requirePermission("assets", "view")) || !(await requirePermission("assets", "view_audit")) || !(await requirePermission("audit", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view fixed asset audit history." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) {
      return NextResponse.json({ error: "A valid asset identifier is required." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("audit_record_snapshots", { p_kind: "asset", p_record_id: id });
    if (error?.code === "42501") return NextResponse.json({ error: "You do not have permission to view fixed asset audit history." }, { status: 403 });
    if (error) {
      console.error("Fixed asset audit history query failed.");
      return NextResponse.json({ error: "Unable to retrieve fixed asset audit history." }, { status: 500 });
    }
    return NextResponse.json({ success: true, audit_history: data ?? [] }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return NextResponse.json({ error: "Unable to load fixed asset audit history." }, { status: 500 });
  }
}
