import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

type RouteContext = {
  params: Promise<{ id: string }>;
};

export async function GET(_request: Request, context: RouteContext) {
  try {
    const canViewPeriods = await requirePermission("accounting", "view");

    if (!canViewPeriods) {
      return NextResponse.json(
        { error: "You do not have permission to view accounting periods." },
        { status: 403 }
      );
    }

    const { id } = await context.params;

    if (!id.trim() || id !== id.trim()) {
      return NextResponse.json(
        { error: "Invalid accounting period ID." },
        { status: 400 }
      );
    }

    const canViewAudit = await requirePermission("audit", "view");

    if (!canViewAudit) {
      return NextResponse.json({
        success: true,
        audit_history: null,
        audit_history_available: false,
      });
    }

    const supabase = await createClient();
    const { data, error } = await supabase
      .from("audit_logs")
      .select("action, description, created_at")
      .eq("module", "accounting")
      .eq("table_name", "accounting_periods")
      .eq("record_id", id)
      .order("created_at", { ascending: false })
      .limit(50);

    if (error) {
      console.error("Accounting period audit history query failed.");

      return NextResponse.json(
        { error: "Unable to retrieve accounting period audit history." },
        { status: 500 }
      );
    }

    const auditHistory = (data ?? []).map((record) => ({
      action: record.action,
      description: record.description,
      created_at: record.created_at,
    }));

    return NextResponse.json({
      success: true,
      audit_history: auditHistory,
      audit_history_available: true,
    });
  } catch {
    console.error("Accounting period audit history API failed.");

    return NextResponse.json(
      { error: "Unable to retrieve accounting period audit history." },
      { status: 500 }
    );
  }
}
