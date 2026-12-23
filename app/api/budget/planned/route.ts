import { registryPage, registryMeta } from "@/src/lib/operational-registry";
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ALLOWED_FILTERS = new Set(["financial_year", "account_id", "page"]);

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("budget", "view"))) {
      return NextResponse.json(
        { error: "You do not have permission to view planned budget records." },
        { status: 403 }
      );
    }

    const params = new URL(request.url).searchParams;
    if ([...params.keys()].some((key) => !ALLOWED_FILTERS.has(key))) {
      return NextResponse.json({ error: "Unsupported planned budget filter." }, { status: 400 });
    }

    const yearValue = params.get("financial_year");
    let financialYear: number | undefined;
    if (yearValue !== null) {
      if (!/^[1-9][0-9]{0,3}$/.test(yearValue)) {
        return NextResponse.json({ error: "A valid financial year is required." }, { status: 400 });
      }
      financialYear = Number(yearValue);
    }

    const accountId = params.get("account_id") ?? undefined;
    if (accountId !== undefined && !UUID_PATTERN.test(accountId)) {
      return NextResponse.json({ error: "A valid account filter is required." }, { status: 400 });
    }

    const paging=registryPage(request);if(!paging)return NextResponse.json({error:"Invalid page."},{status:400});
    const supabase = await createClient();
    let query = supabase
      .from("budget_lines")
      .select("id, financial_year, account_id, planned_amount::text",{count:"exact"})
      .order("financial_year", { ascending: false })
      .order("account_id", { ascending: true })
      .order("id",{ascending:true}).range(paging.offset,paging.end);

    if (financialYear !== undefined) query = query.eq("financial_year", financialYear);
    if (accountId !== undefined) query = query.eq("account_id", accountId.toLowerCase());

    const budgetResult=await query;
    const ids=[...new Set((budgetResult.data??[]).map(row=>row.account_id))];
    const labelsResult=ids.length?await supabase.rpc("list_planned_budget_account_labels").in("account_id",ids):{data:[],error:null};

    if (budgetResult.error || labelsResult.error) {
      console.error("Planned budget query failed.");
      return NextResponse.json(
        { error: "Unable to retrieve planned budget records." },
        { status: 500 }
      );
    }

    const labels = new Map<string, { account_code: string; account_name: string }>(
      (labelsResult.data ?? []).map((row: {
        account_id: string;
        account_code: string;
        account_name: string;
      }) => [row.account_id, { account_code: row.account_code, account_name: row.account_name }] as const)
    );

    return NextResponse.json({
      success: true,
      pagination:registryMeta(paging.page,budgetResult.count,(budgetResult.data??[]).length),
      planned_budget_lines: (budgetResult.data ?? []).map((line: {
        id: string;
        financial_year: number;
        account_id: string;
        planned_amount: string;
      }) => ({
        ...line,
        account_code: labels.get(line.account_id)?.account_code ?? null,
        account_name: labels.get(line.account_id)?.account_name ?? null,
      })),
    });
  } catch {
    return NextResponse.json(
      { error: "Unable to load planned budget records." },
      { status: 500 }
    );
  }
}
