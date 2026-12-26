import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { registryPage, registryMeta, registrySearch } from "@/src/lib/operational-registry";
import { requirePermission } from "@/src/lib/authorization";

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("budget", "edit"))) {
      return NextResponse.json({ error: "You do not have permission to manage budget allocations." }, { status: 403 });
    }

    const paging = registryPage(request);
    if (!paging) return NextResponse.json({ error: "Invalid page." }, { status: 400 });
    const search = registrySearch(paging.params);
    const supabase = await createClient();
    let query = supabase.rpc("list_budget_account_options", {}, { count: "exact" })
      .order("account_code", { ascending: true }).order("account_id", { ascending: true })
      .range(paging.offset, paging.end);
    if (search) query = query.or(`account_code.ilike.%${search}%,account_name.ilike.%${search}%`);
    const { data, error, count } = await query;
    if (error || count == null) {
      console.error("Budget account options query failed.");
      return NextResponse.json({ error: "Unable to retrieve eligible budget accounts." }, { status: 500 });
    }

    return NextResponse.json({
      success: true,
      pagination: registryMeta(paging.page, count, data?.length ?? 0),
      accounts: (data ?? []).map((row: {
        account_id: string;
        account_code: string;
        account_name: string;
        account_type: string;
      }) => row),
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch {
    return NextResponse.json({ error: "Unable to load eligible budget accounts." }, { status: 500 });
  }
}
