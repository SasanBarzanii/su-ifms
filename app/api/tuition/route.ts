import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {studentRegisterPage,studentRegisterSearch} from "@/src/lib/student-register-pagination";
import {requirePermission} from "@/src/lib/authorization";
import {installmentPlanPercentageSummary} from "@/src/lib/tuition-plan-percentages";
import {isValidTuitionFeeAmount,tuitionFeeAmountError} from "@/src/lib/tuition-fee-amount";
const uuid=(v:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v),fail=(error:string,status=400)=>NextResponse.json({error},{status});
export async function GET(request:Request){
 try{
  if(!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Tuition and student finance view permissions required.",403);
  const {searchParams:params}=new URL(request.url),db=await createClient();
  const selection=params.get("selection_student_id");
  if(selection!==null){
   const plans=studentRegisterPage(params.get("choice_page"));
   if(!uuid(selection)||!plans)return fail("Invalid assessment selection.");
   if(!(await requirePermission("tuition","create_accounts")))return fail("Assessment permission required.",403);
   const {data,error}=await db.rpc("get_tuition_assessment_choices",{p_student:selection,p_plan_offset:plans.offset,p_plan_limit:plans.limit});
   if(error)return fail("Unable to load effective fees and plans.",error.code==="42501"?403:500);
   return NextResponse.json({schedule:data?.schedule??null,plans:data?.plans??[],count:data?.plan_count??0});
  }
  const installmentPage=studentRegisterPage(params.get("installment_page")),receiptPage=studentRegisterPage(params.get("receipt_page"));
  const studentPage=studentRegisterPage(params.get("student_page")),schedulePage=studentRegisterPage(params.get("schedule_page")),planPage=studentRegisterPage(params.get("plan_page"));
  if(!installmentPage||!receiptPage||!studentPage||!schedulePage||!planPage)return fail("Invalid register page.");
  const q=(params.get("q")||"").trim().slice(0,80),policyDate=params.get("policy_date")||new Date().toISOString().slice(0,10);
  if(!/^\d{4}-\d{2}-\d{2}$/.test(policyDate)||Number.isNaN(new Date(policyDate+"T00:00:00Z").getTime())||new Date(policyDate+"T00:00:00Z").toISOString().slice(0,10)!==policyDate)return fail("Invalid tuition policy date.",400);
  const studentsQuery=db.from("students").select("id,student_number,full_name,full_name_ku,full_name_ar,student_enrollments!inner(id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,is_current)",{count:"exact"}).is("archived_at",null).eq("student_enrollments.is_current",true).order("student_number").order("id");
  const schedulesQuery=db.from("tuition_fee_schedules").select("id,academic_year,faculty_name,department_name,study_level,study_mode,annual_fee::text,currency,currency_policy_setting_id,version,status,effective_from,effective_to,approval_reference,approved_by,approved_at",{count:"exact"}).order("effective_from",{ascending:false}).order("version",{ascending:false}).order("id");
  const plansQuery=db.from("tuition_installment_plans").select("id,name,academic_year,status,approved_by,approved_at,approval_reference,source_reference,series_id,version_no,supersedes_plan_id,effective_from,effective_to,tuition_installment_plan_lines(sequence_no,percentage::text,due_date,label)",{count:"exact"}).order("academic_year",{ascending:false}).order("effective_from",{ascending:false}).order("version_no",{ascending:false}).order("id");
  const studentSearch=studentRegisterSearch(params.get("student_q")),scheduleSearch=studentRegisterSearch(params.get("schedule_q")),planSearch=studentRegisterSearch(params.get("plan_q"));
  if(studentSearch)studentsQuery.or(["student_number","full_name","full_name_ku","full_name_ar"].map(column=>column+".ilike.%"+studentSearch+"%").join(","));
  if(scheduleSearch)schedulesQuery.or(["academic_year","faculty_name","department_name","study_level","study_mode"].map(column=>column+".ilike.%"+scheduleSearch+"%").join(","));
  if(planSearch)plansQuery.or(["academic_year","name","source_reference"].map(column=>column+".ilike.%"+planSearch+"%").join(","));
  const [r,s,f,p,receiptRegister,policy,adjustmentRequests,paymentCorrectionRequests]=await Promise.all([
   db.rpc("get_tuition_register_page",{p_query:q||null,p_year:params.get("year"),p_mode:params.get("mode"),p_status:params.get("status"),p_start:params.get("start_date"),p_end:params.get("end_date"),p_offset:installmentPage.offset,p_limit:installmentPage.limit}),
   studentsQuery.range(studentPage.offset,studentPage.offset+studentPage.limit-1),
   schedulesQuery.range(schedulePage.offset,schedulePage.offset+schedulePage.limit-1),
   plansQuery.range(planPage.offset,planPage.offset+planPage.limit-1),
   db.rpc("get_tuition_receipt_register_page",{p_query:(params.get("receipt_q")||q).trim().slice(0,80)||null,p_year:params.get("year"),p_start:params.get("start_date"),p_end:params.get("end_date"),p_offset:receiptPage.offset,p_limit:receiptPage.limit}),
   db.rpc("tuition_policy_options",{p_on_date:policyDate}),
   db.rpc("get_tuition_adjustment_requests",{p_status:"pending"}),
   db.rpc("get_tuition_payment_correction_requests",{p_status:null})
  ]);
  if(r.error||s.error||f.error||p.error||receiptRegister.error||policy.error||adjustmentRequests.error||paymentCorrectionRequests.error)return fail("Unable to load tuition records, requests or effective policy options.",500);
  return NextResponse.json({success:true,rows:r.data?.rows??[],students:s.data??[],schedules:f.data??[],plans:p.data??[],receipts:receiptRegister.data?.rows??[],policyOptions:policy.data??{},adjustmentRequests:adjustmentRequests.data??[],paymentCorrectionRequests:paymentCorrectionRequests.data?.rows??[],
   counts:{installments:r.data?.count??0,students:s.count??0,schedules:f.count??0,plans:p.count??0,receipts:receiptRegister.data?.count??0}});

 }catch{return fail("Unable to load tuition records.",500);}
}
export async function POST(request:Request){
 try{let b:Record<string,unknown>;try{b=await request.json();}catch{return fail("Invalid request body.");}if(!b||typeof b!=="object"||Array.isArray(b))return fail("Invalid request body.");
 const db=await createClient(),s=(k:string)=>typeof b[k]==="string"?(b[k] as string).trim():"";let r:{data:unknown;error:{code?:string}|null};
 switch(b.action){
 case "schedule":if(!(await requirePermission("tuition","manage_schedules")))return fail("Schedule permission required.",403);if(!isValidTuitionFeeAmount(s("annual_fee")))return fail(tuitionFeeAmountError);r=await db.rpc("create_tuition_fee_schedule",{p_year:s("academic_year"),p_faculty:s("faculty_name"),p_department:s("department_name"),p_level:s("study_level"),p_mode:s("study_mode"),p_fee:s("annual_fee"),p_currency:s("currency"),p_effective:s("effective_from"),p_effective_to:s("effective_to")||null,p_source:s("source_reference")});break;
 case "activate_schedule":if(!(await requirePermission("tuition","approve_schedules")))return fail("Fee schedule approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid fee schedule and approval reference are required.");r=await db.rpc("activate_tuition_fee_schedule",{p_id:s("id"),p_approval_reference:s("approval_reference")});break;
 case "plan":if(!(await requirePermission("tuition","manage_schedules")))return fail("Schedule permission required.",403);if(!Array.isArray(b.lines))return fail("Installment lines required.");if(!installmentPlanPercentageSummary(b.lines.map(line=>line&&typeof line==="object"?line.percentage:null)).complete)return fail("Installment percentages must be positive amounts with at most four decimal places and total exactly 100.0000%.");if(!/^\d{4}-\d{2}-\d{2}$/.test(s("effective_from"))||s("effective_to")&&!/^\d{4}-\d{2}-\d{2}$/.test(s("effective_to")))return fail("A valid plan effective period is required.");if(s("revision_of_plan_id")&&!uuid(s("revision_of_plan_id")))return fail("Invalid predecessor plan.");r=await db.rpc("create_tuition_installment_plan_version",{p_name:s("name"),p_year:s("academic_year"),p_source:s("source_reference"),p_lines:b.lines,p_effective_from:s("effective_from"),p_effective_to:s("effective_to")||null,p_revision_of_plan_id:s("revision_of_plan_id")||null});break;
 case "activate_plan":if(!(await requirePermission("tuition","approve_plans")))return fail("Installment plan approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid plan and approval reference are required.");r=await db.rpc("activate_tuition_installment_plan",{p_id:s("id"),p_approval_reference:s("approval_reference")});break;
 case "assess":if(!(await requirePermission("tuition","create_accounts")))return fail("Assessment permission required.",403);if(![s("student_id"),s("schedule_id"),s("plan_id")].every(uuid))return fail("Select a student, fee schedule and plan.");r=await db.rpc("assess_student_tuition",{p_student:s("student_id"),p_schedule:s("schedule_id"),p_plan:s("plan_id")});break;
 case "adjust":if(!(await requirePermission("tuition","adjust"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment request permission required.",403);if(!uuid(s("account_id"))||!uuid(s("installment_id")))return fail("Select an installment.");r=await db.rpc("request_tuition_adjustment",{p_account:s("account_id"),p_installment:s("installment_id"),p_type:s("type"),p_calc:s("calculation"),p_rate:s("rate"),p_from:s("effective_from"),p_to:s("effective_to")||null,p_reason:s("reason"),p_policy:s("policy_reference")||null});break;
 case "approve_adjustment":if(!(await requirePermission("tuition","approve_adjustments"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment approval permission required.",403);if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid adjustment request and approval reference are required.");r=await db.rpc("approve_tuition_adjustment_request",{p_request:s("id"),p_approval_reference:s("approval_reference")});break;
 case "reject_adjustment":if(!(await requirePermission("tuition","approve_adjustments"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment approval permission required.",403);if(!uuid(s("id"))||s("rejection_reason").trim().length<5||s("rejection_reason").length>1000)return fail("A valid adjustment request and rejection reason are required.");r=await db.rpc("reject_tuition_adjustment_request",{p_request:s("id"),p_rejection_reason:s("rejection_reason")});break;
 case "cancel_adjustment":if(!(await requirePermission("tuition","adjust"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Adjustment request permission required.",403);if(!uuid(s("id")))return fail("Invalid adjustment request.");r=await db.rpc("cancel_tuition_adjustment_request",{p_request:s("id")});break;
 case "payment":if(!(await requirePermission("tuition","record_payments")))return fail("Payment permission required.",403);if(!uuid(s("installment_id"))||!uuid(s("request_id")))return fail("A valid installment and payment request ID are required.");if(b.request_actor!==undefined){const {data,error}=await db.auth.getUser();if(error||!data.user||data.user.id!==s("request_actor"))return fail("Payment cashier changed; reconcile the pending request.",403);}if(!/^\d{1,16}(\.\d{1,2})?$/.test(s("amount"))||!/[1-9]/.test(s("amount")))return fail("Enter a positive amount with at most two decimal places.");r=await db.rpc("record_tuition_payment",{p_installment:s("installment_id"),p_amount:s("amount"),p_date:s("payment_date"),p_method:s("payment_method"),p_reference:s("reference_number")||null,p_request_id:s("request_id")});break;
 case "request_receipt_evidence_review":
  if(!(await requirePermission("tuition","request_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Receipt evidence review permission required.",403);
  if(!uuid(s("payment_id"))||s("evidence_reference").length<1||s("evidence_reference").length>1024||s("reason").length<5||s("reason").length>1000)return fail("Document the actual payment evidence and review reason.");
  r=await db.rpc("request_tuition_receipt_evidence_review",{p_payment:s("payment_id"),p_evidence_reference:s("evidence_reference"),p_reason:s("reason")});break;
 case "decide_receipt_evidence_review":
  if(!(await requirePermission("tuition","approve_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Receipt evidence decision permission required.",403);
  if(!uuid(s("id"))||!["approved","rejected"].includes(s("decision"))||s("decision_reference").length<1||s("decision_reference").length>1024)return fail("Review decision and documentary reference required.");
  r=await db.rpc("decide_tuition_receipt_evidence_review",{p_review:s("id"),p_decision:s("decision"),p_decision_reference:s("decision_reference")});break;
 case "request_payment_correction":{
  if(!(await requirePermission("tuition","request_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction request permission required.",403);
  if(!uuid(s("payment_id")))return fail("Select a valid original payment.");
  const type=s("type");
  if(!["refund","payment_reversal","receipt_void"].includes(type))return fail("Select a valid correction type.");
  if(s("reason_code").length<1||s("reason_code").length>120||s("reason_details").length<5||s("reason_details").length>1000)return fail("A configured reason and explanation of at least five characters are required.");
  if(s("policy_reference").length>1000||s("supporting_document_reference").length>1024||s("settlement_evidence_reference").length>1024)return fail("Evidence reference is too long.");
  const amount=type==="refund"?s("amount"):null;
  if(type==="refund"&&(!amount||!/^\d+(\.\d{1,2})?$/.test(amount)||Number(amount)<=0))return fail("Enter a valid positive refund amount.");
  if(type!=="refund"&&(s("amount")||s("refund_method")))return fail("Only refunds accept an amount and refund method.");
  r=await db.rpc("request_tuition_payment_correction",{p_payment:s("payment_id"),p_type:type,p_amount:amount,p_refund_method:type==="refund"?s("refund_method"):null,p_reason_code:s("reason_code"),p_reason_details:s("reason_details"),p_policy_reference:s("policy_reference")||null,p_supporting_document_reference:s("supporting_document_reference")||null,p_settlement_evidence_reference:s("settlement_evidence_reference")||null});
  break;
 }
 case "approve_payment_correction":
  if(!(await requirePermission("tuition","approve_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction approval permission required.",403);
  if(!uuid(s("id"))||s("approval_reference").length<1||s("approval_reference").length>120)return fail("A valid request and approval reference are required.");
  r=await db.rpc("approve_tuition_payment_correction",{p_request:s("id"),p_approval_reference:s("approval_reference")});break;
 case "reject_payment_correction":
  if(!(await requirePermission("tuition","approve_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction approval permission required.",403);
  if(!uuid(s("id"))||s("decision_reference").length<1||s("decision_reference").length>120||s("rejection_reason").length<5||s("rejection_reason").length>1000)return fail("A valid decision reference and rejection reason are required.");
  r=await db.rpc("reject_tuition_payment_correction",{p_request:s("id"),p_decision_reference:s("decision_reference"),p_reason:s("rejection_reason")});break;

 case "record_payment_correction_execution":
  if(!(await requirePermission("tuition","record_payment_correction_execution"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction execution permission required.",403);
  if(!uuid(s("correction_event_id"))||s("execution_reference").length<1||s("execution_reference").length>120||s("execution_evidence_reference").length>1024||!s("executed_at").includes("T")||!Number.isFinite(Date.parse(s("executed_at")) ))return fail("A valid correction event, execution reference and date are required.");
  r=await db.rpc("record_tuition_payment_correction_execution",{p_correction_event:s("correction_event_id"),p_execution_reference:s("execution_reference"),p_evidence_reference:s("execution_evidence_reference")||null,p_executed_at:s("executed_at")});break;
 case "confirm_payment_correction_settlement":
  if(!(await requirePermission("tuition","confirm_payment_correction_settlement"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction settlement permission required.",403);
  if(!uuid(s("execution_event_id"))||!["confirmed","failed"].includes(s("outcome"))||s("decision_reference").length<1||s("decision_reference").length>120||s("settlement_evidence_reference").length>1024)return fail("A valid execution attempt, outcome and decision reference are required.");
  r=await db.rpc("confirm_tuition_payment_correction_settlement",{p_execution_event:s("execution_event_id"),p_outcome:s("outcome"),p_decision_reference:s("decision_reference"),p_evidence_reference:s("settlement_evidence_reference")||null});break;
 case "cancel_payment_correction":
  if(!(await requirePermission("tuition","request_payment_corrections"))||!(await requirePermission("tuition","view"))||!(await requirePermission("student_finance","view")))return fail("Payment-correction request permission required.",403);
  if(!uuid(s("id")))return fail("Invalid correction request.");
  r=await db.rpc("cancel_tuition_payment_correction",{p_request:s("id")});break;
 default:return fail("Unknown tuition action.");}
 if(r.error){if(r.error.code==="PA005")return fail("Held receipt evidence conflicts with the current balance or correction evidence. Reconcile before approval.");if(r.error.code==="PA004")return fail("Review the legacy future-dated receipt before collecting this installment.");if(b.action==="payment"&&r.error.code==="PA003")return fail("Actual tuition receipts cannot be dated in the future.");if(b.action==="schedule"&&r.error.code==="PA001")return fail("No approved Student Finance academic options apply on this date. Configure and approve them in Institutional Configuration.");if(b.action==="schedule"&&r.error.code==="PA002")return fail("Select a study level and study mode approved for the effective date.");if(r.error.code==="42501")return fail("Not authorized.",403);if(r.error.code==="23505")return fail(b.action==="payment"?"This payment request was already recorded with different details. Check the receipt register before retrying.":"Tuition record already exists.",409);return fail("Tuition action failed validation.");}return NextResponse.json({success:true,id:r.data});
 }catch{return fail("Unable to complete tuition action.",500);}
}