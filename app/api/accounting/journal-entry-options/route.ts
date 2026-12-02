
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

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

    const [accountsResult, periodsResult] = await Promise.all([
      supabase
        .from("chart_of_accounts")
        .select("id, account_code, account_name, account_name_ku, account_name_ar")
        .eq("is_active", true)
        .eq("is_postable", true)
        .order("account_code", { ascending: true }),

      supabase
        .from("accounting_periods")
        .select("id, period_name, financial_year, start_date, end_date")
        .eq("status", "open")
        .order("start_date", { ascending: false }),
    ]);

    if (accountsResult.error || periodsResult.error) {
      console.error(
        "Journal entry options error:",
        accountsResult.error || periodsResult.error
      );

      return NextResponse.json(
        { error: "Unable to retrieve accounting options." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      accounts: accountsResult.data ?? [],
      periods: periodsResult.data ?? [],
    });
  } catch (error) {
    console.error("Journal entry options API error:", error);

    return NextResponse.json(
      { error: "Unable to load journal entry options." },
      { status: 500 }
    );
  }
}
