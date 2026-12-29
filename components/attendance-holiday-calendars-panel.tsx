"use client";
import AttendanceRegisterNav from "./attendance-register-nav";
import AttendanceApprovedPicker from "./attendance-approved-picker";

import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { opsError, opsLocale, opsText } from "@/src/lib/operations-copy";
import {useCallback,useEffect,useState} from "react";

type Language="EN"|"KU"|"AR";
type Option={value:string;label?:string;label_en?:string;label_ku?:string;label_ar?:string};
type Calendar={id:string;calendar_code:string;version:number;name:string;name_ku:string|null;name_ar:string|null;effective_from:string;effective_to:string|null;status:string;decision:{decision:string;decision_note:string|null}|null};
type Holiday={id:string;calendar_id:string;holiday_type:string;name:string;name_ku:string|null;name_ar:string|null;date_start:string;date_end:string;notes:string|null;status:string;decision:{decision:string;decision_note:string|null}|null};
type Assignment={id:string;employee_id:string;calendar_id:string;effective_from:string;effective_to:string|null;assignment_note:string|null;status:string;decision:{decision:string;decision_note:string|null}|null};
type Employee={id:string;employee_number:string;full_name:string};
type Policy={holiday_types?:Option[];allow_overlapping_holidays?:boolean|null;allow_overlapping_calendar_assignments?:boolean|null};
const words={
 EN:{title:"Holiday calendars",hint:"Create institution-defined holiday calendars, enter explicit date ranges and assign calendars to employees. No holiday dates or defaults are seeded.",calendarTitle:"Create holiday calendar",calendarCode:"Calendar code",calendarName:"Calendar name",holidayTitle:"Add holiday entry",holidayType:"Holiday type",holidayName:"Holiday name",holidayStart:"Holiday start",holidayEnd:"Holiday end",calendarAssignmentTitle:"Assign calendar to employee",calendar:"Holiday calendar",employee:"Employee",periodStart:"Effective from",periodEnd:"Effective to",nameKu:"Kurdish name",nameAr:"Arabic name",note:"Notes",reason:"Decision note",createCalendar:"Create calendar",createHoliday:"Add holiday",createAssignment:"Create assignment",calendars:"Calendars",holidays:"Holiday entries",assignments:"Employee assignments",code:"Code",version:"Version",status:"Status",decision:"Decision",pending:"Pending",approved:"Approved",rejected:"Rejected",approve:"Approve",reject:"Reject",refresh:"Refresh",loading:"Loading…",noCalendars:"No holiday calendars.",noHolidays:"No holiday entries.",noAssignments:"No calendar assignments.",policyMissing:"Configure and approve holiday types and both overlap settings before approving calendar entries or employee assignments.",employeeAccess:"Calendar assignment requires HR employee-register view access.",saved:"Saved.",error:"Unable to load holiday calendar data.",failed:"Unable to save this change.",noType:"No approved holiday types are configured for this date."},
 KU:{title:"ساڵنامەکانی پشوو",hint:"ساڵنامەی پشووی دامەزراوەیی دروست بکە، مەودای بەرواری دیاریکراو تۆمار بکە و ساڵنامەکان بە کارمەندانەوە ببەستەوە. هیچ بەروار یان بنەمایەک پێشوەخت دانەنراوە.",calendarTitle:"دروستکردنی ساڵنامەی پشوو",calendarCode:"کۆدی ساڵنامە",calendarName:"ناوی ساڵنامە",holidayTitle:"زیادکردنی پشوویەک",holidayType:"جۆری پشوو",holidayName:"ناوی پشوو",holidayStart:"دەستپێکی پشوو",holidayEnd:"کۆتایی پشوو",calendarAssignmentTitle:"بەستنەوەی ساڵنامە بە کارمەند",calendar:"ساڵنامەی پشوو",employee:"کارمەند",periodStart:"کاریگەر لە",periodEnd:"کاریگەر تا",nameKu:"ناوی کوردی",nameAr:"ناوی عەرەبی",note:"تێبینی",reason:"تێبینی بڕیار",createCalendar:"دروستکردنی ساڵنامە",createHoliday:"زیادکردنی پشوو",createAssignment:"دروستکردنی بەستنەوە",calendars:"ساڵنامەکان",holidays:"تۆمارەکانی پشوو",assignments:"بەستنەوەی کارمەندان",code:"کۆد",version:"وەشان",status:"دۆخ",decision:"بڕیار",pending:"چاوەڕوان",approved:"پەسەندکراو",rejected:"ڕەتکراوەتەوە",approve:"پەسەندکردن",reject:"ڕەتکردنەوە",refresh:"نوێکردنەوە",loading:"بارکردن…",noCalendars:"هیچ ساڵنامەیەکی پشوو نییە.",noHolidays:"هیچ تۆمارێکی پشوو نییە.",noAssignments:"هیچ بەستنەوەیەکی ساڵنامە نییە.",policyMissing:"پێش پەسەندکردنی پشوو یان بەستنەوەی ساڵنامە، جۆرەکانی پشوو و هەردوو ڕێکخستنی تێکەڵبوون پەسەند بکە.",employeeAccess:"بەستنەوەی ساڵنامە پێویستی بە مۆڵەتی بینینی تۆماری کارمەندانی HR هەیە.",saved:"پاشەکەوت کرا.",error:"بارکردنی زانیاری ساڵنامەی پشوو سەرکەوتوو نەبوو.",failed:"پاشەکەوتکردنی ئەم گۆڕانکارییە سەرکەوتوو نەبوو.",noType:"بۆ ئەم بەروارە هیچ جۆرێکی پشووی پەسەندکراو ڕێک نەخراوە."},
 AR:{title:"تقويمات العطلات",hint:"أنشئ تقويمات عطلات تحددها المؤسسة، وسجل نطاقات تواريخ صريحة، واربط التقويمات بالموظفين. لا توجد تواريخ عطلات أو إعدادات افتراضية مزروعة.",calendarTitle:"إنشاء تقويم عطلات",calendarCode:"رمز التقويم",calendarName:"اسم التقويم",holidayTitle:"إضافة عطلة",holidayType:"نوع العطلة",holidayName:"اسم العطلة",holidayStart:"بداية العطلة",holidayEnd:"نهاية العطلة",calendarAssignmentTitle:"تعيين تقويم لموظف",calendar:"تقويم العطلات",employee:"الموظف",periodStart:"ساري من",periodEnd:"ساري حتى",nameKu:"الاسم الكردي",nameAr:"الاسم العربي",note:"ملاحظات",reason:"ملاحظة القرار",createCalendar:"إنشاء التقويم",createHoliday:"إضافة عطلة",createAssignment:"إنشاء التعيين",calendars:"التقويمات",holidays:"إدخالات العطلات",assignments:"تعيينات الموظفين",code:"الرمز",version:"الإصدار",status:"الحالة",decision:"القرار",pending:"قيد الانتظار",approved:"موافق عليه",rejected:"مرفوض",approve:"موافقة",reject:"رفض",refresh:"تحديث",loading:"جارٍ التحميل…",noCalendars:"لا توجد تقويمات عطلات.",noHolidays:"لا توجد إدخالات عطلات.",noAssignments:"لا توجد تعيينات تقويم.",policyMissing:"يجب إعداد واعتماد أنواع العطلات وخياري التداخل قبل اعتماد إدخالات العطلات أو تعيينات الموظفين.",employeeAccess:"يتطلب تعيين التقويم صلاحية عرض سجل الموظفين في الموارد البشرية.",saved:"تم الحفظ.",error:"تعذر تحميل بيانات تقويم العطلات.",failed:"تعذر حفظ هذا التغيير.",noType:"لا توجد أنواع عطلات معتمدة ومهيأة لهذا التاريخ."}
};
const optionLabel=(o:Option,l:Language)=>o["label_"+l.toLowerCase() as "label_en"|"label_ku"|"label_ar"]||o.label||o.value;
const input="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900";
export default function AttendanceHolidayCalendarsPanel({permissions,language}:{permissions:string[];language:Language}){
 const t=words[language],canView=permissions.includes("attendance.view"),canManage=permissions.includes("attendance.manage_calendars"),canApprove=permissions.includes("attendance.approve_calendars"),canAssign=permissions.includes("attendance.manage_calendar_assignments")&&permissions.includes("hr.view"),canApproveAssignments=permissions.includes("attendance.approve_calendar_assignments")&&permissions.includes("hr.view"),canSeeEmployees=canView&&permissions.includes("hr.view");
 const [calendars,setCalendars]=useState<Calendar[]>([]),[holidays,setHolidays]=useState<Holiday[]>([]),[assignments,setAssignments]=useState<Assignment[]>([]),[employees,setEmployees]=useState<Employee[]>([]);
 const [calendarPage,setCalendarPage]=useState(1),[calendarMore,setCalendarMore]=useState(false),[holidayPage,setHolidayPage]=useState(1),[holidayMore,setHolidayMore]=useState(false),[assignmentPage,setAssignmentPage]=useState(1),[assignmentMore,setAssignmentMore]=useState(false);
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [code,setCode]=useState(""),[name,setName]=useState(""),[nameKu,setNameKu]=useState(""),[nameAr,setNameAr]=useState(""),[calendarFrom,setCalendarFrom]=useState(""),[calendarTo,setCalendarTo]=useState("");
 const [holidayCalendar,setHolidayCalendar]=useState(""),[holidayType,setHolidayType]=useState(""),[holidayName,setHolidayName]=useState(""),[holidayNameKu,setHolidayNameKu]=useState(""),[holidayNameAr,setHolidayNameAr]=useState(""),[holidayFrom,setHolidayFrom]=useState(""),[holidayTo,setHolidayTo]=useState(""),[holidayNotes,setHolidayNotes]=useState(""),[holidayPolicy,setHolidayPolicy]=useState<{date:string;policy:Policy}>({date:"",policy:{}});
 const [assignmentEmployee,setAssignmentEmployee]=useState(""),[assignmentCalendar,setAssignmentCalendar]=useState(""),[assignmentFrom,setAssignmentFrom]=useState(""),[assignmentTo,setAssignmentTo]=useState(""),[assignmentNote,setAssignmentNote]=useState("");
 const holidayTypes=holidayPolicy.date===holidayFrom?holidayPolicy.policy.holiday_types??[]:[];
 const load=useCallback(async()=>{
  setLoading(true);setError("");
  try{
   const [a,b,c]=await Promise.all([
    fetch("/api/attendance/holiday-calendars?page="+calendarPage,{cache:"no-store"}),
    fetch("/api/attendance/holidays?page="+holidayPage,{cache:"no-store"}),
    fetch("/api/attendance/calendar-assignments?page="+assignmentPage,{cache:"no-store"})
   ]);
   const [x,y,z]=await Promise.all([a.json(),b.json(),c.json()]);
   if(!a.ok||!b.ok||!c.ok)throw new Error(x.error||y.error||z.error||t.error);
   setCalendars(x.calendars??[]);setCalendarMore(x.has_more===true);setHolidays(y.holidays??[]);setHolidayMore(y.has_more===true);setAssignments(z.assignments??[]);setAssignmentMore(z.has_more===true);
   if(canSeeEmployees){
    const er=await fetch("/api/attendance/employee-directory",{cache:"no-store"}),ed=await er.json();
    if(!er.ok)throw new Error(ed.error||t.employeeAccess);
    setEmployees(ed.employees??[]);
   }else setEmployees([]);
  }catch(e){setError(e instanceof Error?e.message:t.error);}finally{setLoading(false);}
 },[canSeeEmployees,t.error,t.employeeAccess,calendarPage,holidayPage,assignmentPage]);
 useEffect(()=>{const id=window.setTimeout(()=>void load(),0);return()=>window.clearTimeout(id);},[load]);
 const policyDate=holidayFrom;
 useEffect(()=>{
  if(!policyDate)return;
  let cancelled=false;
  const run=async()=>{try{const r=await fetch("/api/attendance/policy-options?date="+policyDate,{cache:"no-store"});const d=await r.json();if(!r.ok)throw new Error(d.error||t.error);if(!cancelled)setHolidayPolicy({date:policyDate,policy:d.policyOptions??{}});}catch(e){if(!cancelled)setError(e instanceof Error?e.message:t.error);}};
  void run();return()=>{cancelled=true;};
 },[policyDate,t.error]);
 async function createCalendar(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/holiday-calendars",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({calendar_code:code,name,name_ku:nameKu||null,name_ar:nameAr||null,effective_from:calendarFrom,effective_to:calendarTo||null})});const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);setCode("");setName("");setNameKu("");setNameAr("");setCalendarFrom("");setCalendarTo("");setNotice(t.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function createHoliday(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy||!holidayFrom||!holidayTo||!holidayCalendar||!holidayTypes.some(o=>o.value===holidayType))return;setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/holidays",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({calendar_id:holidayCalendar,holiday_type:holidayType,name:holidayName,name_ku:holidayNameKu||null,name_ar:holidayNameAr||null,date_start:holidayFrom,date_end:holidayTo,notes:holidayNotes||null})});const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);setHolidayName("");setHolidayNameKu("");setHolidayNameAr("");setHolidayNotes("");setNotice(t.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function createAssignment(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{const r=await fetch("/api/attendance/calendar-assignments",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({employee_id:assignmentEmployee,calendar_id:assignmentCalendar,effective_from:assignmentFrom,effective_to:assignmentTo||null,assignment_note:assignmentNote||null})});const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);setAssignmentEmployee("");setAssignmentCalendar("");setAssignmentNote("");setNotice(t.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function decide(url:string,idField:"calendar_id"|"holiday_entry_id"|"assignment_id",id:string,decision:"approved"|"rejected"){
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({[idField]:id,decision})});const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);setNotice(t.saved);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 const status=(v:string)=>v==="approved"?t.approved:v==="rejected"?t.rejected:t.pending;
 const calendarName=(id:string)=>{const c=calendars.find(x=>x.id===id);return c?c.calendar_code+" · v"+c.version+" · "+(language==="KU"?(c.name_ku||c.name):language==="AR"?(c.name_ar||c.name):c.name):id;};
 if(!canView)return <section dir={language === "EN" ? "ltr" : "rtl"} lang={opsLocale(language)} className="rounded-2xl border bg-white p-6 text-sm text-slate-600">{opsText(language, "You do not have permission to view Attendance holiday calendars.")}</section>;
 return <section className="space-y-5" dir={language==="KU"||language==="AR"?"rtl":"ltr"} lang={opsLocale(language)}>
  <header><h3 className="text-lg font-semibold text-[#10294b]">{t.title}</h3><p className="mt-1 text-sm text-slate-600">{t.hint}</p></header>
  {error?<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{opsError(language, error, "Unable to complete action.")}</p>:null}
  {notice?<p className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{notice}</p>:null}
  {canManage?<form onSubmit={createCalendar} className="space-y-3 rounded-xl border bg-white p-5">
   <h4 className="font-semibold text-[#10294b]">{t.calendarTitle}</h4>
   <div className="grid gap-3 sm:grid-cols-2">
    <label className="text-xs font-medium text-slate-600">{t.calendarCode}<input required maxLength={50} value={code} onChange={e=>setCode(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.calendarName}<input required maxLength={200} value={name} onChange={e=>setName(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.nameKu}<input maxLength={200} value={nameKu} onChange={e=>setNameKu(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.nameAr}<input maxLength={200} value={nameAr} onChange={e=>setNameAr(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.periodStart}<input required type="date" value={calendarFrom} onChange={e=>setCalendarFrom(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.periodEnd}<input type="date" value={calendarTo} onChange={e=>setCalendarTo(e.target.value)} min={calendarFrom||undefined} className={input}/></label>
   </div>
   <button disabled={busy||!calendarFrom} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.createCalendar}</button>
  </form>:null}
  {canManage?<form onSubmit={createHoliday} className="space-y-3 rounded-xl border bg-white p-5">
   <h4 className="font-semibold text-[#10294b]">{t.holidayTitle}</h4>
   <div className="grid gap-3 sm:grid-cols-2">
    <label className="text-xs font-medium text-slate-600">{t.calendar}<AttendanceApprovedPicker kind="calendar" language={language} value={holidayCalendar} onChange={setHolidayCalendar} date={holidayFrom} end={holidayTo} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.holidayType}<select required value={holidayType} onChange={e=>setHolidayType(e.target.value)} className={input}><option value="">—</option>{holidayTypes.map(o=><option key={o.value} value={o.value}>{optionLabel(o,language)}</option>)}</select></label>
    <label className="text-xs font-medium text-slate-600">{t.holidayName}<input required maxLength={200} value={holidayName} onChange={e=>setHolidayName(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.nameKu}<input maxLength={200} value={holidayNameKu} onChange={e=>setHolidayNameKu(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.nameAr}<input maxLength={200} value={holidayNameAr} onChange={e=>setHolidayNameAr(e.target.value)} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.holidayStart}<input required type="date" value={holidayFrom} onChange={e=>{setHolidayPolicy({date:"",policy:{}});setHolidayFrom(e.target.value);setHolidayType("");setHolidayCalendar("");}} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.holidayEnd}<input required type="date" value={holidayTo} onChange={e=>{setHolidayTo(e.target.value);setHolidayCalendar("");}} min={holidayFrom||undefined} className={input}/></label>
   </div>
   {holidayFrom&&holidayPolicy.date===holidayFrom&&holidayTypes.length===0?<p className="text-xs text-amber-700">{t.noType}</p>:null}
   <label className="block text-xs font-medium text-slate-600">{t.note}<input maxLength={2000} value={holidayNotes} onChange={e=>setHolidayNotes(e.target.value)} className={input}/></label>
   <button disabled={busy||!holidayCalendar||!holidayFrom||!holidayTo||!holidayTypes.some(o=>o.value===holidayType)} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.createHoliday}</button>
  </form>:null}
  {canAssign?<form onSubmit={createAssignment} className="space-y-3 rounded-xl border bg-white p-5">
   <h4 className="font-semibold text-[#10294b]">{t.calendarAssignmentTitle}</h4>
   <div className="grid gap-3 sm:grid-cols-2">
    <label className="text-xs font-medium text-slate-600">{t.employee}<WorkforceEmployeePicker language={language} value={assignmentEmployee} onChange={id=>setAssignmentEmployee(id)} className={input}  fallback={employees.find(e=>e.id===assignmentEmployee)} /></label>
    <label className="text-xs font-medium text-slate-600">{t.calendar}<AttendanceApprovedPicker kind="calendar" language={language} value={assignmentCalendar} onChange={setAssignmentCalendar} date={assignmentFrom} end={assignmentTo} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.periodStart}<input required type="date" value={assignmentFrom} onChange={e=>{setAssignmentFrom(e.target.value);setAssignmentCalendar("");}} className={input}/></label>
    <label className="text-xs font-medium text-slate-600">{t.periodEnd}<input type="date" value={assignmentTo} onChange={e=>{setAssignmentTo(e.target.value);setAssignmentCalendar("");}} min={assignmentFrom||undefined} className={input}/></label>
   </div>
   <label className="block text-xs font-medium text-slate-600">{t.note}<input maxLength={2000} value={assignmentNote} onChange={e=>setAssignmentNote(e.target.value)} className={input}/></label>
   <button disabled={busy||!assignmentEmployee||!assignmentCalendar||!assignmentFrom} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.createAssignment}</button>
  </form>:(permissions.includes("attendance.manage_calendar_assignments")||permissions.includes("attendance.approve_calendar_assignments"))&&!permissions.includes("hr.view")?<p className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-900">{t.employeeAccess}</p>:null}
  {loading?<p className="rounded-xl border bg-white p-8 text-center text-sm text-slate-500">{t.loading}</p>:null}
  <div className="grid gap-5 xl:grid-cols-2">
   <div className="space-y-3 rounded-xl border bg-white p-4">
    <div className="flex items-center justify-between"><h4 className="font-semibold text-[#10294b]">{t.calendars}</h4><button type="button" onClick={()=>void load()} disabled={busy||loading} className="rounded border px-3 py-1 text-xs">{t.refresh}</button></div>
    {calendars.length===0?<p className="text-sm text-slate-500">{t.noCalendars}</p>:calendars.map(c=><div key={c.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><strong>{calendarName(c.id)}</strong><span>{status(c.status)}</span></div><p className="text-slate-600">{c.effective_from} – {c.effective_to??"—"}</p>{c.status==="pending"&&canApprove?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/holiday-calendar-decisions","calendar_id",c.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/holiday-calendar-decisions","calendar_id",c.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></div>:null}</div>)}
    <AttendanceRegisterNav page={calendarPage} more={calendarMore} onPage={setCalendarPage} language={language} busy={loading||busy}/>
   </div>
   <div className="space-y-3 rounded-xl border bg-white p-4">
    <h4 className="font-semibold text-[#10294b]">{t.holidays}</h4>
    {holidays.length===0?<p className="text-sm text-slate-500">{t.noHolidays}</p>:holidays.map(h=><div key={h.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><strong>{language==="KU"?(h.name_ku||h.name):language==="AR"?(h.name_ar||h.name):h.name}</strong><span>{status(h.status)}</span></div><p className="text-slate-600">{calendarName(h.calendar_id)} · {h.holiday_type} · {h.date_start} – {h.date_end}</p>{h.status==="pending"&&canApprove?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/holiday-decisions","holiday_entry_id",h.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/holiday-decisions","holiday_entry_id",h.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></div>:null}</div>)}
    <AttendanceRegisterNav page={holidayPage} more={holidayMore} onPage={setHolidayPage} language={language} busy={loading||busy}/>
   </div>
  </div>
  <div className="space-y-3 rounded-xl border bg-white p-4">
   <h4 className="font-semibold text-[#10294b]">{t.assignments}</h4>
   {assignments.length===0?<p className="text-sm text-slate-500">{t.noAssignments}</p>:assignments.map(a=><div key={a.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><strong>{employees.find(e=>e.id===a.employee_id)?.employee_number??a.employee_id} · {calendarName(a.calendar_id)}</strong><span>{status(a.status)}</span></div><p className="text-slate-600">{a.effective_from} – {a.effective_to??"—"}</p>{a.status==="pending"&&canApproveAssignments?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/calendar-assignment-decisions","assignment_id",a.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/calendar-assignment-decisions","assignment_id",a.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></div>:null}</div>)}
   <AttendanceRegisterNav page={assignmentPage} more={assignmentMore} onPage={setAssignmentPage} language={language} busy={loading||busy}/>
  </div>
  {policyDate&&holidayPolicy.date===policyDate&&(typeof holidayPolicy.policy.allow_overlapping_holidays!=="boolean"||typeof holidayPolicy.policy.allow_overlapping_calendar_assignments!=="boolean")?<p className="text-xs text-amber-700">{t.policyMissing}</p>:null}
 </section>;
}
