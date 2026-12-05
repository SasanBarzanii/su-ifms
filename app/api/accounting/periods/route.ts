import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

export async function GET() {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view accounting periods." },
        { status: 403 }
      );
    }

    const supabase = await createClient();
    const { data, error } = await supabase
      .from("accounting_periods")
      .select("id, period_name, financial_year, start_date, end_date, status")
      .order("start_date", { ascending: false });

    if (error) {
      console.error("Accounting periods database error:", error);

      return NextResponse.json(
        { error: "Unable to retrieve accounting periods." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      periods: data ?? [],
    });
  } catch (error) {
    console.error("Accounting periods API error:", error);

    return NextResponse.json(
      { error: "Unable to access accounting periods." },
      { status: 500 }
    );
  }
}
