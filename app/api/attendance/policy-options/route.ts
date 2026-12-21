import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const validDate=(v:string|null)=>Boolean(v&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v);
export async function GET(request:Request){
 try{
  const actions=["view","manage_schedules","approve_schedules","manage_assignments","approve_assignments"];
  const allowed=await Promise.all(actions.map(a=>requirePermission("attendance",a)));
  if(!allowed.some(Boolean))return NextResponse.json({error:"You do not have permission to view Attendance policy."},{status:403});
  const date=new URL(request.url).searchParams.get("date");
  if(!validDate(date))return NextResponse.json({error:"Enter a valid effective date."},{status:400});
  const s=await createClient(),{data,error}=await s.rpc("attendance_policy_options",{p_on_date:date});
  if(error){if(error.code==="42501")return NextResponse.json({error:"Attendance policy access is not authorized."},{status:403});throw error;}
  return NextResponse.json({success:true,policyOptions:data??{}},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance policy query failed.");return NextResponse.json({error:"Unable to retrieve Attendance policy."},{status:500});}
}