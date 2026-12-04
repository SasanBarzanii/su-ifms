import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {
  attachLedgerParentAccounts,
  buildGeneralLedger,
  validateGeneralLedgerDateRange,
  type LedgerParentAccount,
  type LedgerJournalEntry,
} from "@/src/lib/general-ledger";

const PAGE_SIZE = 500;

export async function GET(request: Request) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view the General Ledger." },
        { status: 403 }
      );
    }

    const searchParams = new URL(request.url).searchParams;
    const validation = validateGeneralLedgerDateRange(
      searchParams.has("start_date") ? searchParams.get("start_date") : null,
      searchParams.has("end_date") ? searchParams.get("end_date") : null
    );

    if (validation.error || !validation.data) {
      return NextResponse.json(
        { error: validation.error ?? "Invalid General Ledger date range." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const entries: LedgerJournalEntry[] = [];
    let offset = 0;

    while (true) {
      let query = supabase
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
              normal_balance,
              parent_id
            )
          )
        `)
        .eq("status", "posted");

      if (validation.data.startDate) {
        query = query.gte("entry_date", validation.data.startDate);
      }

      if (validation.data.endDate) {
        query = query.lte("entry_date", validation.data.endDate);
      }

      const { data, error } = await query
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

    const ledger = buildGeneralLedger(entries, validation.data);
    const parentIds = Array.from(
      new Set(
        ledger.accounts.flatMap((account) =>
          account.parent_id ? [account.parent_id] : []
        )
      )
    );
    let parentAccounts: LedgerParentAccount[] = [];

    if (parentIds.length > 0) {
      const { data, error } = await supabase
        .from("chart_of_accounts")
        .select(
          "id, account_code, account_name, account_name_ku, account_name_ar"
        )
        .in("id", parentIds);

      if (error) {
        console.error("General Ledger parent account database error:", error);

        return NextResponse.json(
          { error: "Unable to retrieve the General Ledger." },
          { status: 500 }
        );
      }

      parentAccounts = data ?? [];
    }

    return NextResponse.json({
      success: true,
      ledger: attachLedgerParentAccounts(ledger, parentAccounts),
    });
  } catch (error) {
    console.error("General Ledger API error:", error);

    return NextResponse.json(
      { error: "Unable to access the General Ledger." },
      { status: 500 }
    );
  }
}
