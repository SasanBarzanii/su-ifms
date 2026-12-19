import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const date = (v: unknown) =>
  typeof v === "string" &&
  /^\d{4}-\d{2}-\d{2}$/.test(v) &&
  !Number.isNaN(Date.parse(v + "T00:00:00Z")) &&
  new Date(v + "T00:00:00Z").toISOString().slice(0, 10) === v;

export async function GET(request: Request) {
  try {
    if (
      !(await requirePermission("student_grants", "view")) ||
      !(await requirePermission("student_finance", "view"))
    ) {
      return NextResponse.json(
        { error: "You do not have permission to view Student Grants policy options." },
        { status: 403 }
      );
    }
    const requestedDate = new URL(request.url).searchParams.get("date");
    if (requestedDate && !date(requestedDate)) {
      return NextResponse.json({ error: "Enter a valid policy effective date." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = requestedDate
      ? await supabase.rpc("student_grant_policy_options", { p_on_date: requestedDate })
      : await supabase.rpc("student_grant_policy_options");
    if (error) {
      console.error("Student Grants policy options query failed.");
      return NextResponse.json({ error: "Unable to retrieve Student Grants policy options." }, { status: 500 });
    }
    return NextResponse.json(
      { success: true, policyOptions: data ?? {} },
      { headers: { "Cache-Control": "no-store" } }
    );
  } catch {
    return NextResponse.json({ error: "Unable to retrieve Student Grants policy options." }, { status: 500 });
  }
}
