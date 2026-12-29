import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const text=(v:unknown,n:number)=>typeof v==="string"&&v.trim().length>0&&v.length<=n;
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view holidays."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const a=await s.from("attendance_holiday_entries").select("id,calendar_id,holiday_type,name,name_ku,name_ar,date_start,date_end,notes,created_by,created_at").order("date_start",{ascending:true}).order("id",{ascending:false}).range(page.offset,page.end);
  if(a.error)throw a.error;
  const rows=(a.data??[]).slice(0,attendanceRegisterPageSize);
  const b=rows.length?await s.from("attendance_holiday_entry_decisions").select("holiday_entry_id,decision,decision_note,decided_by,decided_at").in("holiday_entry_id",rows.map(x=>x.id)):{data:[],error:null};
  if(b.error)throw b.error;
  const decisions=new Map((b.data??[]).map(x=>[x.holiday_entry_id,x]));
  return NextResponse.json({success:true,holidays:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null})),page:page.page,has_more:(a.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance holiday query failed.");return NextResponse.json({error:"Unable to retrieve holidays."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_calendars")))return NextResponse.json({error:"You do not have permission to create holiday entries."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.calendar_id)||!text(b.holiday_type,100)||!text(b.name,200)||!dateOk(b.date_start)||!dateOk(b.date_end)||String(b.date_end)<String(b.date_start)||
   !(b.notes===undefined||b.notes===null||typeof b.notes==="string"&&b.notes.length<=2000)||
   ![b.name_ku,b.name_ar].every(v=>v===undefined||v===null||typeof v==="string"&&v.length<=200))
   return NextResponse.json({error:"Enter a valid holiday type, name and date range."},{status:400});
  const s=await createClient(),{data,error}=await s.from("attendance_holiday_entries").insert({
   calendar_id:b.calendar_id,holiday_type:String(b.holiday_type).trim(),name:String(b.name).trim(),name_ku:b.name_ku?String(b.name_ku).trim():null,name_ar:b.name_ar?String(b.name_ar).trim():null,
   date_start:b.date_start,date_end:b.date_end,notes:typeof b.notes==="string"?b.notes.trim()||null:null
  }).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this holiday entry."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance holiday entry creation failed.");return NextResponse.json({error:"Unable to create holiday entry."},{status:500});}
}