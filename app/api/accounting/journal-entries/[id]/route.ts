import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

type RouteContext = {
  params: Promise<{ id: string }>;
};

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function GET(
  _request: NextRequest,
  context: RouteContext
) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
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

    const supabase = await createClient();
    const { data: entry, error } = await supabase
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
        reversal_of_id,
        reversal_reason,
        journal_entry_lines (
          id,
          line_number,
          description,
          debit:debit::text,
          credit:credit::text,
          chart_of_accounts (
            id,
            account_code,
            account_name,
            account_name_ku,
            account_name_ar
          )
        )
      `)
      .eq("id", id)
      .maybeSingle();

    if (error) {
      console.error("Journal entry details database error:");
      return NextResponse.json(
        { error: "Unable to retrieve journal entry details." },
        { status: 500 }
      );
    }

    if (!entry) {
      return NextResponse.json(
        { error: "Journal entry not found." },
        { status: 404 }
      );
    }

    const { data: reversal, error: reversalError } = await supabase
      .from("journal_entries")
      .select("id")
      .eq("reversal_of_id", id)
      .maybeSingle();
    if (reversalError) {
      console.error("Journal correction lookup failed.");
      return NextResponse.json({ error: "Unable to retrieve journal correction status." }, { status: 500 });
    }

    let period = null;

    if (entry.accounting_period_id) {
      const { data: periodData, error: periodError } = await supabase
        .from("accounting_periods")
        .select(
          "id, period_name, financial_year, start_date, end_date, status"
        )
        .eq("id", entry.accounting_period_id)
        .maybeSingle();

      if (periodError) {
        console.error("Journal entry period lookup error:");
        return NextResponse.json(
          { error: "Unable to retrieve the accounting period." },
          { status: 500 }
        );
      }

      period = periodData;
    }

    return NextResponse.json({
      success: true,
      entry,
      period,
      reversal_exists: Boolean(reversal),
    });
  } catch {
    console.error("Journal entry details API error:");
    return NextResponse.json(
      { error: "Unable to load journal entry details." },
      { status: 500 }
    );
  }
}
