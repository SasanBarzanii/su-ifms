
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

export async function POST(request: Request) {
  try {
    const allowed = await requirePermission("accounting", "create");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to create journal entries." },
        { status: 403 }
      );
    }

    const body = await request.json();

    const {
      entry_date,
      description,
      reference_number,
      accounting_period_id,
      lines,
    } = body;

    if (
      typeof entry_date !== "string" ||
      !/^\d{4}-\d{2}-\d{2}$/.test(entry_date) ||
      typeof description !== "string" ||
      !description.trim() ||
      !Array.isArray(lines)
    ) {
      return NextResponse.json(
        { error: "Please provide a valid date, description, and journal lines." },
        { status: 400 }
      );
    }

    if (
      accounting_period_id !== null &&
      accounting_period_id !== undefined &&
      typeof accounting_period_id !== "string"
    ) {
      return NextResponse.json(
        { error: "Invalid accounting period." },
        { status: 400 }
      );
    }

    if (
      reference_number !== null &&
      reference_number !== undefined &&
      typeof reference_number !== "string"
    ) {
      return NextResponse.json(
        { error: "Invalid reference number." },
        { status: 400 }
      );
    }

    if (
      lines.length < 2 ||
      lines.some(
        (line: unknown) =>
          typeof line !== "object" ||
          line === null ||
          Array.isArray(line)
      )
    ) {
      return NextResponse.json(
        { error: "At least two valid journal lines are required." },
        { status: 400 }
      );
    }

    const supabase = await createClient();

    const { data, error } = await supabase.rpc("create_journal_entry", {
      p_entry_date: entry_date,
      p_description: description.trim(),
      p_reference_number: reference_number ?? null,
      p_accounting_period_id: accounting_period_id ?? null,
      p_lines: lines,
    });

    if (error) {
      console.error("Journal creation database error:", error);

      return NextResponse.json(
        { error: error.message || "Unable to create journal entry." },
        { status: 400 }
      );
    }

    return NextResponse.json(
      {
        success: true,
        message: "Journal entry saved as draft.",
        journal_entry_id: data,
      },
      { status: 201 }
    );
  } catch (error) {
    console.error("Journal creation API error:", error);

    return NextResponse.json(
      { error: "Unable to process journal entry." },
      { status: 500 }
    );
  }
}
