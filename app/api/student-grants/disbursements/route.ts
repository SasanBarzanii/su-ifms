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
    if (!uuid(body.award_id) || (body.period_start !== null && body.period_start !== "" && !date(body.period_start)) ||
      (body.period_end !== null && body.period_end !== "" && !date(body.period_end)) ||
      typeof body.amount !== "string" || !/^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(body.amount) || !/[1-9]/.test(body.amount) ||
      !["IQD","USD"].includes(String(body.currency)) || !date(body.payment_date) ||
      !["university","government","external","student_reported"].includes(String(body.payer_type)) ||
      !["cash","bank_transfer","pos","other"].includes(String(body.payment_channel)) ||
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
      if (error.code === "23505") return NextResponse.json({ error: "That payment reference is already recorded for this award." }, { status: 409 });
      if (error.code === "42501") return NextResponse.json({ error: "You are not authorized to record this payment." }, { status: 403 });
      console.error("Student grant disbursement RPC failed.");
      return NextResponse.json({ error: "Unable to record the payment. Verify the approved award, payer, currency and payment dates." }, { status: 400 });
    }
    return NextResponse.json({ success: true, id: data }, { status: 201 });
  } catch { return NextResponse.json({ error: "Unable to record the grant payment." }, { status: 500 }); }
}
