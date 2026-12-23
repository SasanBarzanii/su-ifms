import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { studentRegisterPage,studentRegisterSearch } from "@/src/lib/student-register-pagination";

type Body = Record<string, unknown>;
const text = (v: unknown, max: number) => typeof v === "string" && v.trim().length > 0 && v.trim().length <= max;
const optionalText = (v: unknown, max: number) => v === null || v === "" || (typeof v === "string" && v.length <= max);
const date = (v: unknown) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v + "T00:00:00Z")) && new Date(v + "T00:00:00Z").toISOString().slice(0,10) === v;
const year = (v: unknown) => v === null || v === "" || (typeof v === "string" && /^\d{4}-\d{4}$/.test(v) && Number(v.slice(5)) === Number(v.slice(0,4)) + 1);
const amount = (v: unknown) => v === null || v === "" || (typeof v === "string" && /^(?:0|[1-9]\d{0,15})(?:\.\d{1,2})?$/.test(v) && /[1-9]/.test(v));

export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("student_grants", "view")) || !(await requirePermission("student_finance", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view student grant records." }, { status: 403 });
    }
    const search = request ? new URL(request.url).searchParams : new URLSearchParams();
    const programmePage=studentRegisterPage(search.get("programPage")), awardPage=studentRegisterPage(search.get("awardPage"));
    const paymentPage=studentRegisterPage(search.get("paymentPage"));
    if (!programmePage||!awardPage||!paymentPage) return NextResponse.json({error:"Invalid grant register page."},{status:400});
    const programmeTerm=studentRegisterSearch(search.get("programQ"));
    const awardTerm=studentRegisterSearch(search.get("awardQ"));
    const paymentTerm=studentRegisterSearch(search.get("paymentQ"));
    const awardStatus=search.get("awardStatus");
    if (awardStatus && !["pending","approved","rejected","suspended","completed","cancelled"].includes(awardStatus)) {
      return NextResponse.json({error:"Invalid award status filter."},{status:400});
    }
    const supabase = await createClient();
    let programQuery=supabase.from("student_grant_programs").select("id,program_code,name,name_ku,name_ar,grant_type,funding_source,funding_organization,administration_mode,academic_year,payment_frequency,default_amount::text,currency,effective_from,effective_to,source_reference,status,created_at", {count:"exact"}).order("created_at", {ascending:false}).order("id", {ascending:false});
    let awardQuery=supabase.from("student_grant_awards").select("id,program_id,student_id,enrollment_id,award_amount::text,currency,start_date,end_date,eligibility_category,eligibility_reference,approval_reference,status,created_by,created_at,decided_at,decision_reference,student_grant_programs(name,name_ku,name_ar,program_code,administration_mode,funding_source,payment_frequency),students(student_number,full_name,full_name_ku,full_name_ar)", {count:"exact"}).order("created_at", {ascending:false}).order("id", {ascending:false});
    let paymentQuery=supabase.from("student_grant_disbursements").select("id,award_id,period_start,period_end,amount::text,currency,payment_date,payer_type,payment_channel,payment_reference,source_reference,funding_responsibility,recorded_at,recorded_before_payment_date,evidence_reviewed_at,evidence_review_reference", {count:"exact"}).order("payment_date", {ascending:false}).order("id", {ascending:false});
    if (programmeTerm) programQuery=programQuery.or(["program_code","name","name_ku","name_ar","funding_organization"].map(c=>c+".ilike.%"+programmeTerm+"%").join(","));
    if (awardTerm) awardQuery=awardQuery.or(["approval_reference","eligibility_reference","eligibility_category"].map(c=>c+".ilike.%"+awardTerm+"%").join(","));
    if (awardStatus) awardQuery=awardQuery.eq("status",awardStatus);
    if (paymentTerm) paymentQuery=paymentQuery.or(["payment_reference","source_reference"].map(c=>c+".ilike.%"+paymentTerm+"%").join(","));
    const [programs, awards, disbursements, policyOptions] = await Promise.all([
      programQuery.range(programmePage.offset,programmePage.offset+programmePage.limit-1),
      awardQuery.range(awardPage.offset,awardPage.offset+awardPage.limit-1),
      paymentQuery.range(paymentPage.offset,paymentPage.offset+paymentPage.limit-1),
      supabase.rpc("student_grant_policy_options"),
    ]);
    if (programs.error || awards.error || disbursements.error || policyOptions.error) {
      console.error("Student grants register query failed.");
      return NextResponse.json({ error: "Unable to retrieve student grant records." }, { status: 500 });
    }
    return NextResponse.json({ success: true, programs: programs.data ?? [], awards: awards.data ?? [],
      disbursements: disbursements.data ?? [], policyOptions: policyOptions.data ?? {},
      counts: {program:programs.count??0,award:awards.count??0,payment:disbursements.count??0} },
    { headers: { "Cache-Control": "no-store" } });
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
      body && typeof body==="object" && text(body.program_code, 40) && text(body.name, 200) &&
      optionalText(body.name_ku, 200) && optionalText(body.name_ar, 200) &&
      text(body.grant_type, 80) && text(body.funding_source, 80) &&
      text(body.funding_organization, 200) && text(body.administration_mode, 80) &&
      year(body.academic_year) && text(body.payment_frequency, 80) &&
      amount(body.default_amount) && typeof body.currency === "string" && /^[A-Z]{3}$/.test(body.currency) &&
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
      if (error.code === "P0001") return NextResponse.json({ error: "Student Grants policy options are not configured for this effective date, or one of the selected options is not allowed. Configure the options in Settings & Users." }, { status: 409 });
      console.error("Student grant programme RPC failed.");
      return NextResponse.json({ error: "Unable to create the grant programme. Check the details and source reference." }, { status: 400 });
    }
    return NextResponse.json({ success: true, id: data }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the grant programme." }, { status: 500 });
  }
}
