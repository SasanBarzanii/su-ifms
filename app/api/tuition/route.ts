import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:string)=>/^[0-9a-f-]{36}$/i.test(v),fail=(error:string,status=400)=>NextResponse.json({error},{status});
export async function GET(request:Request){
 try{
  if(!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Tuition and student finance view permissions required.",403);
  const u=new URL(request.url),db=await createClient(),q=(u.searchParams.get("q")||"").trim().slice(0,80),policyDate=u.searchParams.get("policy_date")||new Date().toISOString().slice(0,10),studentSearch=q.replace(/[^\p{L}\p{N}\s_-]/gu,"").trim();
  if(!/^\d{4}-\d{2}-\d{2}$/.test(policyDate)||Number.isNaN(new Date(policyDate+"T00:00:00Z").getTime())||new Date(policyDate+"T00:00:00Z").toISOString().slice(0,10)!==policyDate)return fail("Invalid tuition policy date.",400);
  const studentsQuery=db.from("students").select("id,student_number,full_name,student_enrollments(id,academic_year,faculty_name,department_name,study_level,study_mode,is_current)").is("archived_at",null).order("student_number");
  if(studentSearch)studentsQuery.or("student_number.ilike.%"+studentSearch+"%,full_name.ilike.%"+studentSearch+"%");
  const [r,s,f,p,receiptRegister,policy,adjustmentRequests]=await Promise.all([
   db.rpc("get_tuition_register",{p_query:q||null,p_year:u.searchParams.get("year"),p_mode:u.searchParams.get("mode"),p_status:u.searchParams.get("status"),p_start:u.searchParams.get("start_date"),p_end:u.searchParams.get("end_date")}),
   studentsQuery.limit(100),
   db.from("tuition_fee_schedules").select("id,academic_year,faculty_name,department_name,study_level,study_mode,annual_fee,currency,currency_policy_setting_id,version,status,effective_from,effective_to,approval_reference,approved_by,approved_at").limit(500),
   db.from("tuition_installment_plans").select("id,name,academic_year,status,approved_by,approved_at,approval_reference,tuition_installment_plan_lines(sequence_no,percentage,due_date,label)").limit(100),
   db.rpc("get_tuition_receipt_register",{p_query:q||null,p_year:u.searchParams.get("year"),p_start:u.searchParams.get("start_date"),p_end:u.searchParams.get("end_date")}),
   db.rpc("tuition_policy_options",{p_on_date:policyDate}),
   db.rpc("get_tuition_adjustment_requests",{p_status:"pending"})
  ]);
  if(r.error||s.error||f.error||p.error||receiptRegister.error||policy.error||adjustmentRequests.error)return fail("Unable to load tuition records, requests or effective policy options.",500);
  const {data:{user}}=await db.auth.getUser();
  return NextResponse.json({success:true,rows:r.data?.rows??[],students:s.data??[],schedules:f.data??[],plans:p.data??[],receipts:receiptRegister.data?.rows??[],policyOptions:policy.data??{},adjustmentRequests:(adjustmentRequests.data??[]).map((item:Record<string,unknown>)=>({...item,can_cancel:item.requested_by===user?.id}))});
 }catch{return fail("Unable to load tuition records.",500);}
}
export async function POST(request:Request){
 try{let b:Record<string,unknown>;try{b=await request.json();}catch{return fail("Invalid request body.");}if(!b||typeof b!=="object"||Array.isArray(b))return fail("Invalid request body.");
 const db=await createClient(),s=(k:string)=>typeof b[k]==="string"?(b[k] as string).trim():"";let r:{data:unknown;error:{code?:string}|null};
 switch(b.action){
 case "schedule":if(!(await requirePermission("tuition","manage_schedules")))return fail("Schedule permission required.",403);r=await db.rpc("create_tuition_fee_schedule",{p_year:s("academic_year"),p_faculty:s("faculty_name"),p_department:s("department_name"),p_level:s("study_level"),p_mode:s("study_mode"),p_fee:s("annual_fee"),p_currency:s("currency"),p_effective:s("effective_from"),p_effective_to:s("effective_to")||null,p_source:s("source_reference")});break;
 case "activate_schedule":if(!(await requirePermission("tuition","approve_schedules")))return fail("Fee schedule approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid fee schedule and approval reference are required.");r=await db.rpc("activate_tuition_fee_schedule",{p_id:s("id"),p_approval_reference:s("approval_reference")});break;
 case "plan":if(!(await requirePermission("tuition","manage_schedules")))return fail("Schedule permission required.",403);if(!Array.isArray(b.lines))return fail("Installment lines required.");r=await db.rpc("create_tuition_installment_plan",{p_name:s("name"),p_year:s("academic_year"),p_source:s("source_reference"),p_lines:b.lines});break;
 case "activate_plan":if(!(await requirePermission("tuition","approve_plans")))return fail("Installment plan approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid plan and approval reference are required.");r=await db.rpc("activate_tuition_installment_plan",{p_id:s("id"),p_approval_reference:s("approval_reference")});break;
 case "assess":if(!(await requirePermission("tuition","create_accounts")))return fail("Assessment permission required.",403);if(![s("student_id"),s("schedule_id"),s("plan_id")].every(uuid))return fail("Select a student, fee schedule and plan.");r=await db.rpc("assess_student_tuition",{p_student:s("student_id"),p_schedule:s("schedule_id"),p_plan:s("plan_id")});break;
 case "adjust":if(!(await requirePermission("tuition","adjust"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment request permission required.",403);if(!uuid(s("account_id"))||!uuid(s("installment_id")))return fail("Select an installment.");r=await db.rpc("request_tuition_adjustment",{p_account:s("account_id"),p_installment:s("installment_id"),p_type:s("type"),p_calc:s("calculation"),p_rate:s("rate"),p_from:s("effective_from"),p_to:s("effective_to")||null,p_reason:s("reason"),p_policy:s("policy_reference")||null});break;
 case "approve_adjustment":if(!(await requirePermission("tuition","approve_adjustments"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid adjustment request and approval reference are required.");r=await db.rpc("approve_tuition_adjustment_request",{p_request:s("id"),p_approval_reference:s("approval_reference")});break;
 case "reject_adjustment":if(!(await requirePermission("tuition","approve_adjustments"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment approval permission required.",403);if(!uuid(s("id"))||s("rejection_reason").trim().length<5||s("rejection_reason").length>1000)return fail("A valid adjustment request and rejection reason are required.");r=await db.rpc("reject_tuition_adjustment_request",{p_request:s("id"),p_rejection_reason:s("rejection_reason")});break;
 case "cancel_adjustment":if(!(await requirePermission("tuition","adjust"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment request permission required.",403);if(!uuid(s("id")))return fail("Invalid adjustment request.");r=await db.rpc("cancel_tuition_adjustment_request",{p_request:s("id")});break;
 case "payment":if(!(await requirePermission("tuition","record_payments")))return fail("Payment permission required.",403);if(!uuid(s("installment_id")))return fail("Select an installment.");r=await db.rpc("record_tuition_payment",{p_installment:s("installment_id"),p_amount:s("amount"),p_date:s("payment_date"),p_method:s("payment_method"),p_reference:s("reference_number")||null});break;
 default:return fail("Unknown tuition action.");}
 if(r.error){if(r.error.code==="42501")return fail("Not authorized.",403);if(r.error.code==="23505")return fail("Tuition record already exists.",409);return fail("Tuition action failed validation.");}return NextResponse.json({success:true,id:r.data});
 }catch{return fail("Unable to complete tuition action.",500);}
}