import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

type Body = Record<string, unknown>;
const uuid = (v: unknown) => typeof v === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(v);
const date = (v: unknown) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v + "T00:00:00Z")) && new Date(v + "T00:00:00Z").toISOString().slice(0,10) === v;

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_grants", "award")) || !(await requirePermission("student_finance", "view"))) {
      return NextResponse.json({ error: "You do not have permission to record student grant awards." }, { status: 403 });
    }
    let body: Body;
    try { body = await request.json() as Body; } catch { return NextResponse.json({ error: "Invalid request body." }, { status: 400 }); }
    if (!body || typeof body!=="object" || !uuid(body.program_id) || !uuid(body.student_id) || (body.enrollment_id !== undefined && body.enrollment_id !== null && body.enrollment_id !== "" && !uuid(body.enrollment_id)) ||
      typeof body.award_amount !== "string" || !/^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(body.award_amount) || !/[1-9]/.test(body.award_amount) ||
      typeof body.currency !== "string" || !/^[A-Z]{3}$/.test(body.currency) || !date(body.start_date) ||
      !(body.end_date === null || body.end_date === "" || date(body.end_date)) ||
      !(body.eligibility_category === undefined || body.eligibility_category === null || body.eligibility_category === "" || (typeof body.eligibility_category === "string" && body.eligibility_category.trim().length <= 200)) ||
      typeof body.eligibility_reference !== "string" || body.eligibility_reference.trim().length < 1 || body.eligibility_reference.length > 1000 ||
      typeof body.approval_reference !== "string" || body.approval_reference.trim().length < 1 || body.approval_reference.length > 1000 ||
      (body.end_date && String(body.end_date) < String(body.start_date))) {
      return NextResponse.json({ error: "Check the student, programme, award amount, dates and approval references." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("create_student_grant_award", {
      p_program_id: body.program_id, p_student_id: body.student_id, p_enrollment_id: body.enrollment_id || null,
      p_award_amount: body.award_amount, p_currency: body.currency, p_start_date: body.start_date,
      p_end_date: body.end_date || null, p_eligibility_category: body.eligibility_category || null, p_eligibility_reference: body.eligibility_reference,
      p_approval_reference: body.approval_reference,
    });
    if (error) {
      if (error.code === "23505") return NextResponse.json({ error: "GRANT_AWARD_REFERENCE_CONFLICT" }, { status: 409 });
      if (error.code === "42501") return NextResponse.json({ error: "You are not authorized to record this award." }, { status: 403 });
      if (error.code === "P0001") return NextResponse.json({ error: "Student Grants currency options are not configured for this programme, or the selected currency is not allowed." }, { status: 409 });
      console.error("Student grant award RPC failed.");
      return NextResponse.json({ error: "Unable to record the award. Verify that the student and programme are active and the approval reference is valid." }, { status: 400 });
    }
    return NextResponse.json({ success: true, id: data }, { status: 201 });
  } catch { return NextResponse.json({ error: "Unable to record the student grant award." }, { status: 500 }); }
}
