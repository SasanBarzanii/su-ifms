import {hrHistoryPage,HR_HISTORY_PAGE_SIZE} from "@/src/lib/hr-history-page";
import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const txt=(v:unknown,n:number)=>v===undefined||v===null||v===""||typeof v==="string"&&v.length<=n;
export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("hr","view")) || !(await requirePermission("hr","view_performance_reviews"))) return NextResponse.json({error:"You do not have permission to view HR history."},{status:403});
    const filters=hrHistoryPage(request);
    if(!filters) return NextResponse.json({error:"Invalid HR history filters."},{status:400});
    const s=await createClient();
    let query=s.from("hr_performance_reviews").select("id,employee_id,review_type,period_start,period_end,policy_setting_id,rating,review_summary,strengths,development_areas,goals,notes,created_by,created_at,employee:hr_employees(id,employee_number,full_name,full_name_ku,full_name_ar),decisions:hr_performance_review_decisions(decision,decision_note,decided_by,decided_at)").order("created_at",{ascending:false}).order("id",{ascending:false}).range(filters.offset,filters.offset+HR_HISTORY_PAGE_SIZE);
    if(filters.employee) query=query.eq("employee_id",filters.employee);
    if(filters.pending) query=query.is("decisions",null);
    const {data,error}=await query;
    if(error) throw error;
    const rows=(data??[]).slice(0,HR_HISTORY_PAGE_SIZE).map(({decisions,...row})=>{const latest=Array.isArray(decisions)?decisions[0]:decisions;return {...row,status:latest?.decision??"pending",decision:latest??null};});
    return NextResponse.json({success:true,reviews:rows,page:filters.page,has_more:(data?.length??0)>HR_HISTORY_PAGE_SIZE},{headers:{"Cache-Control":"no-store"}});
  } catch { console.error("HR history query failed.");return NextResponse.json({error:"Unable to retrieve HR history."},{status:500}); }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","manage_performance_reviews")))return NextResponse.json({error:"You do not have permission to create performance reviews."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(!uuid(b.employee_id)||typeof b.review_type!=="string"||!b.review_type.trim()||b.review_type.length>100||typeof b.rating!=="string"||!b.rating.trim()||b.rating.length>100||!dateOk(b.period_start)||!dateOk(b.period_end)||String(b.period_end)<String(b.period_start)||!txt(b.review_summary,4000)||!txt(b.strengths,4000)||!txt(b.development_areas,4000)||!txt(b.goals,4000)||!txt(b.notes,3000))return NextResponse.json({error:"Enter valid performance review details."},{status:400});const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.json({error:"Authentication required."},{status:401});const {data,error}=await s.from("hr_performance_reviews").insert({employee_id:b.employee_id,review_type:b.review_type.trim(),period_start:b.period_start,period_end:b.period_end,rating:b.rating.trim(),review_summary:b.review_summary?String(b.review_summary).trim():null,strengths:b.strengths?String(b.strengths).trim():null,development_areas:b.development_areas?String(b.development_areas).trim():null,goals:b.goals?String(b.goals).trim():null,notes:b.notes?String(b.notes).trim():null,created_by:user.id}).select("id").single();if(error){if(error.code==="42501")return NextResponse.json({error:"Permission or maker-checker requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Employee, review period or rating does not match approved HR policy."},{status:400});if(error.code==="23505")return NextResponse.json({error:"A review already exists for this employee and period."},{status:409});throw error;}return NextResponse.json({success:true,id:data.id},{status:201});}catch{console.error("HR performance review creation failed.");return NextResponse.json({error:"Unable to create performance review."},{status:500});}}
