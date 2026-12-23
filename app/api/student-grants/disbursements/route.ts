import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

type Body = Record<string, unknown>;
const uuid = (v: unknown) => typeof v === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(v);
const date = (v: unknown) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v + "T00:00:00Z")) && new Date(v + "T00:00:00Z").toISOString().slice(0,10) === v;

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_grants", "record_disbursements")) || !(await requirePermission("student_finance", "view"))) {
      return NextResponse.json({ error: "You do not have permission to record grant payments." }, { status: 403 });
    }
    let body: Body;
    try { body = await request.json() as Body; } catch { return NextResponse.json({ error: "Invalid request body." }, { status: 400 }); }
    if (!body || typeof body !== "object" || Array.isArray(body) || !uuid(body.award_id) || (body.period_start !== null && body.period_start !== "" && !date(body.period_start)) ||
      (body.period_end !== null && body.period_end !== "" && !date(body.period_end)) ||
      typeof body.amount !== "string" || !/^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(body.amount) || !/[1-9]/.test(body.amount) ||
      typeof body.currency !== "string" || !/^[A-Z]{3}$/.test(body.currency) || !date(body.payment_date) ||
      typeof body.payer_type !== "string" || body.payer_type.trim().length < 1 || body.payer_type.length > 80 ||
      typeof body.payment_channel !== "string" || body.payment_channel.trim().length < 1 || body.payment_channel.length > 80 ||
      typeof body.payment_reference !== "string" || body.payment_reference.trim().length < 1 || body.payment_reference.length > 120 ||
      typeof body.source_reference !== "string" || body.source_reference.trim().length < 1 || body.source_reference.length > 1000 ||
      (!!body.period_start !== !!body.period_end) || (body.period_end && String(body.period_end) < String(body.period_start))) {
      return NextResponse.json({ error: "Check the payment amount, dates, payer and supporting references." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("record_student_grant_disbursement", {
      p_award_id: body.award_id, p_period_start: body.period_start || null, p_period_end: body.period_end || null,
      p_amount: body.amount, p_currency: body.currency, p_payment_date: body.payment_date,
      p_payer_type: body.payer_type, p_payment_channel: body.payment_channel,
      p_payment_reference: body.payment_reference, p_source_reference: body.source_reference,
    });
    if (error) {
      if (error.message === "GRANT_ENTITLEMENT_CALENDAR_REQUIRED") return NextResponse.json({ error: "Configure approved entitlement periods for this frequency in Institutional Configuration." }, { status: 409 });
      if (error.message === "GRANT_ENTITLEMENT_PERIOD_NOT_APPROVED") return NextResponse.json({ error: "Choose a covered period from the approved entitlement calendar." }, { status: 400 });
      if (error.message === "GRANT_ENTITLEMENT_HISTORY_REQUIRES_REVIEW") return NextResponse.json({ error: "This period conflicts with recorded payments. Review the award history before recording another payment." }, { status: 409 });
      if (error.message === "GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW") return NextResponse.json({error:"GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW"},{status:409});
      if (error.message === "GRANT_PAYER_FUNDING_REQUIRED") return NextResponse.json({error:"GRANT_PAYER_FUNDING_REQUIRED"},{status:409});
      if (error.message === "GRANT_PAYMENT_FUTURE_DATE") return NextResponse.json({error:error.message},{status:400});
      if (error.message === "GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED") return NextResponse.json({error:error.message},{status:409});
      if (error.code === "40001") return NextResponse.json({error:"GRANT_PAYMENT_RETRY"},{status:409});
      if (error.code === "23505") return NextResponse.json({error:"GRANT_PAYMENT_REFERENCE_CONFLICT"},{status:409});
      if (error.code === "42501") return NextResponse.json({ error: "You are not authorized to record this payment." }, { status: 403 });
      if (error.code === "P0001") return NextResponse.json({ error: "Student Grants payment options or payer rules are not configured for this programme." }, { status: 409 });
      console.error("Student grant disbursement RPC failed.");
      return NextResponse.json({ error: "Unable to record the payment. Verify the approved award, payer, currency and payment dates." }, { status: 400 });
    }
    return NextResponse.json({ success: true, id: data }, { status: 201 });
  } catch { return NextResponse.json({ error: "Unable to record the grant payment." }, { status: 500 }); }
}
