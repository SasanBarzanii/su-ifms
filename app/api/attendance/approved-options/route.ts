import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const validDate=(s:string)=>/^\d{4}-\d{2}-\d{2}$/.test(s)&&!Number.isNaN(Date.parse(s+"T00:00:00Z"))&&new Date(s+"T00:00:00Z").toISOString().slice(0,10)===s;
const uuid=(s:string)=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s);

export async function GET(request:Request){
 try {
  const p=new URL(request.url).searchParams;
  const kind=p.get("kind"),search=(p.get("q")??"").trim(),page=p.get("page")??"1",
    date=p.get("date"),end=p.get("end"),selected=p.get("selected");
  if((kind!=="schedule"&&kind!=="calculation"&&kind!=="calendar"&&kind!=="group"&&kind!=="classification"&&kind!=="device"&&kind!=="department")||search.length>200||
   !/^[1-9]\d{0,4}$/.test(page)||Number(page)>20000||
   (date!==null&&!validDate(date))||(end!==null&&!validDate(end))||
   (date&&end&&date>end)||(selected!==null&&!uuid(selected))||((kind==="calculation"||kind==="group")&&end!==null)){
   return NextResponse.json({error:"Invalid picker bounds."},{status:400});
  }
  if(!(await requirePermission("attendance","view"))||(kind!=="calendar"&&!(await requirePermission("hr","view")))||
   (kind==="calculation"&&!(await requirePermission("attendance","calculate_financial_impacts"))&&!(await requirePermission("attendance","manage_financial_events")))){
   return NextResponse.json({error:"Attendance selection permissions are required."},{status:403});
  }
  const s=await createClient();
  const args={p_search:search,p_offset:(Number(page)-1)*40,p_limit:40,p_on:date,p_selected:selected};
  const {data,error}=kind==="schedule"?await s.rpc("attendance_approved_schedule_picker",{...args,p_end:end}):kind==="calculation"?await s.rpc("attendance_approved_calculation_picker",args):kind==="classification"||kind==="device"?await s.rpc("attendance_financial_device_picker",{p_kind:kind,p_search:search,p_offset:args.p_offset,p_limit:40,p_selected:selected}):await s.rpc("attendance_calendar_group_picker",{...args,p_kind:kind,p_end:end});
  if(error?.code==="42501")return NextResponse.json({error:"Attendance selection permissions are required."},{status:403});
  if(error?.code==="22023")return NextResponse.json({error:"Invalid picker bounds."},{status:400});
  if(error)throw error;
  return NextResponse.json(data,{headers:{"Cache-Control":"no-store"}});
 }catch{
  return NextResponse.json({error:"Unable to load approved Attendance options."},{status:500});
 }
}
