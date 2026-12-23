import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {
  attachLedgerParentAccounts,
  validateGeneralLedgerDateRange,
  type GeneralLedgerResponse,
  type LedgerParentAccount,
} from "@/src/lib/general-ledger";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

const DEFAULT_PAGE_SIZE = 50;
const MAX_PAGE_SIZE = 100;
const MAX_PAGE = 10_000;

function parsePositiveInteger(value: string | null, fallback: number, maximum: number) {
  if (value === null) return fallback;
  if (!/^\d+$/.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed >= 1 && parsed <= maximum
    ? parsed
    : null;
}

export async function GET(request: Request) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view the General Ledger.", code: "ledger_forbidden" },
        { status: 403 }
      );
    }

    const searchParams = new URL(request.url).searchParams;
    const dateRange = validateGeneralLedgerDateRange(
      searchParams.has("start_date") ? searchParams.get("start_date") : null,
      searchParams.has("end_date") ? searchParams.get("end_date") : null
    );
    if (dateRange.error || !dateRange.data) {
      return NextResponse.json(
        { error: dateRange.error ?? "Invalid General Ledger date range.", code: dateRange.code ?? "ledger_invalid_range" },
        { status: 400 }
      );
    }

    const page = parsePositiveInteger(searchParams.get("page"), 1, MAX_PAGE);
    const pageSize = parsePositiveInteger(searchParams.get("page_size"), DEFAULT_PAGE_SIZE, MAX_PAGE_SIZE);
    if (page === null || pageSize === null) {
      return NextResponse.json({ error: "Invalid General Ledger pagination.", code: "ledger_invalid_pagination" }, { status: 400 });
    }

    const accountId = searchParams.get("account_id");
    if (accountId !== null && !UUID_REGEX.test(accountId)) {
      return NextResponse.json({ error: "Invalid General Ledger account.", code: "ledger_invalid_account" }, { status: 400 });
    }

    const supabase = await createClient();
    if (accountId) {
      const { data, error } = await supabase.rpc("get_general_ledger_activity_page", {
        p_account_id: accountId.toLowerCase(),
        p_start_date: dateRange.data.startDate,
        p_end_date: dateRange.data.endDate,
        p_limit: pageSize + 1,
        p_offset: (page - 1) * pageSize,
      });
      if (error || !Array.isArray(data)) {
        console.error("General Ledger activity query failed:");
        return NextResponse.json({ error: "Unable to retrieve the General Ledger." }, { status: 500 });
      }

      const rows = data as Array<Record<string, unknown>>;
      const hasMore = rows.length > pageSize;
      const transactions = rows.slice(0, pageSize).map((row) => ({
        line_id: String(row.line_id),
        date: String(row.date),
        journal_entry_id: String(row.journal_entry_id),
        journal_number: String(row.journal_number),
        journal_description: String(row.journal_description),
        reference_number: typeof row.reference_number === "string" ? row.reference_number : null,
        line_description: typeof row.line_description === "string" ? row.line_description : null,
        debit: String(row.debit),
        credit: String(row.credit),
      }));
      return NextResponse.json({
        success: true,
        activity: { account_id: accountId.toLowerCase(), page, page_size: pageSize, has_more: hasMore, transactions },
      });
    }

    const { data, error } = await supabase.rpc("get_general_ledger_summary", {
      p_start_date: dateRange.data.startDate,
      p_end_date: dateRange.data.endDate,
    });
    if (error || !data || typeof data !== "object" || Array.isArray(data)) {
      console.error("General Ledger summary query failed:");
      return NextResponse.json({ error: "Unable to retrieve the General Ledger." }, { status: 500 });
    }

    const rawLedger = data as Omit<GeneralLedgerResponse, "accounts"> & {
      accounts: GeneralLedgerResponse["accounts"];
    };
    const parentIds = Array.from(new Set(rawLedger.accounts.flatMap((account) => account.parent_id ? [account.parent_id] : [])));
    let parentAccounts: LedgerParentAccount[] = [];
    if (parentIds.length) {
      const { data: parents, error: parentError } = await supabase
        .from("chart_of_accounts")
        .select("id, account_code, account_name, account_name_ku, account_name_ar")
        .in("id", parentIds);
      if (parentError) {
        console.error("General Ledger parent-account query failed:");
        return NextResponse.json({ error: "Unable to retrieve the General Ledger." }, { status: 500 });
      }
      parentAccounts = parents ?? [];
    }

    return NextResponse.json({
      success: true,
      ledger: attachLedgerParentAccounts(rawLedger, parentAccounts),
    });
  } catch {
    console.error("General Ledger API error:");
    return NextResponse.json(
      { error: "Unable to access the General Ledger." },
      { status: 500 }
    );
  }
}
