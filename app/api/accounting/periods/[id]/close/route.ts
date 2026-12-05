import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

type RouteContext = {
  params: Promise<{ id: string }>;
};

function conflict(message: string) {
  return NextResponse.json({ error: message }, { status: 409 });
}

async function hasRequestBody(request: Request): Promise<boolean> {
  const reader = request.body?.getReader();

  if (!reader) return false;

  try {
    while (true) {
      const { done, value } = await reader.read();

      if (done) return false;
      if (value.byteLength > 0) {
        await reader.cancel();
        return true;
      }
    }
  } finally {
    reader.releaseLock();
  }
}

export async function POST(request: Request, context: RouteContext) {
  try {
    const canView = await requirePermission("accounting", "view");

    if (!canView) {
      return NextResponse.json(
        { error: "You do not have permission to view accounting periods." },
        { status: 403 }
      );
    }

    const allowed = await requirePermission("accounting", "close_period");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to close accounting periods." },
        { status: 403 }
      );
    }

    const { id } = await context.params;

    if (!UUID_REGEX.test(id)) {
      return NextResponse.json(
        { error: "Invalid accounting period ID." },
        { status: 400 }
      );
    }

    if (await hasRequestBody(request)) {
      return NextResponse.json(
        { error: "Closing an accounting period does not accept a request body." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { data: period, error: periodError } = await supabase
      .from("accounting_periods")
      .select("id, status")
      .eq("id", id)
      .maybeSingle();

    if (periodError) {
      console.error("Accounting period close lookup failed.");

      return NextResponse.json(
        { error: "Unable to verify the accounting period." },
        { status: 500 }
      );
    }

    if (!period) {
      return NextResponse.json(
        { error: "Accounting period not found." },
        { status: 404 }
      );
    }

    if (period.status !== "open") {
      return conflict("Only open accounting periods can be closed.");
    }

    const { data: pendingJournals, error: journalError } = await supabase
      .from("journal_entries")
      .select("id")
      .eq("accounting_period_id", id)
      .in("status", ["draft", "submitted"])
      .limit(1);

    if (journalError) {
      console.error("Accounting period pending journal check failed.");

      return NextResponse.json(
        { error: "Unable to verify journals for the accounting period." },
        { status: 500 }
      );
    }

    if ((pendingJournals ?? []).length > 0) {
      return conflict(
        "The accounting period cannot be closed while draft or submitted journals remain."
      );
    }

    const { data: closedPeriod, error: closeError } = await supabase
      .from("accounting_periods")
      .update({ status: "closed" })
      .eq("id", id)
      .eq("status", "open")
      .select("id")
      .maybeSingle();

    if (closeError) {
      console.error("Accounting period close update failed.");

      return NextResponse.json(
        { error: "Unable to close accounting period." },
        { status: 500 }
      );
    }

    if (!closedPeriod) {
      return conflict(
        "The accounting period is no longer open and could not be closed."
      );
    }

    return NextResponse.json({
      success: true,
      message: "Accounting period closed.",
    });
  } catch {
    console.error("Accounting period close API failed.");

    return NextResponse.json(
      { error: "Unable to close accounting period." },
      { status: 500 }
    );
  }
}
