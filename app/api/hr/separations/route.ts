import {hrHistoryPage,HR_HISTORY_PAGE_SIZE} from "@/src/lib/hr-history-page";
import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const text=(v:unknown,n:number,required=false)=>typeof v==="string"&&v.length<=n&&(!required||v.trim().length>0);
export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("hr","view")) || !(await requirePermission("hr","view_separations"))) return NextResponse.json({error:"You do not have permission to view HR history."},{status:403});
    const filters=hrHistoryPage(request);
    if(!filters) return NextResponse.json({error:"Invalid HR history filters."},{status:400});
    const s=await createClient();
    let query=s.from("hr_employee_separations").select("id,employee_id,separation_type,separation_reason,notice_date,proposed_separation_date,resulting_employment_status,notes,created_by,created_at,employee:hr_employees(id,employee_number,full_name,full_name_ku,full_name_ar),decisions:hr_employee_separation_decisions(decision,decision_note,decided_by,decided_at)").order("created_at",{ascending:false}).order("id",{ascending:false}).range(filters.offset,filters.offset+HR_HISTORY_PAGE_SIZE);
    if(filters.employee) query=query.eq("employee_id",filters.employee);
    if(filters.pending) query=query.is("decisions",null);
    const {data,error}=await query;
    if(error) throw error;
    const rows=(data??[]).slice(0,HR_HISTORY_PAGE_SIZE).map(({decisions,...row})=>{const latest=Array.isArray(decisions)?decisions[0]:decisions;return {...row,status:latest?.decision??"pending",decision:latest??null};});
    return NextResponse.json({success:true,separations:rows,page:filters.page,has_more:(data?.length??0)>HR_HISTORY_PAGE_SIZE},{headers:{"Cache-Control":"no-store"}});
  } catch { console.error("HR history query failed.");return NextResponse.json({error:"Unable to retrieve HR history."},{status:500}); }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","manage_separations")))return NextResponse.json({error:"You do not have permission to create separation requests."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(!uuid(b.employee_id)||!text(b.separation_type,100,true)||!text(b.separation_reason,100,true)||!dateOk(b.proposed_separation_date)||!(b.notice_date===null||b.notice_date===""||dateOk(b.notice_date))||!text(b.resulting_employment_status,100,true)||(b.notes!==undefined&&!text(b.notes,3000)))return NextResponse.json({error:"Enter valid separation details."},{status:400});if(b.notice_date&&String(b.notice_date)>String(b.proposed_separation_date))return NextResponse.json({error:"Notice date cannot be after the proposed separation date."},{status:400});const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.json({error:"Authentication required."},{status:401});const {data,error}=await s.from("hr_employee_separations").insert({employee_id:b.employee_id,separation_type:String(b.separation_type).trim(),separation_reason:String(b.separation_reason).trim(),notice_date:b.notice_date||null,proposed_separation_date:b.proposed_separation_date,resulting_employment_status:String(b.resulting_employment_status).trim(),notes:b.notes?String(b.notes).trim():null,created_by:user.id}).select("id").single();if(error){if(error.code==="42501")return NextResponse.json({error:"Permission or policy requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Employee or separation details do not match approved HR policy."},{status:400});if(error.code==="23505")return NextResponse.json({error:"A separation request already exists for this employee."},{status:409});throw error;}return NextResponse.json({success:true,id:data.id},{status:201});}catch{console.error("HR employee separation creation failed.");return NextResponse.json({error:"Unable to create separation request."},{status:500});}}
