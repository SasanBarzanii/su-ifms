import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

type RouteContext = {
  params: Promise<{ id: string }>;
};

type AuditHistoryRecord = {
  action: string;
  table_name: string;
  record_id: string;
  description: string | null;
  created_at: string;
};

function presentAuditRecord(record: AuditHistoryRecord): AuditHistoryRecord {
  return {
    action: record.action,
    table_name: record.table_name,
    record_id: record.record_id,
    description: record.description,
    created_at: record.created_at,
  };
}

export async function GET(_request: Request, context: RouteContext) {
  try {
    const canViewJournals = await requirePermission("accounting", "view");

    if (!canViewJournals) {
      return NextResponse.json(
        { error: "You do not have permission to view journal entries." },
        { status: 403 }
      );
    }

    const { id } = await context.params;

    if (!UUID_REGEX.test(id)) {
      return NextResponse.json(
        { error: "Invalid journal entry ID." },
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
    const { data: entry, error: entryError } = await supabase
      .from("journal_entries")
      .select("id, journal_entry_lines(id)")
      .eq("id", id)
      .maybeSingle();

    if (entryError) {
      console.error("Journal audit history entry lookup failed.");

      return NextResponse.json(
        { error: "Unable to retrieve journal audit history." },
        { status: 500 }
      );
    }

    if (!entry) {
      return NextResponse.json(
        { error: "Journal entry not found." },
        { status: 404 }
      );
    }

    const { data: headerRecords, error: headerError } = await supabase
      .from("audit_logs")
      .select("action, table_name, record_id, description, created_at")
      .eq("module", "accounting")
      .eq("table_name", "journal_entries")
      .eq("record_id", id)
      .order("created_at", { ascending: false })
      .limit(50);

    if (headerError) {
      console.error("Journal header audit history query failed.");

      return NextResponse.json(
        { error: "Unable to retrieve journal audit history." },
        { status: 500 }
      );
    }

    const lineIds = entry.journal_entry_lines.map((line) => line.id);
    let lineRecords: AuditHistoryRecord[] = [];

    if (lineIds.length > 0) {
      const { data, error } = await supabase
        .from("audit_logs")
        .select("action, table_name, record_id, description, created_at")
        .eq("module", "accounting")
        .eq("table_name", "journal_entry_lines")
        .in("record_id", lineIds)
        .order("created_at", { ascending: false })
        .limit(50);

      if (error) {
        console.error("Journal line audit history query failed.");

        return NextResponse.json(
          { error: "Unable to retrieve journal audit history." },
          { status: 500 }
        );
      }

      lineRecords = data ?? [];
    }

    const auditHistory = [
      ...(headerRecords ?? []),
      ...lineRecords,
    ]
      .sort((left, right) => right.created_at.localeCompare(left.created_at))
      .slice(0, 50)
      .map(presentAuditRecord);

    return NextResponse.json({
      success: true,
      audit_history: auditHistory,
      audit_history_available: true,
    });
  } catch {
    console.error("Journal audit history API failed.");

    return NextResponse.json(
      { error: "Unable to retrieve journal audit history." },
      { status: 500 }
    );
  }
}
