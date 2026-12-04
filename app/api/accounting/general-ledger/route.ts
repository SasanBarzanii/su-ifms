import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {
  buildGeneralLedger,
  type LedgerJournalEntry,
} from "@/src/lib/general-ledger";

const PAGE_SIZE = 500;

export async function GET() {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view the General Ledger." },
        { status: 403 }
      );
    }

    const supabase = await createClient();
    const entries: LedgerJournalEntry[] = [];
    let offset = 0;

    while (true) {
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
          journal_entry_lines (
            id,
            account_id,
            description,
            debit:debit::text,
            credit:credit::text,
            chart_of_accounts (
              id,
              account_code,
              account_name,
              account_name_ku,
              account_name_ar,
              account_type,
              normal_balance
            )
          )
        `)
        .eq("status", "posted")
        .order("entry_date", { ascending: true })
        .order("created_at", { ascending: true })
        .order("id", { ascending: true })
        .range(offset, offset + PAGE_SIZE - 1);

      if (error) {
        console.error("General Ledger database error:", error);

        return NextResponse.json(
          { error: "Unable to retrieve the General Ledger." },
          { status: 500 }
        );
      }

      const page = data ?? [];
      entries.push(...page);

      if (page.length < PAGE_SIZE) break;
      offset += PAGE_SIZE;
    }

    return NextResponse.json({
      success: true,
      ledger: buildGeneralLedger(entries),
    });
  } catch (error) {
    console.error("General Ledger API error:", error);

    return NextResponse.json(
      { error: "Unable to access the General Ledger." },
      { status: 500 }
    );
  }
}
