import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { isIsoDate, UUID_REGEX } from "@/src/lib/journal-entry-validation";

const pageSize = 40;

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("hr", "view"))) {
      return NextResponse.json({ error: "Employee directory access is not authorized." }, { status: 403 });
    }
    const query = new URL(request.url).searchParams;
    const search = query.get("q")?.trim() ?? "";
    const rawPage = query.get("page") ?? "1";
    const date = query.get("date");
    const selected = query.get("selected");
    if (search.length > 200 || !/^[1-9]\d{0,4}$/.test(rawPage) || Number(rawPage) > 25001
      || (date !== null && !isIsoDate(date)) || (selected !== null && !UUID_REGEX.test(selected))) {
      return NextResponse.json({ error: "Invalid employee selector filters." }, { status: 400 });
    }
    const client = await createClient();
    const { data, error } = await client.rpc("workforce_employee_picker", {
      p_search: search,
      p_offset: (Number(rawPage) - 1) * pageSize,
      p_limit: pageSize,
      p_on_date: date,
      p_exclude_separated: query.get("unseparated") === "1",
      p_include_archived: query.get("archived") === "1",
      p_selected: selected,
    });
    if (error?.code === "42501") {
      return NextResponse.json({ error: "Employee directory access is not authorized." }, { status: 403 });
    }
    if (error) throw error;
    return NextResponse.json(data, { headers: { "Cache-Control": "no-store" } });
  } catch {
    console.error("Workforce employee picker failed.");
    return NextResponse.json({ error: "Unable to load the employee directory." }, { status: 500 });
  }
}
