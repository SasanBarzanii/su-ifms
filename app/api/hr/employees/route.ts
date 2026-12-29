import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const validWorkEmail=(email:unknown)=>typeof email==="string"&&
 (email===""||/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()));
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const text=(v:unknown,n:number,required=false)=>typeof v==="string"&&v.length<=n&&(!required||v.trim().length>0);
export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("hr", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view HR records." }, { status: 403 });
    }
    const supabase = await createClient();
    const params = request ? new URL(request.url).searchParams : null;
    if (params?.has("page")) {
      const search = params.get("q")?.trim() ?? "";
      const pageString = params.get("page") ?? "";
      const page = Number(pageString);
      const pageSize = 50;
      if (!/^[1-9][0-9]*$/.test(pageString) || !Number.isSafeInteger(page) || (page - 1) * pageSize > 2_147_483_647 || search.length > 200) {
        return NextResponse.json({ error: "Invalid employee register pagination." }, { status: 400 });
      }
      const {data: result, error: pageError} = await supabase.rpc("hr_page_employees", {
        p_search: search, p_offset: (page - 1) * pageSize, p_limit: pageSize,
      });
      if (pageError?.code === "42501") return NextResponse.json({ error: "You do not have permission to view HR records." }, {status: 403});
      if (pageError || !result) throw new Error("Employee page query failed.");
      return NextResponse.json({success: true, ...result, page, pageSize}, {headers: {"Cache-Control": "no-store"}});
    }
    const { data, error } = await supabase.from("hr_employees")
      .select("id,employee_number,full_name,full_name_ku,full_name_ar,work_email,work_phone,job_title,employment_type,employment_status,appointment_date,separation_date,archived_at,created_at,updated_at")
      .order("created_at", { ascending: false }).limit(1000);
    if (error) throw error;
    let employees = (data ?? []).map((row) => ({ ...row, source_reference: null as string | null, notes: null as string | null }));
    if (employees.length && await requirePermission("hr", "view_sensitive")) {
      const { data: metadata, error: metadataError } = await supabase.rpc("hr_employee_restricted_metadata", {
        p_ids: employees.map((row) => row.id),
      });
      if (metadataError) throw metadataError;
      const byId = new Map<string, { id: string; source_reference: string | null; notes: string | null }>(
        (metadata ?? []).map((row: { id: string; source_reference: string | null; notes: string | null }) => [row.id, row]),
      );
      employees = employees.map((row) => ({ ...row, ...byId.get(row.id) }));
    }
    return NextResponse.json({ success: true, employees }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    console.error("HR employee register query failed.");
    return NextResponse.json({ error: "Unable to retrieve employee records." }, { status: 500 });
  }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","create")))return NextResponse.json({error:"You do not have permission to create employees."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
if(!text(b.employee_number,50,true)||!text(b.full_name,200,true)||!text(b.full_name_ku,200)||!text(b.full_name_ar,200)||!text(b.work_email,254)||!text(b.work_phone,50)||!text(b.job_title,200)||!text(b.employment_type,100,true)||!text(b.employment_status,100,true)||!dateOk(b.appointment_date)||(b.separation_date!==undefined&&b.separation_date!==null&&b.separation_date!=="")||(b.source_reference!==undefined&&!text(b.source_reference,200))||(b.notes!==undefined&&!text(b.notes,4000)))return NextResponse.json({error:"Enter valid employee details."},{status:400});
if(!validWorkEmail(b.work_email))return NextResponse.json({error:"Enter a valid work email."},{status:400});
if(b.separation_date)return NextResponse.json({error:"Separation dates must be recorded through the approved separation workflow."},{status:400});
if((b.source_reference||b.notes)&&!(await requirePermission("hr","manage_sensitive")))return NextResponse.json({error:"You do not have permission to manage restricted HR metadata."},{status:403});
const s=await createClient();const {data,error}=await s.from("hr_employees").insert({employee_number:String(b.employee_number).trim(),full_name:String(b.full_name).trim(),full_name_ku:b.full_name_ku?String(b.full_name_ku).trim():null,full_name_ar:b.full_name_ar?String(b.full_name_ar).trim():null,work_email:b.work_email?String(b.work_email).trim():null,work_phone:b.work_phone?String(b.work_phone).trim():null,job_title:b.job_title?String(b.job_title).trim():null,employment_type:String(b.employment_type).trim(),employment_status:String(b.employment_status).trim(),appointment_date:b.appointment_date,separation_date:null,source_reference:b.source_reference?String(b.source_reference).trim():null,notes:b.notes?String(b.notes).trim():null}).select("id").single();if(error){if(error.code==="23505")return NextResponse.json({error:"That employee number already exists."},{status:409});if(error.code==="42501")return NextResponse.json({error:"Approved HR policy or permission requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Employee details do not match approved HR policy."},{status:400});console.error("HR employee creation failed.");return NextResponse.json({error:"Unable to create employee record."},{status:500});}return NextResponse.json({success:true,id:data.id},{status:201});}catch{return NextResponse.json({error:"Unable to create employee record."},{status:500});}}
export async function PATCH(request:Request){try{if(!(await requirePermission("hr","archive")))return NextResponse.json({error:"You do not have permission to archive HR records."},{status:403});let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(typeof b.id!=="string"||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(b.id)||b.archive!==true)return NextResponse.json({error:"A valid employee and archive action are required."},{status:400});const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.json({error:"Authentication required."},{status:401});const {error}=await s.rpc("archive_hr_employee",{p_employee_id:b.id});if(error){if(error.code==="P0002")return NextResponse.json({error:"Employee record was not found or is already archived."},{status:404});if(error.code==="42501")return NextResponse.json({error:"You do not have permission to archive this record."},{status:403});console.error("HR archive failed.");return NextResponse.json({error:"Unable to archive employee record."},{status:500});}return NextResponse.json({success:true});}catch{return NextResponse.json({error:"Unable to archive employee record."},{status:500});}}

export async function PUT(request:Request){
 try{
  if(!(await requirePermission("hr","edit")))return NextResponse.json({error:"You do not have permission to edit employee records."},{status:403});
  let b:Record<string,unknown>;
  try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
  if(!uuid(b.id)||!text(b.full_name,200,true)||!text(b.full_name_ku,200)||!text(b.full_name_ar,200)||!text(b.work_email,254)||!text(b.work_phone,50)||!text(b.job_title,200)||!text(b.employment_type,100,true)||!text(b.employment_status,100,true)||!dateOk(b.appointment_date)||(b.separation_date!==undefined&&b.separation_date!==null&&b.separation_date!=="")||(b.source_reference!==undefined&&!text(b.source_reference,200))||(b.notes!==undefined&&!text(b.notes,4000))){
   return NextResponse.json({error:"Enter valid employee details."},{status:400});
  }
  if(!validWorkEmail(b.work_email))return NextResponse.json({error:"Enter a valid work email."},{status:400});
  if(b.separation_date)return NextResponse.json({error:"Separation dates must be recorded through the approved separation workflow."},{status:400});
  if ((b.source_reference!==undefined||b.notes!==undefined)&&!(await requirePermission("hr","manage_sensitive"))) {
   return NextResponse.json({error:"You do not have permission to manage restricted HR metadata."},{status:403});
  }
  const s=await createClient();
  const {data,error}=await s.from("hr_employees").update({
   full_name:String(b.full_name).trim(),full_name_ku:b.full_name_ku?String(b.full_name_ku).trim():null,
   full_name_ar:b.full_name_ar?String(b.full_name_ar).trim():null,
   work_email:b.work_email?String(b.work_email).trim():null,work_phone:b.work_phone?String(b.work_phone).trim():null,
   job_title:b.job_title?String(b.job_title).trim():null,employment_type:String(b.employment_type).trim(),
   employment_status:String(b.employment_status).trim(),appointment_date:b.appointment_date,
   ...(b.source_reference!==undefined?{source_reference:b.source_reference?String(b.source_reference).trim():null}:{}),
   ...(b.notes!==undefined?{notes:b.notes?String(b.notes).trim():null}:{}),
   updated_by:(await s.auth.getUser()).data.user?.id,updated_at:new Date().toISOString()
  }).eq("id",b.id).is("archived_at",null).select("id").maybeSingle();
  if(error){
   if(error.code==="42501")return NextResponse.json({error:"Approved HR policy or permission requirements were not met."},{status:403});
   if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Employee details do not match approved HR policy."},{status:400});
   console.error("HR employee update failed.");return NextResponse.json({error:"Unable to update employee record."},{status:500});
  }
  if(!data)return NextResponse.json({error:"Employee record was not found or is archived."},{status:404});
  return NextResponse.json({success:true,id:data.id});
 }catch{return NextResponse.json({error:"Unable to update employee record."},{status:500});}
}
