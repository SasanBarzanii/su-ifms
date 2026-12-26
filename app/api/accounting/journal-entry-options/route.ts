
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

// Independently page both options sets. A PostgREST row limit must never
// silently constrain the accounting period/account choices.
async function readAll<T extends {id: string}>(load: (start: number, end: number) => PromiseLike<{ data: T[] | null; error: unknown; count: number | null }>) {
  const rows: T[] = [];
  const size = 200;
  let expectedTotal: number | undefined;
  const ids = new Set<string>();
  for (let offset = 0; ; offset += size) {
    const result = await load(offset, offset + size - 1);
    if (result.error || result.count == null || result.data == null) throw new Error("Incomplete accounting options.");
    if ((expectedTotal !== undefined && result.count !== expectedTotal) ||
        result.data.length !== Math.min(size, Math.max(0, result.count - offset))) throw new Error("Incomplete accounting options.");
    expectedTotal = result.count;
    for (const row of result.data) {
      if (ids.has(row.id)) throw new Error("Incomplete accounting options.");
      ids.add(row.id);
      rows.push(row);
    }
    if (rows.length >= result.count) return rows;
  }
}

export async function GET() {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view accounting options." },
        { status: 403 }
      );
    }

    const supabase = await createClient();

    const [accounts, periods] = await Promise.all([
      readAll((start, end) => supabase
        .from("chart_of_accounts")
        .select("id, account_code, account_name, account_name_ku, account_name_ar", { count: "exact" })
        .eq("is_active", true)
        .eq("is_postable", true)
        .order("account_code", { ascending: true })
        .order("id", { ascending: true })
        .range(start, end)),
      readAll((start, end) => supabase
        .from("accounting_periods")
        .select("id, period_name, financial_year, start_date, end_date", { count: "exact" })
        .eq("status", "open")
        .order("start_date", { ascending: false })
        .order("id", { ascending: true })
        .range(start, end)),
    ]);

    return NextResponse.json({
      success: true,
      accounts,
      periods,
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch {
    console.error("Journal entry options API error:");

    return NextResponse.json(
      { error: "Unable to load journal entry options." },
      { status: 500 }
    );
  }
}
