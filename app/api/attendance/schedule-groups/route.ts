import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export async function GET(){
 try{
  if(!(await requirePermission("attendance","view")))return NextResponse.json({error:"You do not have permission to view schedule groups."},{status:403});
  const s=await createClient();
  const [g,m,d]=await Promise.all([
   s.from("attendance_schedule_groups").select("id,group_code,name,name_ku,name_ar,is_active,created_at").order("name").limit(1000),
   s.from("attendance_schedule_group_members").select("id,group_id,employee_id,effective_from,effective_to,created_at").order("created_at",{ascending:false}).limit(5000),
   s.from("attendance_schedule_group_member_decisions").select("membership_id,decision,decision_note,decided_by,decided_at").limit(5000)
  ]);
  if(g.error||m.error||d.error)throw g.error||m.error||d.error;
  const decisions=new Map((d.data??[]).map(x=>[x.membership_id,x]));
  return NextResponse.json({success:true,groups:g.data??[],memberships:(m.data??[]).map(x=>({...x,status:decisions.get(x.id)?.decision??"pending",decision:decisions.get(x.id)??null}))},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance schedule groups query failed.");return NextResponse.json({error:"Unable to retrieve schedule groups."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance group management and HR access are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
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
