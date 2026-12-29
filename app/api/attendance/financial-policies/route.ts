import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {attendanceRegisterPage,attendanceRegisterPageSize} from "@/src/lib/attendance-register-page";
import {requirePermission} from "@/src/lib/authorization";
const uuid=(v:unknown)=>typeof v==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const forbidden=(error:unknown)=>error&&typeof error==="object"&&"code" in error&&(error as {code:string}).code==="42501";
const invalid=(error:unknown)=>error&&typeof error==="object"&&"code" in error&&["P0001","23514","22P02","23505"].includes((error as {code:string}).code);
export async function GET(request?:Request){
 try{
  if(!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance and HR view permissions are required."},{status:403});
  const s=await createClient();
  const vPage=attendanceRegisterPage(request,"values_page");
  const aPage=attendanceRegisterPage(request,"assignments_page");
  const pPage=attendanceRegisterPage(request,"policies_page");
  const iPage=attendanceRegisterPage(request,"impacts_page");
  const oPage=attendanceRegisterPage(request,"otherEvents_page");
  if(!vPage||!aPage||!pPage||!iPage||!oPage)return NextResponse.json({error:"Invalid page."},{status:400});
  const [v,a,p,i,o,c]=await Promise.all([
   s.from("attendance_financial_classification_values").select("*").order("created_at",{ascending:false}).order("id",{ascending:false}).range(vPage.offset,vPage.end),
   s.from("attendance_employee_financial_classifications").select("*").order("created_at",{ascending:false}).order("id",{ascending:false}).range(aPage.offset,aPage.end),
   s.from("attendance_financial_policy_versions").select("*").order("created_at",{ascending:false}).order("id",{ascending:false}).range(pPage.offset,pPage.end),
   s.from("attendance_financial_impacts").select("*").order("created_at",{ascending:false}).order("id",{ascending:false}).range(iPage.offset,iPage.end),
   s.from("attendance_financial_other_events").select("*").order("created_at",{ascending:false}).order("id",{ascending:false}).range(oPage.offset,oPage.end),
   s.from("currencies").select("currency_code,currency_name").order("currency_code")
  ]);
  const error=v.error||a.error||p.error||i.error||o.error||c.error;if(error)throw error;
  const vRows=(v.data??[]).slice(0,attendanceRegisterPageSize);
  const aRows=(a.data??[]).slice(0,attendanceRegisterPageSize);
  const pRows=(p.data??[]).slice(0,attendanceRegisterPageSize);
  const iRows=(i.data??[]).slice(0,attendanceRegisterPageSize);
  const oRows=(o.data??[]).slice(0,attendanceRegisterPageSize);
  const [vd,ad,pd,id,od,e,labels]=await Promise.all([
   vRows.length?s.from("attendance_financial_classification_value_decisions").select("*").in("classification_value_id",vRows.map(x=>x.id)):{data:[],error:null},
   aRows.length?s.from("attendance_employee_financial_classification_decisions").select("*").in("assignment_id",aRows.map(x=>x.id)):{data:[],error:null},
   pRows.length?s.from("attendance_financial_policy_decisions").select("*").in("policy_version_id",pRows.map(x=>x.id)):{data:[],error:null},
   iRows.length?s.from("attendance_financial_impact_decisions").select("*").in("impact_id",iRows.map(x=>x.id)):{data:[],error:null},
   oRows.length?s.from("attendance_financial_other_event_decisions").select("*").in("other_event_id",oRows.map(x=>x.id)):{data:[],error:null},
   [...aRows,...iRows,...oRows].length?s.from("hr_employees").select("id,employee_number,full_name").in("id",[...new Set([...aRows,...iRows,...oRows].map(x=>x.employee_id))]):{data:[],error:null},
   [...aRows,...pRows].length?s.from("attendance_financial_classification_values").select("id,classification_type,classification_code,label,label_ku,label_ar").in("id",[...new Set([...aRows,...pRows].map(x=>x.classification_value_id))]):{data:[],error:null}
  ]);
  const decisionError=vd.error||ad.error||pd.error||id.error||od.error||e.error||labels.error;if(decisionError)throw decisionError;
  const vm=new Map((vd.data??[]).map(x=>[x.classification_value_id,x]));
  const am=new Map((ad.data??[]).map(x=>[x.assignment_id,x]));
  const pm=new Map((pd.data??[]).map(x=>[x.policy_version_id,x]));
  const im=new Map((id.data??[]).map(x=>[x.impact_id,x]));
  const om=new Map((od.data??[]).map(x=>[x.other_event_id,x]));
  return NextResponse.json({success:true,values:vRows.map(x=>({...x,decision:vm.get(x.id)??null})),values_more:(v.data??[]).length>attendanceRegisterPageSize,assignments:aRows.map(x=>({...x,decision:am.get(x.id)??null})),assignments_more:(a.data??[]).length>attendanceRegisterPageSize,policies:pRows.map(x=>({...x,decision:pm.get(x.id)??null})),policies_more:(p.data??[]).length>attendanceRegisterPageSize,impacts:iRows.map(x=>({...x,decision:im.get(x.id)??null})),impacts_more:(i.data??[]).length>attendanceRegisterPageSize,otherEvents:oRows.map(x=>({...x,decision:om.get(x.id)??null})),otherEvents_more:(o.data??[]).length>attendanceRegisterPageSize,currencies:c.data??[],employees:e.data??[],valueLabels:labels.data??[]},{headers:{"Cache-Control":"no-store"}});
 }catch{console.error("Attendance financial policy lookup failed.");return NextResponse.json({error:"Unable to retrieve Attendance financial policies."},{status:500});}
}
export async function POST(request:Request){
 try{
  let b:Record<string,unknown>;try{b=await request.json();if(!b||typeof b!=="object"||Array.isArray(b))throw new Error("Invalid request body.");}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const s=await createClient();let result:unknown=null,error:unknown=null;
  if(b.action==="create_value"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","manage_financial_classifications"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance, HR and financial classification management permissions are required."},{status:403});
   if(typeof b.classification_type!=="string"||!b.classification_type.trim()||b.classification_type.length>100||typeof b.classification_code!=="string"||!b.classification_code.trim()||b.classification_code.length>80||typeof b.label!=="string"||!b.label.trim()||b.label.length>200)return NextResponse.json({error:"Enter a classification type, code and label."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_classification_values").insert({classification_type:b.classification_type.trim(),classification_code:b.classification_code.trim(),label:b.label.trim(),label_ku:typeof b.label_ku==="string"?b.label_ku.trim()||null:null,label_ar:typeof b.label_ar==="string"?b.label_ar.trim()||null:null,description:typeof b.description==="string"?b.description.trim()||null:null}).select("id").single());
  }else if(b.action==="decide_value"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","approve_financial_classifications")))return NextResponse.json({error:"Attendance view and financial classification approval permissions are required."},{status:403});
   if(!uuid(b.classification_value_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid classification decision."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_classification_value_decisions").insert({classification_value_id:b.classification_value_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single());
  }else if(b.action==="assign_employee"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","manage_financial_classifications"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance, HR and employee classification management permissions are required."},{status:403});
   if(!uuid(b.employee_id)||!uuid(b.classification_value_id)||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||(b.effective_to&&String(b.effective_to)<String(b.effective_from)))return NextResponse.json({error:"Enter a valid employee, classification value and effective period."},{status:400});
   ({data:result,error}=await s.from("attendance_employee_financial_classifications").insert({employee_id:b.employee_id,classification_value_id:b.classification_value_id,effective_from:b.effective_from,effective_to:b.effective_to||null,assignment_reason:typeof b.assignment_reason==="string"?b.assignment_reason.trim()||null:null}).select("id").single());
  }else if(b.action==="decide_assignment"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","approve_financial_classifications"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance, HR and employee classification approval permissions are required."},{status:403});
   if(!uuid(b.assignment_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid assignment decision."},{status:400});
   ({data:result,error}=await s.from("attendance_employee_financial_classification_decisions").insert({assignment_id:b.assignment_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single());
  }else if(b.action==="create_policy"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","manage_financial_policies")))return NextResponse.json({error:"Attendance view and financial policy management permissions are required."},{status:403});
   if(typeof b.policy_code!=="string"||!b.policy_code.trim()||b.policy_code.length>80||!uuid(b.classification_value_id)||typeof b.name!=="string"||!b.name.trim()||b.name.length>200||!dateOk(b.effective_from)||(b.effective_to!==null&&b.effective_to!==undefined&&b.effective_to!==""&&!dateOk(b.effective_to))||(b.effective_to&&String(b.effective_to)<String(b.effective_from))||(b.policy_priority!==undefined&&b.policy_priority!==null&&(!Number.isInteger(b.policy_priority)||Number(b.policy_priority)<0))||!b.rules||typeof b.rules!=="object"||Array.isArray(b.rules))return NextResponse.json({error:"Enter a valid policy, classification, rules and effective period."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_policy_versions").insert({policy_code:b.policy_code.trim(),classification_value_id:b.classification_value_id,name:b.name.trim(),name_ku:typeof b.name_ku==="string"?b.name_ku.trim()||null:null,name_ar:typeof b.name_ar==="string"?b.name_ar.trim()||null:null,description:typeof b.description==="string"?b.description.trim()||null:null,effective_from:b.effective_from,effective_to:b.effective_to||null,policy_priority:typeof b.policy_priority==="number"?b.policy_priority:null,rules:b.rules}).select("id,version").single());
  }else if(b.action==="decide_policy"){
   if(!(await requirePermission("attendance","view"))||!(await requirePermission("attendance","approve_financial_policies")))return NextResponse.json({error:"Attendance view and financial policy approval permissions are required."},{status:403});
   if(!uuid(b.policy_version_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid policy decision."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_policy_decisions").insert({policy_version_id:b.policy_version_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single());
  }else if(b.action==="calculate_impacts"){
   if(!(await requirePermission("attendance","calculate_financial_impacts"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Financial impact calculation requires Attendance and HR view permissions."},{status:403});
   if(!uuid(b.calculation_run_id))return NextResponse.json({error:"An approved calculation run is required."},{status:400});
   ({data:result,error}=await s.rpc("attendance_calculate_financial_impacts",{p_calculation_run_id:b.calculation_run_id}));
  }else if(b.action==="create_other_event"){
   if(!(await requirePermission("attendance","manage_financial_events"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Additional financial event management permission is required."},{status:403});
   if(!uuid(b.calculation_run_id)||typeof b.event_code!=="string"||b.event_code.length<2||b.event_code.length>80||!/^[a-z][a-z0-9_]{1,79}$/.test(b.event_code)||["full_day_absence","partial_absence","lateness","early_departure"].includes(b.event_code)||typeof b.quantity!=="number"||!Number.isFinite(b.quantity)||b.quantity<0||typeof b.quantity_unit!=="string"||!b.quantity_unit.trim()||b.quantity_unit.length>50||typeof b.event_reason!=="string"||!b.event_reason.trim()||b.event_reason.length>2000)return NextResponse.json({error:"Enter a valid approved calculation, event code, quantity, unit and reason."},{status:400});
   const run=await s.from("attendance_calculation_runs").select("employee_id,attendance_date").eq("id",b.calculation_run_id).single();if(run.error)throw run.error;
   ({data:result,error}=await s.from("attendance_financial_other_events").insert({calculation_run_id:b.calculation_run_id,employee_id:run.data.employee_id,attendance_date:run.data.attendance_date,event_code:b.event_code,quantity:b.quantity,quantity_unit:b.quantity_unit.trim(),event_reason:b.event_reason.trim()}).select("id").single());
  }else if(b.action==="decide_other_event"){
   if(!(await requirePermission("attendance","approve_financial_events"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Additional financial event approval requires Attendance and HR view permissions."},{status:403});
   if(!uuid(b.other_event_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid additional event decision."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_other_event_decisions").insert({other_event_id:b.other_event_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single());
  }else if(b.action==="decide_impact"){
   if(!(await requirePermission("attendance","approve_financial_impacts"))||!(await requirePermission("attendance","view"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Financial impact approval requires Attendance and HR view permissions."},{status:403});
   if(!uuid(b.impact_id)||!["approved","rejected"].includes(String(b.decision)))return NextResponse.json({error:"Enter a valid impact decision."},{status:400});
   ({data:result,error}=await s.from("attendance_financial_impact_decisions").insert({impact_id:b.impact_id,decision:b.decision,decision_note:typeof b.decision_note==="string"?b.decision_note.trim()||null:null}).select("id").single());
  }else return NextResponse.json({error:"Unsupported Attendance financial policy action."},{status:400});
  if(error){if(forbidden(error))return NextResponse.json({error:"You are not authorized to perform this Attendance financial policy action."},{status:403});if(invalid(error))return NextResponse.json({error:(error as {message?:string}).message??"The financial policy action is invalid."},{status:400});throw error;}
  return NextResponse.json({success:true,result},{status:201});
 }catch{console.error("Attendance financial policy action failed.");return NextResponse.json({error:"Unable to save the Attendance financial policy action."},{status:500});}
}
