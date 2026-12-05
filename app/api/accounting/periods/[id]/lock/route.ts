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
        { error: "You do not have permission to lock accounting periods." },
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
        { error: "Locking an accounting period does not accept a request body." },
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
      console.error("Accounting period lock lookup failed.");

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

    if (period.status !== "closed") {
      return conflict("Only closed accounting periods can be locked.");
    }

    const { data: lockedPeriod, error: lockError } = await supabase
      .from("accounting_periods")
      .update({ status: "locked" })
      .eq("id", id)
      .eq("status", "closed")
      .select("id")
      .maybeSingle();

    if (lockError) {
      console.error("Accounting period lock update failed.");

      return NextResponse.json(
        { error: "Unable to lock accounting period." },
        { status: 500 }
      );
    }

    if (!lockedPeriod) {
      return conflict(
        "The accounting period is no longer closed and could not be locked."
      );
    }

    return NextResponse.json({
      success: true,
      message: "Accounting period locked.",
    });
  } catch {
    console.error("Accounting period lock API failed.");

    return NextResponse.json(
      { error: "Unable to lock accounting period." },
      { status: 500 }
    );
  }
}
