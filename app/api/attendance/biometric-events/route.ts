import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const timeOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$/.test(v)&&!Number.isNaN(Date.parse(v));
export async function GET(request:Request){
 try{
  if((!(await requirePermission("attendance","import_device_events"))&&!(await requirePermission("attendance","review_device_events")))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const page=new URL(request.url).searchParams.get("page")??"1";
  if(!/^[1-9]\d{0,4}$/.test(page)||Number(page)>20000) return NextResponse.json({error:"Invalid biometric event page."},{status:400});
  const client=await createClient(),offset=(Number(page)-1)*50;
  const events=await client.from("attendance_biometric_events")
   .select("id,sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,mapping_id,employee_id,event_status,received_at")
   .order("occurred_at",{ascending:false}).order("id",{ascending:false}).range(offset,offset+50);
  if(events.error) throw events.error;
  const rows=(events.data??[]).slice(0,50);
  const decisions=rows.length?await client.from("attendance_biometric_event_decisions")
   .select("event_id,decision,decision_note,decided_by,decided_at").in("event_id",rows.map(row=>row.id)):null;
  if(decisions?.error) throw decisions.error;
  const byEvent=new Map((decisions?.data??[]).map(row=>[row.event_id,row]));
  return NextResponse.json({success:true,events:rows.map(row=>({...row,decision:byEvent.get(row.id)??null})),
   has_more:(events.data?.length??0)>50},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Biometric event lookup failed.");return NextResponse.json({error:"Unable to retrieve biometric events."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("attendance","import_device_events"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Biometric import, Attendance view and HR view permissions are required."},{status:403});
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  if(!uuid(b.device_id)||!["generic_pull","generic_push","file_import","api_connector"].includes(String(b.adapter_key))||!timeOk(b.started_at)||!timeOk(b.finished_at)||Date.parse(String(b.finished_at))<Date.parse(String(b.started_at))||
   !Array.isArray(b.events)||b.events.length>1000||(b.error_summary!==undefined&&b.error_summary!==null&&(typeof b.error_summary!=="string"||b.error_summary.length>2000)))return NextResponse.json({error:"Enter a valid device batch with no more than 1,000 events."},{status:400});
  const events=b.events as unknown[];
  for(const item of events){
   if(!item||typeof item!=="object"||Array.isArray(item))return NextResponse.json({error:"Each event must be an object."},{status:400});
   const e=item as Record<string,unknown>;
   if(Object.keys(e).some(k=>!["source_event_key","device_user_key","occurred_at","event_kind"].includes(k))||
    typeof e.source_event_key!=="string"||! /^[0-9a-f]{64}$/i.test(e.source_event_key)||
    typeof e.device_user_key!=="string"||!e.device_user_key.trim()||e.device_user_key.length>200||!timeOk(e.occurred_at)||
    !["entry","exit","unknown"].includes(String(e.event_kind)))return NextResponse.json({error:"Events may contain only a SHA-256 source fingerprint, device identity key, timezone-aware timestamp and event kind."},{status:400});
  }
  const s=await createClient(),{data,error}=await s.rpc("attendance_ingest_biometric_batch",{
   p_device_id:b.device_id,p_adapter_key:b.adapter_key,p_started_at:b.started_at,p_finished_at:b.finished_at,p_events:events,p_error_summary:typeof b.error_summary==="string"?b.error_summary:null
  });
  if(error){if(error.code==="42501")return NextResponse.json({error:"You are not authorized to import events for this device."},{status:403});if(error.code==="P0001"||error.code==="23514"||error.code==="22P02")return NextResponse.json({error:error.message},{status:400});throw error;}
  return NextResponse.json({success:true,...data},{status:201});
 }catch{console.error("Biometric event batch ingestion failed.");return NextResponse.json({error:"Unable to ingest the biometric event batch."},{status:500});}
}
