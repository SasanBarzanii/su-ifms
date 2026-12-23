
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { readJournalRegisterQuery, displayJournalRegisterTotal } from "@/src/lib/journal-register";
import {
  UUID_REGEX,
  validateAccountingPeriod,
  validateJournalAccounts,
  validateJournalEntryBody,
} from "@/src/lib/journal-entry-validation";

const privateHeaders = { "Cache-Control": "private, no-store, max-age=0", "X-Content-Type-Options": "nosniff" };

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("accounting", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view journal entries." },
        { status: 403, headers: privateHeaders });
    }
    const query = readJournalRegisterQuery(request.url);
    if (!query) return NextResponse.json({ error: "Invalid journal register filter or pagination." },
      { status: 400, headers: privateHeaders });
    const offset = (query.page - 1) * query.pageSize;
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("get_journal_register_page", {
      p_search: query.search || null,
      p_status: query.status || null,
      p_limit: query.pageSize,
      p_offset: offset,
    });
    if (error?.code === "42501") return NextResponse.json({ error: "You do not have permission to view journal entries." },
      { status: 403, headers: privateHeaders });
    if (error?.code === "22023") return NextResponse.json({ error: "Invalid journal register filter or pagination." },
      { status: 400, headers: privateHeaders });
    if (error || !data || !Array.isArray(data.entries) || !Number.isSafeInteger(data.total)
      || data.total < 0 || data.entries.length !== Math.max(0, Math.min(query.pageSize, data.total - offset))
      || typeof data.debit_total !== "string" || displayJournalRegisterTotal(data.debit_total) === null
      || typeof data.credit_total !== "string" || displayJournalRegisterTotal(data.credit_total) === null) {
      return NextResponse.json({ error: "Unable to retrieve journal entries." },
        { status: 500, headers: privateHeaders });
    }
    return NextResponse.json({
      success: true,
      count: data.total,
      total: data.total,
      page: query.page,
      page_size: query.pageSize,
      has_more: offset + data.entries.length < data.total,
      debit_total: data.debit_total,
      credit_total: data.credit_total,
      entries: data.entries,
    }, { headers: privateHeaders });
  } catch {
    console.error("Journal Entries API error:");
    return NextResponse.json({ error: "Unable to access journal entries." },
      { status: 500, headers: privateHeaders });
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
    const requestId = request.headers.get("idempotency-key");
    if (!requestId || !UUID_REGEX.test(requestId)) {
      return NextResponse.json(
        { error: "A valid Idempotency-Key UUID header is required." },
        { status: 400 }
      );
    }

    const supabase = await createClient();

    const accountIds = Array.from(
      new Set(lines.map((line) => line.account_id))
    );

    const { data: accounts, error: accountsError } = await supabase
      .from("chart_of_accounts")
      .select("id, is_active, is_postable")
      .in("id", accountIds);

    if (accountsError) {
      console.error("Journal entry account validation error:");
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
        console.error("Journal entry period validation error:");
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
      p_request_id: requestId.toLowerCase(),
    });

    if (error) {
      console.error("Journal creation database error:");

      return NextResponse.json(
        {
          error:
            "Unable to create journal entry. Check the entry details and accounting period.",
        },
        { status: 400 }
      );
    }

    const result = data as { journal_entry_id?: unknown; replayed?: unknown } | null;
    if (
      !result || typeof result.journal_entry_id !== "string" ||
      typeof result.replayed !== "boolean"
    ) {
      console.error("Journal creation returned an invalid RPC result:");
      return NextResponse.json(
        { error: "Unable to confirm the journal entry result." },
        { status: 500 }
      );
    }

    return NextResponse.json(
      {
        success: true,
        message: result.replayed
          ? "The original journal draft was returned for this repeated request."
          : "Journal entry saved as draft.",
        journal_entry_id: result.journal_entry_id,
        replayed: result.replayed,
      },
      { status: result.replayed ? 200 : 201 }
    );
  } catch {
    console.error("Journal creation API error:");

    return NextResponse.json(
      { error: "Unable to process journal entry." },
      { status: 500 }
    );
  }
}
