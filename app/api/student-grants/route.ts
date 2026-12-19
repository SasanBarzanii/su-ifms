import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

type Body = Record<string, unknown>;
const text = (v: unknown, max: number) => typeof v === "string" && v.trim().length > 0 && v.trim().length <= max;
const optionalText = (v: unknown, max: number) => v === null || v === "" || (typeof v === "string" && v.length <= max);
const date = (v: unknown) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v + "T00:00:00Z")) && new Date(v + "T00:00:00Z").toISOString().slice(0,10) === v;
const year = (v: unknown) => v === null || v === "" || (typeof v === "string" && /^\d{4}-\d{4}$/.test(v) && Number(v.slice(5)) === Number(v.slice(0,4)) + 1);
const oneOf = (v: unknown, allowed: string[]) => typeof v === "string" && allowed.includes(v);
const amount = (v: unknown) => v === null || v === "" || (typeof v === "string" && /^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(v) && /[1-9]/.test(v));

export async function GET() {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_finance", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view student grant records." }, { status: 403 });
    }
    const supabase = await createClient();
    const [programs, awards, disbursements] = await Promise.all([
      supabase.from("student_grant_programs").select("id,program_code,name,name_ku,name_ar,grant_type,funding_source,funding_organization,administration_mode,academic_year,payment_frequency,default_amount,currency,effective_from,effective_to,source_reference,status,created_at").order("created_at", { ascending: false }).limit(250),
      supabase.from("student_grant_awards").select("id,program_id,student_id,enrollment_id,award_amount,currency,start_date,end_date,eligibility_category,eligibility_reference,approval_reference,status,created_at,student_grant_programs(name,name_ku,name_ar,program_code,administration_mode,funding_source,payment_frequency),students(student_number,full_name,full_name_ku,full_name_ar)").order("created_at", { ascending: false }).limit(500),
      supabase.from("student_grant_disbursements").select("id,award_id,period_start,period_end,amount,currency,payment_date,payer_type,payment_channel,payment_reference,source_reference,recorded_at").order("payment_date", { ascending: false }).limit(1000),
    ]);
    if (programs.error || awards.error || disbursements.error) {
      console.error("Student grants register query failed.");
      return NextResponse.json({ error: "Unable to retrieve student grant records." }, { status: 500 });
    }
    return NextResponse.json({ success: true, programs: programs.data ?? [], awards: awards.data ?? [], disbursements: disbursements.data ?? [] }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return NextResponse.json({ error: "Unable to load student grant records." }, { status: 500 });
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_finance", "view")) || !(await requirePermission("student_grants", "manage_programs"))) {
      return NextResponse.json({ error: "You do not have permission to manage grant programmes." }, { status: 403 });
    }
    let body: Body;
    try { body = await request.json() as Body; } catch {
      return NextResponse.json({ error: "Invalid request body." }, { status: 400 });
    }
    const valid =
      text(body.program_code, 40) && text(body.name, 200) &&
      optionalText(body.name_ku, 200) && optionalText(body.name_ar, 200) &&
      oneOf(body.grant_type, ["government_monthly","dormitory_support","emergency_assistance","external_scholarship","other"]) &&
      oneOf(body.funding_source, ["krg","federal","university","external","other"]) &&
      text(body.funding_organization, 200) &&
      oneOf(body.administration_mode, ["university_administered","funder_direct","record_only"]) &&
      !(body.administration_mode === "funder_direct" && body.funding_source === "university") &&
      year(body.academic_year) &&
      oneOf(body.payment_frequency, ["monthly","term","one_time","custom"]) &&
      amount(body.default_amount) && oneOf(body.currency, ["IQD","USD"]) &&
      date(body.effective_from) && (body.effective_to === null || body.effective_to === "" || date(body.effective_to)) &&
      text(body.source_reference, 1000) &&
      (!body.effective_to || String(body.effective_to) >= String(body.effective_from));
    if (!valid) return NextResponse.json({ error: "Check the grant programme details and source reference." }, { status: 400 });
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("create_student_grant_program", {
      p_code: body.program_code, p_name: body.name, p_name_ku: body.name_ku || null, p_name_ar: body.name_ar || null,
      p_grant_type: body.grant_type, p_funding_source: body.funding_source, p_funding_organization: body.funding_organization,
      p_administration_mode: body.administration_mode, p_academic_year: body.academic_year || null,
      p_payment_frequency: body.payment_frequency, p_default_amount: body.default_amount === "" ? null : body.default_amount,
      p_currency: body.currency, p_effective_from: body.effective_from, p_effective_to: body.effective_to || null,
      p_source_reference: body.source_reference,
    });
    if (error) {
      if (error.code === "23505") return NextResponse.json({ error: "That programme code already exists." }, { status: 409 });
      if (error.code === "42501") return NextResponse.json({ error: "You are not authorized to create this programme." }, { status: 403 });
      console.error("Student grant programme RPC failed.");
      return NextResponse.json({ error: "Unable to create the grant programme. Check the details and source reference." }, { status: 400 });
    }
    return NextResponse.json({ success: true, id: data }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the grant programme." }, { status: 500 });
  }
}
