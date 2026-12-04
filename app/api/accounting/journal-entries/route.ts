
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {
  UUID_REGEX,
  validateAccountingPeriod,
  validateJournalAccounts,
  validateJournalEntryBody,
} from "@/src/lib/journal-entry-validation";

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

    let body: unknown;

    try {
      body = await request.json();
    } catch {
      return NextResponse.json(
        { error: "Invalid request body." },
        { status: 400 }
      );
    }

    const validation = validateJournalEntryBody(body);

    if (validation.error || !validation.data) {
      return NextResponse.json(
        { error: validation.error ?? "Invalid journal entry." },
        { status: 400 }
      );
    }

    const {
      entry_date,
      description,
      reference_number,
      accounting_period_id,
      lines,
    } = validation.data;

    const supabase = await createClient();

    const accountIds = Array.from(
      new Set(lines.map((line) => line.account_id))
    );

    const { data: accounts, error: accountsError } = await supabase
      .from("chart_of_accounts")
      .select("id, is_active, is_postable")
      .in("id", accountIds);

    if (accountsError) {
      console.error("Journal entry account validation error:", accountsError);
      return NextResponse.json(
        { error: "Unable to validate journal accounts." },
        { status: 500 }
      );
    }

    const accountError = validateJournalAccounts(accountIds, accounts);

    if (accountError) {
      return NextResponse.json(
        { error: accountError },
        { status: 400 }
      );
    }

    if (accounting_period_id) {
      if (!UUID_REGEX.test(accounting_period_id)) {
        return NextResponse.json(
          { error: "Invalid accounting period." },
          { status: 400 }
        );
      }

      const { data: period, error: periodError } = await supabase
        .from("accounting_periods")
        .select("id, status, start_date, end_date")
        .eq("id", accounting_period_id)
        .maybeSingle();

      if (periodError) {
        console.error("Journal entry period validation error:", periodError);
        return NextResponse.json(
          { error: "Unable to validate the accounting period." },
          { status: 500 }
        );
      }

      const periodValidationError = validateAccountingPeriod(
        entry_date,
        period
      );

      if (periodValidationError) {
        return NextResponse.json(
          { error: periodValidationError },
          { status: 400 }
        );
      }
    }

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
        {
          error:
            "Unable to create journal entry. Check the entry details and accounting period.",
        },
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
