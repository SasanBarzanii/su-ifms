import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import {
  formatMonetaryTotal,
  UUID_REGEX,
  validateAccountingPeriod,
} from "@/src/lib/journal-entry-validation";

type RouteContext = {
  params: Promise<{ id: string }>;
};

async function hasRequestBody(request: Request): Promise<boolean> {
  const reader = request.body?.getReader();

  if (!reader) return false;

  try {
    while (true) {
      const { done, value } = await reader.read();

      if (done) return false;
      if (value.byteLength > 0) {
        await reader.cancel();
        return true;
      }
    }
  } finally {
    reader.releaseLock();
  }
}

function conflict(message: string) {
  return NextResponse.json({ error: message }, { status: 409 });
}

export async function POST(request: Request, context: RouteContext) {
  try {
    const allowed = await requirePermission("accounting", "create");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to submit journal entries." },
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

    if (await hasRequestBody(request)) {
      return NextResponse.json(
        { error: "Submitting a journal entry does not accept a request body." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { data: entry, error: entryError } = await supabase
      .from("journal_entries")
      .select(`
        id,
        entry_date,
        status,
        approved_by,
        posted_at,
        accounting_period_id,
        journal_entry_lines (
          debit:debit::text,
          credit:credit::text
        )
      `)
      .eq("id", id)
      .maybeSingle();

    if (entryError) {
      console.error("Journal submission entry lookup failed.");
      return NextResponse.json(
        { error: "Unable to verify the journal entry for submission." },
        { status: 500 }
      );
    }

    if (!entry) {
      return NextResponse.json(
        { error: "Journal entry not found." },
        { status: 404 }
      );
    }

    if (
      entry.status !== "draft" ||
      entry.approved_by !== null ||
      entry.posted_at !== null
    ) {
      return conflict(
        "Only a Draft journal without approval or posting metadata can be submitted."
      );
    }

    if (
      !entry.accounting_period_id ||
      !UUID_REGEX.test(entry.accounting_period_id)
    ) {
      return conflict(
        "The journal must be assigned to an open accounting period."
      );
    }

    const { data: period, error: periodError } = await supabase
      .from("accounting_periods")
      .select("id, status, start_date, end_date")
      .eq("id", entry.accounting_period_id)
      .maybeSingle();

    if (periodError) {
      console.error("Journal submission period lookup failed.");
      return NextResponse.json(
        { error: "Unable to verify the journal accounting period." },
        { status: 500 }
      );
    }

    if (!period || validateAccountingPeriod(entry.entry_date, period)) {
      return conflict(
        "The journal must have a valid date in an open accounting period."
      );
    }

    const lines = entry.journal_entry_lines;

    if (lines.length < 2) {
      return conflict("The journal must contain at least two lines.");
    }

    const debitTotal = formatMonetaryTotal(
      lines.map((line) => line.debit)
    );
    const creditTotal = formatMonetaryTotal(
      lines.map((line) => line.credit)
    );

    if (
      debitTotal === null ||
      creditTotal === null ||
      debitTotal === "0.00" ||
      debitTotal !== creditTotal
    ) {
      return conflict(
        "The journal must have balanced positive debit and credit totals."
      );
    }

    const { data: submittedEntry, error: submissionError } = await supabase
      .from("journal_entries")
      .update({ status: "submitted" })
      .eq("id", id)
      .eq("status", "draft")
      .select("id, status, approved_by, posted_at")
      .maybeSingle();

    if (submissionError) {
      console.error("Journal submission database update failed.");
      return NextResponse.json(
        { error: "Unable to submit the journal entry." },
        { status: 500 }
      );
    }

    if (!submittedEntry) {
      return conflict(
        "The journal entry is no longer Draft and could not be submitted."
      );
    }

    if (
      submittedEntry.status !== "submitted" ||
      submittedEntry.approved_by !== null ||
      submittedEntry.posted_at !== null
    ) {
      console.error("Journal submission returned an invalid lifecycle state.");
      return NextResponse.json(
        { error: "Unable to submit the journal entry." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      message: "Journal entry submitted.",
    });
  } catch {
    console.error("Journal submission API failed.");
    return NextResponse.json(
      { error: "Unable to submit the journal entry." },
      { status: 500 }
    );
  }
}
