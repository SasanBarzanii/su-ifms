import {hrHistoryPage,HR_HISTORY_PAGE_SIZE} from "@/src/lib/hr-history-page";
import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const txt=(v:unknown,n:number)=>v===undefined||v===null||v===""||(typeof v==="string"&&v.length<=n);
export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("hr","view")) || !(await requirePermission("hr","view_leave_requests"))) return NextResponse.json({error:"You do not have permission to view HR history."},{status:403});
    const filters=hrHistoryPage(request);
    if(!filters) return NextResponse.json({error:"Invalid HR history filters."},{status:400});
    const s=await createClient();
    let query=s.from("hr_leave_requests").select("id,employee_id,leave_type,start_date,end_date,requested_units,measurement_unit,reason,notes,created_by,created_at,employee:hr_employees(id,employee_number,full_name,full_name_ku,full_name_ar),decisions:hr_leave_decisions(decision,decision_note,decided_by,decided_at,id)").order("created_at",{ascending:false}).order("id",{ascending:false}).range(filters.offset,filters.offset+HR_HISTORY_PAGE_SIZE);
    if(filters.employee) query=query.eq("employee_id",filters.employee);
    if(filters.pending) query=query.is("decisions",null);
    query=query.order("decided_at",{referencedTable:"decisions",ascending:false}).order("id",{referencedTable:"decisions",ascending:false}).limit(1,{referencedTable:"decisions"});
    const {data,error}=await query;
    if(error) throw error;
    const {data:{user}}=await s.auth.getUser();
    const rows=(data??[]).slice(0,HR_HISTORY_PAGE_SIZE).map(({decisions,...row})=>{const latest=Array.isArray(decisions)?decisions[0]:decisions;return {...row,status:latest?.decision??"pending",decision:latest??null,can_cancel:Boolean(user&&row.created_by===user.id)};});
    return NextResponse.json({success:true,requests:rows,page:filters.page,has_more:(data?.length??0)>HR_HISTORY_PAGE_SIZE},{headers:{"Cache-Control":"no-store"}});
  } catch { console.error("HR history query failed.");return NextResponse.json({error:"Unable to retrieve HR history."},{status:500}); }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","manage_leave_requests")))return NextResponse.json({error:"You do not have permission to create leave requests."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(!uuid(b.employee_id)||!dateOk(b.start_date)||!dateOk(b.end_date)||String(b.end_date)<String(b.start_date)||typeof b.requested_units!=="number"||!Number.isFinite(b.requested_units)||b.requested_units<=0||b.requested_units>99999999||typeof b.leave_type!=="string"||!b.leave_type.trim()||b.leave_type.length>100||typeof b.measurement_unit!=="string"||!b.measurement_unit.trim()||b.measurement_unit.length>100||!txt(b.reason,2000)||!txt(b.notes,3000))return NextResponse.json({error:"Enter valid leave request details."},{status:400});const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.json({error:"Authentication required."},{status:401});const {data,error}=await s.from("hr_leave_requests").insert({employee_id:b.employee_id,leave_type:b.leave_type.trim(),start_date:b.start_date,end_date:b.end_date,requested_units:b.requested_units,measurement_unit:b.measurement_unit.trim(),reason:b.reason?String(b.reason).trim():null,notes:b.notes?String(b.notes).trim():null,created_by:user.id}).select("id").single();if(error){if(error.code==="42501")return NextResponse.json({error:"Permission or approved HR policy requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Leave details must match approved HR policy and an active employee."},{status:400});throw error;}return NextResponse.json({success:true,id:data.id},{status:201});}catch{console.error("HR leave request creation failed.");return NextResponse.json({error:"Unable to create leave request."},{status:500});}}
