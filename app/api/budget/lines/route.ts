import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const AMOUNT_PATTERN = /^(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?$/;

function validAmount(value: unknown): value is string {
  return typeof value === "string" && AMOUNT_PATTERN.test(value);
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("budget", "edit"))) {
      return NextResponse.json({ error: "You do not have permission to create budget allocations." }, { status: 403 });
    }

    const body = await request.json();
    const year = body?.financial_year;
    const accountId = body?.account_id;
    const amount = body?.planned_amount;

    if (!Number.isInteger(year) || year < 1 || year > 9999 ||
        typeof accountId !== "string" || !UUID_PATTERN.test(accountId) ||
        !validAmount(amount)) {
      return NextResponse.json({ error: "Enter a valid financial year, eligible account, and amount with up to two decimal places." }, { status: 400 });
    }

    const supabase = await createClient();
    const { error } = await supabase.from("budget_lines").insert({
      financial_year: year,
      account_id: accountId.toLowerCase(),
      planned_amount: amount,
    });

    if (error) {
      if (error.code === "23505") {
        return NextResponse.json({ error: "An allocation already exists for this account and financial year. Edit the existing allocation instead." }, { status: 409 });
      }
      if (error.code === "23514" || error.code === "23503") {
        return NextResponse.json({ error: "The selected account is not eligible for a budget allocation." }, { status: 400 });
      }
      console.error("Budget allocation creation failed.");
      return NextResponse.json({ error: "Unable to create the budget allocation." }, { status: 500 });
    }

    return NextResponse.json({ success: true }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the budget allocation." }, { status: 500 });
  }
}

export async function PATCH(request: Request) {
  try {
    if (!(await requirePermission("budget", "edit"))) {
      return NextResponse.json({ error: "You do not have permission to edit budget allocations." }, { status: 403 });
    }

    const body = await request.json();
    if (typeof body?.id !== "string" || !UUID_PATTERN.test(body.id) ||
        !validAmount(body?.planned_amount)) {
      return NextResponse.json({ error: "Enter a valid allocation and amount with up to two decimal places." }, { status: 400 });
    }

    const supabase = await createClient();
    const { data, error } = await supabase
      .from("budget_lines")
      .update({ planned_amount: body.planned_amount })
      .eq("id", body.id.toLowerCase())
      .select("id")
      .maybeSingle();

    if (error) {
      console.error("Budget allocation update failed.");
      return NextResponse.json({ error: "Unable to update the budget allocation." }, { status: 500 });
    }
    if (!data) {
      return NextResponse.json({ error: "The allocation was not found or is not accessible." }, { status: 404 });
    }

    return NextResponse.json({ success: true });
  } catch {
    return NextResponse.json({ error: "Unable to update the budget allocation." }, { status: 500 });
  }
}
