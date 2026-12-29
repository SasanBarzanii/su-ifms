import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view schedule groups."},{status:403});
  const page=attendanceRegisterPage(request);
  if(!page)return NextResponse.json({error:"Invalid Attendance history page."},{status:400});
  const s=await createClient();
  const m=await s.from("attendance_schedule_group_members").select("id,group_id,employee_id,effective_from,effective_to,ends_membership_id,created_at").order("created_at",{ascending:false}).order("id",{ascending:false}).range(page.offset,page.end);
  if(m.error)throw m.error;
  const rows=(m.data??[]).slice(0,attendanceRegisterPageSize);
  const ids=[...new Set(rows.map(x=>x.group_id))];
  const [d,g]=rows.length?await Promise.all([
   s.from("attendance_schedule_group_member_decisions").select("membership_id,decision,decision_note,decided_by,decided_at").in("membership_id",rows.map(x=>x.id)),
   s.from("attendance_schedule_groups").select("id,group_code,name,name_ku,name_ar,is_active,created_at").in("id",ids)
  ]):[{data:[],error:null},{data:[],error:null}];
  if(g.error||d.error)throw g.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.membership_id,x]));
  const originals=rows.filter(x=>!x.ends_membership_id&&!x.effective_to&&decisions.get(x.id)?.decision==="approved").map(x=>x.id);
  const ends=originals.length?await s.rpc("attendance_group_membership_end_states",{p_membership_ids:originals}):{data:[],error:null};
  if(ends.error)throw ends.error;
  const endStates=new Map<string,{end_request_id:string;end_date:string;end_status:string}>((ends.data??[]).map((x:{membership_id:string;end_request_id:string;end_date:string;end_status:string})=>[x.membership_id,x]));
  return NextResponse.json({success:true,groups:g.data??[],memberships:rows.map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null,end_state:endStates.get(x.id)??null})),page:page.page,has_more:(m.data?.length??0)>attendanceRegisterPageSize},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance schedule groups query failed.");return NextResponse.json({error:"Unable to retrieve schedule groups."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance group management and HR access are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(typeof b.group_code!=="string"||!b.group_code.trim()||b.group_code.length>80||typeof b.name!=="string"||!b.name.trim()||b.name.length>200||
   (b.name_ku!==undefined&&b.name_ku!==null&&(typeof b.name_ku!=="string"||b.name_ku.length>200))||
   (b.name_ar!==undefined&&b.name_ar!==null&&(typeof b.name_ar!=="string"||b.name_ar.length>200)))
   return NextResponse.json({error:"Enter a group code and name; translated names are optional."},{status:400});
  const s=await createClient();
  const {data,error}=await s.from("attendance_schedule_groups").insert({group_code:b.group_code.trim(),name:b.name.trim(),name_ku:b.name_ku||null,name_ar:b.name_ar||null}).select("id").single();
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this group."},{status:403});if(error.code==="23505"||error.code==="23514")return NextResponse.json({error:"The group code is already used or the details are invalid."},{status:400});throw error;}
  return NextResponse.json({success:true,id:data.id},{status:201});
 }catch{console.error("Attendance schedule group creation failed.");return NextResponse.json({error:"Unable to create schedule group."},{status:500});}
}
