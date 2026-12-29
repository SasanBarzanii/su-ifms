import {hrHistoryPage,HR_HISTORY_PAGE_SIZE} from "@/src/lib/hr-history-page";
import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const txt=(v:unknown,n:number,required=false)=>typeof v==="string"&&v.length<=n&&(!required||v.trim().length>0);
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("hr","view"))) return NextResponse.json({error:"You do not have permission to view HR history."},{status:403});
    const filters=hrHistoryPage(request);
    if(!filters || filters.pending) return NextResponse.json({error:"Invalid HR history filters."},{status:400});
    const s=await createClient();
    let query=s.from("hr_employee_assignments").select("id,employee_id,organisational_unit_id,assignment_type,assignment_reason,position_title,effective_from,source_reference,notes,created_at,employee:hr_employees(id,employee_number,full_name,full_name_ku,full_name_ar),unit:hr_organisational_units(id,unit_code,name,name_ku,name_ar)").order("effective_from",{ascending:false}).order("id",{ascending:false}).range(filters.offset,filters.offset+HR_HISTORY_PAGE_SIZE);
    if(filters.employee) query=query.eq("employee_id",filters.employee);
    const {data,error}=await query;
    if(error) throw error;
    const rows=(data??[]).slice(0,HR_HISTORY_PAGE_SIZE);
    return NextResponse.json({success:true,assignments:rows,page:filters.page,has_more:(data?.length??0)>HR_HISTORY_PAGE_SIZE},{headers:{"Cache-Control":"no-store"}});
  } catch { console.error("HR history query failed.");return NextResponse.json({error:"Unable to retrieve HR history."},{status:500}); }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","manage_assignments")))return NextResponse.json({error:"You do not have permission to manage employee assignments."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(!uuid(b.employee_id)||!uuid(b.organisational_unit_id)||!txt(b.assignment_type,100,true)||!(b.assignment_reason===null||b.assignment_reason===""||txt(b.assignment_reason,200))||!(b.position_title===null||b.position_title===""||txt(b.position_title,200))||!dateOk(b.effective_from)||(b.source_reference!==undefined&&!txt(b.source_reference,200))||(b.notes!==undefined&&!txt(b.notes,2000)))return NextResponse.json({error:"Enter valid employee assignment details."},{status:400});const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.json({error:"Authentication required."},{status:401});const {data,error}=await s.from("hr_employee_assignments").insert({employee_id:b.employee_id,organisational_unit_id:b.organisational_unit_id,assignment_type:String(b.assignment_type).trim(),assignment_reason:b.assignment_reason?String(b.assignment_reason).trim():null,position_title:b.position_title?String(b.position_title).trim():null,effective_from:b.effective_from,source_reference:b.source_reference?String(b.source_reference).trim():null,notes:b.notes?String(b.notes).trim():null,created_by:user.id}).select("id").single();if(error){if(error.code==="23505")return NextResponse.json({error:"An assignment already exists for this employee on that effective date."},{status:409});if(error.code==="42501")return NextResponse.json({error:"Approved HR policy or permission requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Assignment details do not match approved HR policy."},{status:400});throw error;}return NextResponse.json({success:true,id:data.id},{status:201});}catch{console.error("HR assignment creation failed.");return NextResponse.json({error:"Unable to record employee assignment."},{status:500});}}
