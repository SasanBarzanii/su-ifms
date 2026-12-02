
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

export async function GET() {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view journal entries." },
        { status: 403 }
      );
    }

    const supabase = await createClient();

    const { data, error } = await supabase
      .from("journal_entries")
      .select(`
        id,
        entry_number,
        entry_date,
        description,
        reference_number,
        status,
        created_at,
        posted_at,
        accounting_period_id,
        journal_entry_lines (
          id,
          line_number,
          description,
          debit,
          credit,
          chart_of_accounts (
            account_code,
            account_name,
            account_name_ku,
            account_name_ar
          )
        )
      `)
      .order("entry_date", { ascending: false })
      .order("created_at", { ascending: false })
      .limit(100);

    if (error) {
      console.error("Journal Entries database error:", error);

      return NextResponse.json(
        { error: "Unable to retrieve journal entries." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      count: data?.length ?? 0,
      entries: data ?? [],
    });
  } catch (error) {
    console.error("Journal Entries API error:", error);

    return NextResponse.json(
      { error: "Unable to access journal entries." },
      { status: 500 }
    );
  }
}
