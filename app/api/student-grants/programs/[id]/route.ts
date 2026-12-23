import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

export async function PATCH(request: Request, context: { params: Promise<{ id: string }> }) {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_finance", "view")) || !(await requirePermission("student_grants", "manage_programs"))) {
      return NextResponse.json({ error: "You do not have permission to manage grant programmes." }, { status: 403 });
    }
    const { id } = await context.params;
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
      return NextResponse.json({ error: "Invalid programme identifier." }, { status: 400 });
    }
    let body: { status?: unknown };
    try { body = await request.json() as { status?: unknown }; } catch { return NextResponse.json({ error: "Invalid request body." }, { status: 400 }); }
    if (!body || (body.status !== "active" && body.status !== "closed")) {
      return NextResponse.json({ error: "Only activation or closure is supported." }, { status: 400 });
    }
    const supabase = await createClient();
    const { error } = await supabase.rpc("set_student_grant_program_status", { p_program_id: id, p_status: body.status });
    if (error) {
      if (error.code === "42501") return NextResponse.json({ error: "You are not authorized to change programme status." }, { status: 403 });
      console.error("Student grant programme status RPC failed.");
      return NextResponse.json({ error: "Unable to change programme status." }, { status: 400 });
    }
    return NextResponse.json({ success: true });
  } catch { return NextResponse.json({ error: "Unable to update grant programme status." }, { status: 500 }); }
}
