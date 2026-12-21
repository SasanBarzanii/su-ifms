import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const timeOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$/.test(v)&&!Number.isNaN(Date.parse(v));
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","calculate"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance calculation and HR access are required."},{status:403});
  const url=new URL(request.url),employee_id=url.searchParams.get("employee_id"),date=url.searchParams.get("date"),s=await createClient();
  const [e,r,d]=await Promise.all([
   s.from("hr_employees").select("id,employee_number,full_name").is("archived_at",null).order("employee_number").limit(5000),
   s.from("attendance_calculation_runs").select("id,employee_id,attendance_date,source_mode,schedule_assignment_scope,source_record_id,classification,metrics,reason,evidence_complete,created_by,created_at").order("created_at",{ascending:false}).limit(200),
   s.from("attendance_calculation_decisions").select("calculation_run_id,decision,decision_note,decided_by,decided_at").limit(500)
  ]);
  if(e.error||r.error||d.error)throw e.error||r.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.calculation_run_id,x]));
  let events:unknown[]=[];
  if(employee_id||date){
   if(!uuid(employee_id)||!dateOk(date))return NextResponse.json({error:"Provide a valid employee and date to retrieve biometric events."},{status:400});
   const x=await s.rpc("attendance_calculation_event_options",{p_employee_id:employee_id,p_attendance_date:date});if(x.error)throw x.error;events=x.data??[];
  }
  return NextResponse.json({success:true,employees:e.data??[],runs:(r.data??[]).map(x=>({...x,decision:decisions.get(x.id)??null})),events},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance calculation lookup failed.");return NextResponse.json({error:"Unable to retrieve attendance calculation data."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const s=await createClient();
  if(b.action==="decision"){
   if(!(await requirePermission("attendance","approve_calculations"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Calculation approval permission is required."},{status:403});
   if(!uuid(b.calculation_run_id)||!["approved","rejected"].includes(String(b.decision))||(b.decision_note!==undefined&&b.decision_note!==null&&(typeof b.decision_note!=="string"||b.decision_note.length>2000)))return NextResponse.json({error:"Enter a valid calculation decision."},{status:400});
   const {data,error}=await s.from("attendance_calculation_decisions").insert({calculation_run_id:b.calculation_run_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single();
   if(error){if(error.code==="42501")return NextResponse.json({error:"You cannot approve your own calculation or lack permission."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
   return NextResponse.json({success:true,id:data.id},{status:201});
  }
  if(!(await requirePermission("attendance","calculate"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance calculation, Attendance view and HR access are required."},{status:403});
  if(!uuid(b.employee_id)||!dateOk(b.attendance_date)||!["manual","biometric"].includes(String(b.source_mode))||
   (b.evidence_complete!==undefined&&typeof b.evidence_complete!=="boolean")||
   (b.sessions!==undefined&&(!Array.isArray(b.sessions)||b.sessions.length>64))||
   (b.biometric_event_ids!==undefined&&(!Array.isArray(b.biometric_event_ids)||b.biometric_event_ids.length>128||b.biometric_event_ids.some(x=>!uuid(x)))))
   return NextResponse.json({error:"Enter a valid employee, date, source and bounded evidence set."},{status:400});
  let sessions=(b.sessions??[]) as unknown[];
  let manualRecordId:string|null=null;
  if(b.source_mode==="manual"){
   if(sessions.length>0)return NextResponse.json({error:"Manual calculations use the approved Attendance Register record; do not submit session data."},{status:400});
   const {data:record,error:recordError}=await s.from("attendance_effective_daily_records").select("id,sessions").eq("employee_id",b.employee_id).eq("attendance_date",b.attendance_date).maybeSingle();
   if(recordError)throw recordError;
   if(!record)return NextResponse.json({error:"An approved Attendance Register record is required before manual calculation."},{status:409});
   sessions=(record.sessions??[]) as unknown[];
   manualRecordId=record.id;
  }
  if(sessions.some(item=>!item||typeof item!=="object"||Array.isArray(item)||Object.keys(item as Record<string,unknown>).some(k=>!["check_in_at","check_out_at"].includes(k))||
   !timeOk((item as Record<string,unknown>).check_in_at)||!timeOk((item as Record<string,unknown>).check_out_at)))
   return NextResponse.json({error:"Manual sessions require timezone-aware check-in and check-out timestamps."},{status:400});
  const {data,error}=await s.rpc("attendance_calculate_day",{
   p_employee_id:b.employee_id,p_attendance_date:b.attendance_date,p_source_mode:b.source_mode,
   p_sessions:sessions,p_biometric_event_ids:b.biometric_event_ids??[],p_evidence_complete:b.source_mode==='manual'?true:b.evidence_complete===true
  });
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to calculate attendance or confirm evidence completeness."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,result:{...data,source_record_id:manualRecordId}},{status:201});
 }catch{console.error("Attendance calculation request failed.");return NextResponse.json({error:"Unable to calculate attendance."},{status:500});}
}
