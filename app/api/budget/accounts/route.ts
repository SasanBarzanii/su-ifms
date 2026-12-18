import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

export async function GET() {
  try {
    if (!(await requirePermission("budget", "edit"))) {
      return NextResponse.json({ error: "You do not have permission to manage budget allocations." }, { status: 403 });
    }

    const supabase = await createClient();
    const { data, error } = await supabase.rpc("list_budget_account_options");
    if (error) {
      console.error("Budget account options query failed.");
      return NextResponse.json({ error: "Unable to retrieve eligible budget accounts." }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      accounts: (data ?? []).map((row: {
        account_id: string;
        account_code: string;
        account_name: string;
        account_type: string;
      }) => row),
    });
  } catch {
    return NextResponse.json({ error: "Unable to load eligible budget accounts." }, { status: 500 });
  }
}
