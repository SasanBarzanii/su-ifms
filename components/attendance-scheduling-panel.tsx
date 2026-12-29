"use client";
import { WeeklyScheduleEditor, AttendanceSessionsEditor, blankWeek, weeklyPayload, sessionPayload, sessionDrafts, type SessionDraft } from "./attendance-structured-editors";
import AttendanceRegisterNav from "./attendance-register-nav";
import AttendanceApprovedPicker from "./attendance-approved-picker";
import WorkforceEmployeePicker from "@/components/workforce-employee-picker";
import { opsError, opsLocale } from "@/src/lib/operations-copy";

import {useCallback,useEffect,useMemo,useRef,useState} from "react";
import AttendanceHolidayCalendarsPanel from "./attendance-holiday-calendars-panel";
import AttendanceOperatingModesPanel from "./attendance-operating-modes-panel";
import AttendanceBiometricDevicesPanel from "./attendance-biometric-devices-panel";
import AttendanceCalculationRulesPanel from "./attendance-calculation-rules-panel";
import AttendanceCalculationPreviewPanel from "./attendance-calculation-preview-panel";
import AttendanceFinancialPoliciesPanel from "./attendance-financial-policies-panel";
import AttendanceSharedSchedulesPanel from "./attendance-shared-schedules-panel";

type Option={value:string;session_requirement?:string;label?:string;label_en?:string;label_ku?:string;label_ar?:string};
type Policy={shift_types?:Option[];schedule_types?:Option[];time_zones?:Option[];attendance_statuses?:Option[];holiday_types?:Option[];allow_overlapping_holidays?:boolean|null;allow_overlapping_calendar_assignments?:boolean|null;manual_attendance_allowed?:boolean|null;attendance_approval_required?:boolean|null;allow_overnight_shifts?:boolean|null;allow_split_shifts?:boolean|null;allow_overlapping_schedule_assignments?:boolean|null};
type Schedule={id:string;schedule_code:string;version:number;name:string;name_ku:string|null;name_ar:string|null;schedule_type:string;time_zone:string;effective_from:string;effective_to:string|null;weekly_pattern:unknown;status:string;created_by:string};
type Assignment={id:string;employee_id:string;schedule_id:string;effective_from:string;effective_to:string|null;assignment_note:string|null;replacement_kind?:"permanent"|"temporary"|null;status:string;created_by:string};
type RecordScheduleResolution={status:string;scope?:string;assignment_id?:string;schedule_id?:string};
type ResolvedScheduleLabel={id:string;schedule_code:string;version:number;name:string;name_ku?:string|null;name_ar?:string|null;time_zone:string};
type Employee={id:string;employee_number:string;full_name:string;appointment_date?:string;separation_date?:string|null};
type AttendanceRecord={employee?:{employee_number:string;full_name:string;full_name_ku?:string|null;full_name_ar?:string|null}|null;id:string;employee_id:string;attendance_date:string;version:number;schedule_assignment_id:string|null;attendance_status:string;sessions:{check_in_at:string;check_out_at:string}[];notes:string|null;approval_required:boolean;status:string;effective:{attendance_status:string;sessions:{check_in_at:string;check_out_at:string}[];notes:string|null}|null;corrections:{id:string;proposed_status:string;proposed_sessions:{check_in_at:string;check_out_at:string}[];proposed_notes:string|null;reason:string;decision:{decision:string;decision_note:string|null}|null}[]};
const dateNow=()=>{const d=new Date();return [d.getFullYear(),String(d.getMonth()+1).padStart(2,"0"),String(d.getDate()).padStart(2,"0")].join("-");};
const optionLabel=(o:Option,language:"EN"|"KU"|"AR")=>o["label_"+language.toLowerCase() as "label_en"|"label_ku"|"label_ar"]??o.label??o.value;

export default function AttendanceSchedulingPanel({permissions,language}:{permissions:string[];language:"EN"|"KU"|"AR"}){
 const rtl=language!=="EN";
 const replacementCopy=language==="KU"?{label:"جۆری گۆڕانکاری خشتە",ordinary:"دابەشکردنی ئاسایی",permanent:"جێگرتنەوەی هەمیشەیی",temporary:"گۆڕانکاری کاتی (بە بەرواری کۆتایی)"}:language==="AR"?{label:"نوع تغيير الجدول",ordinary:"تعيين عادي",permanent:"استبدال دائم",temporary:"تغيير مؤقت (يتطلب تاريخ انتهاء)"}:{label:"Schedule change type",ordinary:"Ordinary assignment",permanent:"Permanent replacement",temporary:"Temporary override (requires end date)"};
 const words={
  EN:{title:"Attendance & Scheduling",intro:"Configure approved work schedules, employee assignments, daily attendance records and holiday calendars.",schedules:"Work schedules",assignments:"Employee assignments",code:"Schedule code",name:"Schedule name",nameKu:"Kurdish name",nameAr:"Arabic name",type:"Schedule type",zone:"Time zone",from:"Effective from",to:"Effective to (optional)",pattern:"Weekly pattern (JSON)",patternHint:"All seven ISO weekdays must be present. Use an empty shifts array for a non-working day. Each shift requires shift_type, start_time, end_time, end_day_offset (0 or 1), and break_minutes (number or null).",create:"Create schedule draft",employee:"Employee",schedule:"Approved schedule",note:"Assignment note",assign:"Create assignment draft",save:"Save draft",approve:"Approve",reject:"Reject",pending:"Pending",approved:"Approved",rejected:"Rejected",status:"Status",decision:"Decision",calendars:"Holiday calendars",modes:"Operating modes",devices:"Biometric devices",calculationRules:"Calculation rules",financialPolicies:"Financial policies",register:"Attendance register",corrections:"Correction history",cancel:"Cancel",recordTitle:"Record daily attendance",attendanceDate:"Attendance date",attendanceStatus:"Attendance status",sessions:"Sessions",sessionsHint:"Each session requires check_in_at and check_out_at ISO timestamps with explicit timezone offsets. Use [] when no time session is recorded. Each attendance_status option may set session_requirement to required, forbidden or optional.",createRecord:"Save attendance record",recorded:"Recorded · approval not required",noRecords:"No attendance records recorded.",recordPolicyMissing:"Manual attendance must be enabled and the approval requirement explicitly configured in the approved policy.",recordEmployeeAccess:"Attendance recording requires HR employee-register view permission.",requestCorrection:"Request correction",correctionTitle:"Request attendance correction",proposedStatus:"Corrected status",proposedSessions:"Corrected sessions (JSON)",proposedNotes:"Corrected notes",correctionReason:"Reason for correction",submitCorrection:"Submit correction request",noCorrections:"No correction requests.",noSchedules:"No work schedules recorded.",noAssignments:"No employee schedule assignments recorded.",loading:"Loading Attendance records…",refresh:"Refresh",policyMissing:"Attendance policy is not configured. Create and approve attendance.options in Settings & Users → Institutional Configuration before creating schedules, attendance records or holiday calendars.",needPolicy:"Configure schedule types and time zones before creating schedules.",employeeAccess:"Employee assignment requires both Attendance assignment permission and HR employee-register view permission.",error:"Unable to load Attendance records.",saved:"Draft saved.",decisionSaved:"Decision recorded.",failed:"Unable to complete the request.",scheduleInfo:"Schedules retain their approved policy version and cannot be silently edited. Create a new version for a change.",noPermission:"You do not have permission to view Attendance & Scheduling.",empty:"No records yet."},
  KU:{title:"ئامادەبوون و خشتەی کار",intro:"خشتەکانی کاری پەسەندکراو، دابەشکردنی کارمەندان، تۆماری ئامادەبوونی ڕۆژانە و ساڵنامەکانی پشوو بەڕێوەببە.",schedules:"خشتەکانی کار",assignments:"دابەشکردنی کارمەندان",code:"کۆدی خشتە",name:"ناوی خشتە",nameKu:"ناوی کوردی",nameAr:"ناوی عەرەبی",type:"جۆری خشتە",zone:"ناوچەی کاتی",from:"کاریگەرە لە",to:"کاریگەرە تا (ئارەزوومەندانە)",pattern:"شێوازی هەفتانە (JSON)",patternHint:"هەموو حەوت ڕۆژی ISO دەبێت هەبن. بۆ ڕۆژی پشوودار shifts بەتاڵ بهێڵەرەوە. هەر شیفتێک پێویستی بە shift_type و start_time و end_time و end_day_offset و break_minutes هەیە.",create:"دروستکردنی ڕەشنووسی خشتە",employee:"کارمەند",schedule:"خشتەی پەسەندکراو",note:"تێبینی دابەشکردن",assign:"دروستکردنی ڕەشنووسی دابەشکردن",save:"پاشەکەوتی ڕەشنووس",approve:"پەسەندکردن",reject:"ڕەتکردنەوە",pending:"چاوەڕوان",approved:"پەسەندکراو",rejected:"ڕەتکراوەتەوە",status:"دۆخ",decision:"بڕیار",calendars:"ساڵنامەکانی پشوو",modes:"شێوازی کارکردن",devices:"ئامێرە بایۆمەترییەکان",calculationRules:"یاساکانی هەژمارکردن",financialPolicies:"سیاسەتە داراییەکان",register:"تۆماری ئامادەبوون",corrections:"مێژووی ڕاستکردنەوە",cancel:"پاشگەزبوونەوە",recordTitle:"تۆمارکردنی ئامادەبوونی ڕۆژانە",attendanceDate:"بەرواری ئامادەبوون",attendanceStatus:"دۆخی ئامادەبوون",sessions:"کاتەکانی ئامادەبوون",sessionsHint:"هەر کۆمەڵەیەک پێویستی بە check_in_at و check_out_at بە شێوەی ISO و ئۆفسێتی کاتی ڕوون هەیە. ئەگەر کاتی تۆمارنەکراو نییە [] بەکاربهێنە. هەر attendance_status دەتوانێت session_requirement ـی required یان forbidden یان optional هەبێت.",createRecord:"پاشەکەوتکردنی تۆمار",recorded:"تۆمارکرا · پێویستی بە پەسەندکردن نییە",noRecords:"هیچ تۆمارێکی ئامادەبوون نییە.",recordPolicyMissing:"لە سیاسەتی پەسەندکراودا دەبێت تۆمارکردنی دەستی چالاک بێت و پێویستی بە پەسەندکردن بە ڕوونی دیاری بکرێت.",recordEmployeeAccess:"تۆمارکردنی ئامادەبوون پێویستی بە مۆڵەتی بینینی تۆماری کارمەندانی HR هەیە.",requestCorrection:"داواکاری ڕاستکردنەوە",correctionTitle:"داواکاری ڕاستکردنەوەی ئامادەبوون",proposedStatus:"دۆخی ڕاستکراوە",proposedSessions:"کۆمەڵەکانی کاتی ڕاستکراوە (JSON)",proposedNotes:"تێبینییە ڕاستکراوەکان",correctionReason:"هۆکاری ڕاستکردنەوە",submitCorrection:"ناردنی داواکاری ڕاستکردنەوە",noCorrections:"هیچ داواکارییەکی ڕاستکردنەوە نییە.",noSchedules:"هیچ خشتەیەکی کار تۆمار نەکراوە.",noAssignments:"هیچ دابەشکردنێکی خشتەی کار تۆمار نەکراوە.",loading:"تۆمارەکانی ئامادەبوون بار دەکرێن…",refresh:"نوێکردنەوە",policyMissing:"سیاسەتی ئامادەبوون ڕێک نەخراوە. پێش دروستکردنی خشتە، تۆماری ئامادەبوون یان ساڵنامەی پشوو attendance.options لە ڕێکخستنی دامەزراوەیی دروست و پەسەند بکە.",needPolicy:"پێش دروستکردنی خشتە، جۆری خشتە و ناوچەی کاتی ڕێکبخە.",employeeAccess:"دابەشکردنی کارمەند پێویستی بە مۆڵەتی دابەشکردنی Attendance و مۆڵەتی بینینی تۆماری HR هەیە.",error:"بارکردنی تۆمارەکانی ئامادەبوون سەرکەوتوو نەبوو.",saved:"ڕەشنووس پاشەکەوت کرا.",decisionSaved:"بڕیار تۆمار کرا.",failed:"تەواوکردنی داواکارییەکە سەرکەوتوو نەبوو.",scheduleInfo:"خشتەکان وەشانی سیاسەتی پەسەندکراوی خۆیان دەپارێزن و بە نهێنی دەستکاری ناکرێن. بۆ گۆڕانکاری وەشانێکی نوێ دروست بکە.",noPermission:"مۆڵەتی بینینی ئامادەبوون و خشتەی کار نییە.",empty:"هێشتا هیچ تۆمارێک نییە."},
  AR:{title:"الحضور والجدولة",intro:"أدر جداول العمل المعتمدة وتعيينات الموظفين وسجلات الحضور اليومية وتقويمات العطلات.",schedules:"جداول العمل",assignments:"تعيينات الموظفين",code:"رمز الجدول",name:"اسم الجدول",nameKu:"الاسم الكردي",nameAr:"الاسم العربي",type:"نوع الجدول",zone:"المنطقة الزمنية",from:"ساري من",to:"ساري حتى (اختياري)",pattern:"النمط الأسبوعي (JSON)",patternHint:"يجب تضمين أيام ISO السبعة. اترك مصفوفة shifts فارغة ليوم غير عامل. يتطلب كل دوام shift_type وstart_time وend_time وend_day_offset وbreak_minutes.",create:"إنشاء مسودة جدول",employee:"الموظف",schedule:"الجدول المعتمد",note:"ملاحظة التعيين",assign:"إنشاء مسودة تعيين",save:"حفظ المسودة",approve:"موافقة",reject:"رفض",pending:"قيد الانتظار",approved:"معتمد",rejected:"مرفوض",status:"الحالة",decision:"القرار",calendars:"تقويمات العطلات",modes:"أنماط التشغيل",devices:"أجهزة البصمة",calculationRules:"قواعد الاحتساب",financialPolicies:"السياسات المالية",register:"سجل الحضور",corrections:"سجل التصحيحات",cancel:"إلغاء",recordTitle:"تسجيل الحضور اليومي",attendanceDate:"تاريخ الحضور",attendanceStatus:"حالة الحضور",sessions:"جلسات الحضور",sessionsHint:"تتطلب كل جلسة طوابع check_in_at وcheck_out_at بصيغة ISO مع إزاحة زمنية صريحة. استخدم [] عند عدم تسجيل جلسة زمنية. يمكن لكل خيار attendance_status تحديد session_requirement بقيمة required أو forbidden أو optional.",createRecord:"حفظ سجل الحضور",recorded:"مسجل · لا يتطلب موافقة",noRecords:"لا توجد سجلات حضور.",recordPolicyMissing:"يجب تفعيل التسجيل اليدوي وتحديد متطلب الموافقة صراحةً في السياسة المعتمدة.",recordEmployeeAccess:"يتطلب تسجيل الحضور صلاحية عرض سجل الموظفين في الموارد البشرية.",requestCorrection:"طلب تصحيح",correctionTitle:"طلب تصحيح سجل الحضور",proposedStatus:"الحالة المصححة",proposedSessions:"الجلسات المصححة (JSON)",proposedNotes:"الملاحظات المصححة",correctionReason:"سبب التصحيح",submitCorrection:"إرسال طلب التصحيح",noCorrections:"لا توجد طلبات تصحيح.",noSchedules:"لا توجد جداول عمل مسجلة.",noAssignments:"لا توجد تعيينات جداول للموظفين.",loading:"جارٍ تحميل سجلات الحضور…",refresh:"تحديث",policyMissing:"لم تتم تهيئة سياسة الحضور. أنشئ واعتمد attendance.options في الإعدادات المؤسسية قبل إنشاء الجداول أو سجلات الحضور أو تقويمات العطلات.",needPolicy:"قم بإعداد أنواع الجداول والمناطق الزمنية قبل إنشاء الجداول.",employeeAccess:"يتطلب تعيين الموظفين صلاحية تعيين الحضور وصلاحية عرض سجل الموظفين في الموارد البشرية.",error:"تعذر تحميل سجلات الحضور.",saved:"تم حفظ المسودة.",decisionSaved:"تم تسجيل القرار.",failed:"تعذر إكمال العملية.",scheduleInfo:"تحتفظ الجداول بإصدار السياسة المعتمد ولا يمكن تعديلها بصمت. أنشئ إصداراً جديداً عند التغيير.",noPermission:"ليست لديك صلاحية عرض الحضور والجدولة.",empty:"لا توجد سجلات بعد."}
 } as const;
 const t=words[language];
 const [tab,setTab]=useState<"schedules"|"assignments"|"records"|"calendars"|"modes"|"devices"|"calculationRules"|"financialPolicies">("schedules");
 const [schedules,setSchedules]=useState<Schedule[]>([]);
 const [schedulePage,setSchedulePage]=useState(1),[scheduleMore,setScheduleMore]=useState(false),[assignmentPage,setAssignmentPage]=useState(1),[assignmentMore,setAssignmentMore]=useState(false);
 const [assignments,setAssignments]=useState<Assignment[]>([]);
 const [employees,setEmployees]=useState<Employee[]>([]);
 const [records,setRecords]=useState<AttendanceRecord[]>([]);
 const [recordPage,setRecordPage]=useState(1),[recordsHaveMore,setRecordsHaveMore]=useState(false),[historyDate,setHistoryDate]=useState("");
 const pageLabels=language==="KU"?["پێشوو","دواتر","پاڵاوتن بە بەروار"]:language==="AR"?["السابق","التالي","التصفية حسب التاريخ"]:["Previous","Next","Filter by date"];
 const [recordEmployees,setRecordEmployees]=useState<Employee[]>([]);
 const [policy,setPolicy]=useState<Policy>({});
 const [recordPolicySnapshot,setRecordPolicySnapshot]=useState<{date:string;options:Policy;failed?:boolean}|null>(null);
 const [recordPolicyRetry,retryRecordPolicy]=useState(0);
 const recordPolicyGeneration=useRef(0);
 const [correctionPolicy,setCorrectionPolicy]=useState<{date:string;options:Policy}>({date:"",options:{}});
 const [readKey,setReadKey]=useState("");
 const readGeneration=useRef(0);
 const invalidateRead=useCallback(()=>{readGeneration.current++;},[]);
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [recordSchedule,setRecordSchedule]=useState<{key:string;resolution:RecordScheduleResolution;schedule:ResolvedScheduleLabel|null}|null>(null);
 const resolutionCopy={
  EN:{select:"Choose an employee and attendance date to resolve the schedule.",loading:"Resolving the approved schedule…",none:"No unambiguous approved schedule resolves for this date. Recorded sessions require one; an absence may be recorded for review.",failed:"Unable to resolve the employee schedule.",individual:"Individual",department:"Department",group:"Group"},
  KU:{select:"کارمەند و بەرواری ئامادەبوون هەڵبژێرە بۆ دیاریکردنی خشتەی کار.",loading:"خشتەی کاری پەسەندکراو دیاری دەکرێت…",none:"هیچ خشتەیەکی ڕوون و پەسەندکراو بۆ ئەم بەروارە دیاری نەکراوە. تۆمارکردنی کاتەکان پێویستی بە خشتەی کار هەیە؛ غیاب دەکرێت بۆ پێداچوونەوە تۆمار بکرێت.",failed:"نەتوانرا خشتەی کاری کارمەند دیاری بکرێت.",individual:"تاکەکەسی",department:"بەش",group:"گرووپ"},
  AR:{select:"اختر الموظف وتاريخ الحضور لتحديد الجدول.",loading:"جارٍ تحديد الجدول المعتمد…",none:"لا يوجد جدول معتمد واحد واضح لهذا التاريخ. تسجيل الجلسات يتطلب جدولاً؛ يمكن تسجيل حالة الغياب للمراجعة.",failed:"تعذر تحديد جدول عمل الموظف.",individual:"فردي",department:"القسم",group:"المجموعة"},
 }[language];
 const [recordDate,setRecordDate]=useState(""),[recordEmployeeId,setRecordEmployeeId]=useState(""),[recordScheduleAssignmentId,setRecordScheduleAssignmentId]=useState(""),[recordStatus,setRecordStatus]=useState(""),[recordSessions,setRecordSessions]=useState<SessionDraft[]>([]),[recordNotes,setRecordNotes]=useState("");
 const [correctionEmployee,setCorrectionEmployee]=useState("");
 const [correctionRecordId,setCorrectionRecordId]=useState(""),[correctionDate,setCorrectionDate]=useState(""),[correctionStatus,setCorrectionStatus]=useState(""),[correctionSessions,setCorrectionSessions]=useState<SessionDraft[]>([]),[correctionNotes,setCorrectionNotes]=useState(""),[correctionReason,setCorrectionReason]=useState("");
 const [code,setCode]=useState(""),[name,setName]=useState(""),[nameKu,setNameKu]=useState(""),[nameAr,setNameAr]=useState(""),[scheduleType,setScheduleType]=useState(""),[zone,setZone]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState(""),[pattern,setPattern]=useState(blankWeek());
 const [employeeId,setEmployeeId]=useState(""),[scheduleId,setScheduleId]=useState(""),[assignmentFrom,setAssignmentFrom]=useState(""),[assignmentTo,setAssignmentTo]=useState(""),[assignmentNote,setAssignmentNote]=useState(""),[assignmentReplacement,setAssignmentReplacement]=useState("");
 const canView=permissions.includes("attendance.view"),canManageSchedules=permissions.includes("attendance.manage_schedules"),canApproveSchedules=permissions.includes("attendance.approve_schedules"),canManageAssignments=permissions.includes("attendance.manage_assignments"),canApproveAssignments=permissions.includes("attendance.approve_assignments"),canRecord=permissions.includes("attendance.record"),canReview=permissions.includes("attendance.review"),canCorrect=permissions.includes("attendance.correct"),canApproveCorrections=permissions.includes("attendance.approve_corrections"),canAssignWithEmployeeAccess=canManageAssignments&&permissions.includes("hr.view"),canRecordWithEmployeeAccess=canRecord&&permissions.includes("hr.view"),canViewEmployees=canView&&permissions.includes("hr.view");
 const readContext=JSON.stringify([from,schedulePage,assignmentPage,recordPage,historyDate,language,canAssignWithEmployeeAccess,canViewEmployees]);
 const readSucceeded=readKey===readContext;
 const currentRecordPolicy=recordPolicySnapshot?.date===recordDate?recordPolicySnapshot:null;
 const recordPolicy=currentRecordPolicy&&!currentRecordPolicy.failed?currentRecordPolicy.options:{};
 const scheduleOptions=policy.schedule_types??[],zoneOptions=policy.time_zones??[],recordStatusOptions=recordPolicy.attendance_statuses??[];
 const recordPolicyReady=!!currentRecordPolicy&&!currentRecordPolicy.failed&&recordPolicy.manual_attendance_allowed===true&&typeof recordPolicy.attendance_approval_required==="boolean"&&recordStatusOptions.some(x=>x.value===recordStatus);
 function resetRecordContext(){
  setRecordStatus("");setRecordNotes("");setRecordSessions([]);setRecordSchedule(null);setRecordScheduleAssignmentId("");
 }
 function invalidateRecordPolicy(){
  recordPolicyGeneration.current++;setRecordPolicySnapshot(null);
 }
 const load=useCallback(async()=>{
  const generation=++readGeneration.current;
  setLoading(true);setReadKey("");setError("");
  try{
   const history=new URLSearchParams({page:String(recordPage)});
   if(historyDate) history.set("date",historyDate);
   const [a,b,c,d]=await Promise.all([
    fetch("/api/attendance/schedules?page="+schedulePage,{cache:"no-store"}),
    fetch("/api/attendance/assignments?page="+assignmentPage,{cache:"no-store"}),
    fetch("/api/attendance/policy-options?date="+(from||dateNow()),{cache:"no-store"}),
    fetch("/api/attendance/records?"+history,{cache:"no-store"})
   ]);
   const [x,y,z,w]=await Promise.all([a.json(),b.json(),c.json(),d.json()]);
   if(generation!==readGeneration.current)return;
   if(!a.ok||!b.ok||!c.ok||!d.ok)throw new Error(x.error||y.error||z.error||w.error||t.error);
   setSchedules(x.schedules??[]);setScheduleMore(x.has_more===true);setAssignments(y.assignments??[]);setAssignmentMore(y.has_more===true);setPolicy(z.policyOptions??{});setRecords(w.records??[]);setRecordsHaveMore(w.has_more===true);
   if(canAssignWithEmployeeAccess){
    const er=await fetch("/api/attendance/employee-options",{cache:"no-store"}),ed=await er.json();
    if(generation!==readGeneration.current)return;
    if(!er.ok)throw new Error(ed.error||t.employeeAccess);
    setEmployees(ed.employees??[]);
   }
   if(canViewEmployees){
    const er=await fetch("/api/attendance/employee-directory",{cache:"no-store"}),ed=await er.json();
    if(generation!==readGeneration.current)return;
    if(!er.ok)throw new Error(ed.error||t.recordEmployeeAccess);
    setRecordEmployees(ed.employees??[]);
   }else setRecordEmployees([]);
   setReadKey(readContext);
  }catch(e){if(generation===readGeneration.current)setError(e instanceof Error?e.message:t.error);}
  finally{if(generation===readGeneration.current)setLoading(false);}
 },[canAssignWithEmployeeAccess,canViewEmployees,t.error,t.employeeAccess,t.recordEmployeeAccess,from,recordPage,historyDate,schedulePage,assignmentPage,readContext]);
 useEffect(()=>{const id=window.setTimeout(()=>void load(),0);return()=>{window.clearTimeout(id);invalidateRead();};},[load,invalidateRead]);
 useEffect(()=>{
  if(!recordDate)return;
  const controller=new AbortController();
  const generation=++recordPolicyGeneration.current;
  const run=async()=>{
   try{
    const policyResponse=await fetch("/api/attendance/policy-options?date="+encodeURIComponent(recordDate),{cache:"no-store",signal:controller.signal});
    const policyData=await policyResponse.json();
    if(!policyResponse.ok)throw new Error(policyData.error||t.error);
    if(!controller.signal.aborted&&generation===recordPolicyGeneration.current)setRecordPolicySnapshot({date:recordDate,options:policyData.policyOptions??{}});
   }catch{
    if(!controller.signal.aborted&&generation===recordPolicyGeneration.current)setRecordPolicySnapshot({date:recordDate,options:{},failed:true});
   }
  };
  void run();
  return()=>controller.abort();
 },[recordDate,recordPolicyRetry,t.error]);
 const recordResolutionKey=recordEmployeeId+"|"+recordDate;
 const effectiveRecordSchedule=recordSchedule?.key===recordResolutionKey?recordSchedule:null;
 useEffect(()=>{
  if(!recordEmployeeId||!recordDate)return;
  const controller=new AbortController();
  const key=recordEmployeeId+"|"+recordDate;
  void (async()=>{
   try{
    const params=new URLSearchParams({employee_id:recordEmployeeId,date:recordDate});
    const response=await fetch("/api/attendance/schedule-resolution?"+params,{cache:"no-store",signal:controller.signal});
    const data=await response.json();
    if(!response.ok||!data.resolution)throw new Error();
    if(!controller.signal.aborted){
     setRecordSchedule({key,resolution:data.resolution,schedule:data.schedule??null});
     setRecordScheduleAssignmentId(data.resolution.status==="assigned"&&data.resolution.scope==="individual"?data.resolution.assignment_id??"":"");
    }
   }catch{
    if(!controller.signal.aborted){
     setRecordSchedule({key,resolution:{status:"failed"},schedule:null});
     setRecordScheduleAssignmentId("");
    }
   }
  })();
  return()=>controller.abort();
 },[recordEmployeeId,recordDate]);
 useEffect(()=>{
  if(!correctionRecordId||!correctionDate)return;
  const controller=new AbortController();
  void (async()=>{try{
   const r=await fetch("/api/attendance/policy-options?date="+encodeURIComponent(correctionDate),{cache:"no-store",signal:controller.signal}),j=await r.json();
   if(!r.ok)throw Error(j.error||t.error);
   if(!controller.signal.aborted)setCorrectionPolicy({date:correctionDate,options:j.policyOptions??{}});
  }catch(e){if(!controller.signal.aborted)setError(e instanceof Error?e.message:t.error);}})();
  return()=>controller.abort();
 },[correctionRecordId,correctionDate,t.error]);
 const effectiveCorrectionPolicy=correctionPolicy.date===correctionDate?correctionPolicy.options:{};
 const correctionStatusOptions=effectiveCorrectionPolicy.attendance_statuses??[];
 const approvedSchedules=useMemo(()=>schedules.filter(s=>s.status==="approved"),[schedules]);
 async function submitSchedule(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  let weekly_pattern:unknown;
  try{weekly_pattern=weeklyPayload(pattern,policy.shift_types??[],policy.allow_split_shifts===true,policy.allow_overnight_shifts===true);}catch(e){setError(e instanceof Error?e.message:t.failed);setBusy(false);return;}
  try{
   const r=await fetch("/api/attendance/schedules",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({schedule_code:code,name,name_ku:nameKu||null,name_ar:nameAr||null,schedule_type:scheduleType,time_zone:zone,effective_from:from,effective_to:to||null,weekly_pattern})});
   const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);
   setCode("");setName("");setNameKu("");setNameAr("");setScheduleType("");setZone("");setFrom("");setTo("");setPattern(blankWeek());setNotice(t.saved);await load();
  }catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function submitAssignment(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();if(assignmentReplacement==="temporary"&&!assignmentTo)return;setBusy(true);setError("");setNotice("");
  try{
   const r=await fetch("/api/attendance/assignments",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({employee_id:employeeId,schedule_id:scheduleId,effective_from:assignmentFrom,effective_to:assignmentTo||null,assignment_note:assignmentNote||null,replacement_kind:assignmentReplacement||null})});
   const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);
   setEmployeeId("");setScheduleId("");setAssignmentFrom("");setAssignmentTo("");setAssignmentNote("");setAssignmentReplacement("");setNotice(t.saved);await load();
  }catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function submitRecord(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy||!canRecordWithEmployeeAccess||!recordDate||!recordEmployeeId||!recordPolicyReady||!effectiveRecordSchedule||effectiveRecordSchedule.resolution.status==="failed")return;setBusy(true);setError("");setNotice("");
  let sessions:unknown;try{sessions=sessionPayload(recordSessions,recordStatusOptions.find(x=>x.value===recordStatus)?.session_requirement);}catch(e){setError(e instanceof Error?e.message:t.failed);setBusy(false);return;}
  try{
   const r=await fetch("/api/attendance/records",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({employee_id:recordEmployeeId,attendance_date:recordDate,schedule_assignment_id:recordScheduleAssignmentId||null,attendance_status:recordStatus,sessions,notes:recordNotes||null})});
   const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);
   setRecordEmployeeId("");setRecordScheduleAssignmentId("");setRecordStatus("");setRecordSessions([]);setRecordNotes("");setNotice(t.saved);await load();
  }catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 function startCorrection(record:AttendanceRecord){
  const effective=record.effective;if(!effective||busy)return;
  const person=record.employee??recordEmployees.find(e=>e.id===record.employee_id)??employees.find(e=>e.id===record.employee_id);
  setCorrectionEmployee(person?person.employee_number+" · "+person.full_name:record.employee_id);
  setCorrectionPolicy({date:"",options:{}});
  setCorrectionDate(record.attendance_date);setCorrectionRecordId(record.id);setCorrectionStatus(effective.attendance_status);
  setCorrectionSessions(sessionDrafts(effective.sessions??[]));setCorrectionNotes(effective.notes??"");setCorrectionReason("");
 }
 async function submitCorrection(e:React.FormEvent<HTMLFormElement>){
  e.preventDefault();if(busy||!canCorrect||!correctionRecordId||!correctionStatusOptions.some(x=>x.value===correctionStatus)||!correctionReason.trim())return;setBusy(true);setError("");setNotice("");
  let sessions:unknown;try{sessions=sessionPayload(correctionSessions,correctionStatusOptions.find(x=>x.value===correctionStatus)?.session_requirement);}catch(e){setError(e instanceof Error?e.message:t.failed);setBusy(false);return;}
  try{
   const r=await fetch("/api/attendance/corrections",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({record_id:correctionRecordId,proposed_status:correctionStatus,proposed_sessions:sessions,proposed_notes:correctionNotes||null,reason:correctionReason})});
   const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);
   setCorrectionRecordId("");setCorrectionReason("");setNotice(t.saved);await load();
  }catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 async function decide(url:string,idField:"schedule_id"|"assignment_id"|"record_id"|"correction_request_id",id:string,decision:"approved"|"rejected"){
  setBusy(true);setError("");setNotice("");
  try{const r=await fetch(url,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({[idField]:id,decision})});const d=await r.json();if(!r.ok)throw new Error(d.error||t.failed);setNotice(t.decisionSaved);await load();}
  catch(e){setError(e instanceof Error?e.message:t.failed);}finally{setBusy(false);}
 }
 if(!canView)return <p className="rounded-xl border bg-white p-8 text-center">{t.noPermission}</p>;
 const input="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm";
 const status=(s:string)=>s==="approved"?t.approved:s==="rejected"?t.rejected:t.pending;
 return <section dir={rtl?"rtl":"ltr"} lang={opsLocale(language)} className="space-y-5">
  <header><h3 className="text-xl font-bold text-[#10294b]">{t.title}</h3><p className="mt-1 text-sm text-slate-500">{t.intro}</p></header>
  {notice&&<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{notice}</p>}
  {error&&<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{opsError(language, error, "Unable to complete action.")}</p>}
  {!loading&&readSucceeded&&(scheduleOptions.length===0||zoneOptions.length===0)?<div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">{t.policyMissing}<pre className="mt-3 overflow-x-auto rounded-lg bg-white p-3 text-xs text-slate-700">{JSON.stringify({schedule_types:[],shift_types:[],attendance_statuses:[],holiday_types:[],weekdays:[],event_sources:[],rounding_methods:[],break_policies:[],time_zones:[],allow_overnight_shifts:null,allow_split_shifts:null,allow_overlapping_schedule_assignments:null,allow_overlapping_holidays:null,allow_overlapping_calendar_assignments:null,manual_attendance_allowed:null,attendance_approval_required:null,grace_period_minutes:null,late_after_minutes:null,early_departure_after_minutes:null,minimum_rest_minutes:null,maximum_daily_minutes:null},null,2)}</pre></div>:null}
  <div className="flex flex-wrap gap-2">
   <button type="button" onClick={()=>setTab("schedules")} className={tab==="schedules"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.schedules}</button>
   <button type="button" onClick={()=>setTab("assignments")} className={tab==="assignments"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.assignments}</button>
   <button type="button" onClick={()=>setTab("records")} className={tab==="records"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.register}</button>
   <button type="button" onClick={()=>setTab("calendars")} className={tab==="calendars"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.calendars}</button>
   <button type="button" onClick={()=>setTab("modes")} className={tab==="modes"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.modes}</button>
   <button type="button" onClick={()=>setTab("devices")} className={tab==="devices"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.devices}</button>
   <button type="button" onClick={()=>setTab("calculationRules")} className={tab==="calculationRules"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.calculationRules}</button>
   <button type="button" onClick={()=>setTab("financialPolicies")} className={tab==="financialPolicies"?"rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white":"rounded-lg border px-4 py-2 text-sm"}>{t.financialPolicies}</button>
   <button type="button" onClick={()=>void load()} disabled={loading||busy} className="rounded-lg border px-4 py-2 text-sm">{t.refresh}</button>
  </div>
  {tab==="schedules"?<>
   {canManageSchedules&&<form onSubmit={submitSchedule} className="space-y-3 rounded-xl border bg-white p-5">
    <h4 className="font-semibold text-[#10294b]">{t.create}</h4>
    <div className="grid gap-3 sm:grid-cols-2">
     <label className="text-xs font-medium text-slate-600">{t.code}<input required maxLength={50} value={code} onChange={e=>setCode(e.target.value)} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.name}<input required maxLength={200} value={name} onChange={e=>setName(e.target.value)} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.nameKu}<input maxLength={200} value={nameKu} onChange={e=>setNameKu(e.target.value)} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.nameAr}<input maxLength={200} value={nameAr} onChange={e=>setNameAr(e.target.value)} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.type}<select required value={scheduleType} onChange={e=>setScheduleType(e.target.value)} className={input}><option value="">—</option>{scheduleOptions.map(o=><option key={o.value} value={o.value}>{optionLabel(o,language)}</option>)}</select></label>
     <label className="text-xs font-medium text-slate-600">{t.zone}<select required value={zone} onChange={e=>setZone(e.target.value)} className={input}><option value="">—</option>{zoneOptions.map(o=><option key={o.value} value={o.value}>{optionLabel(o,language)}</option>)}</select></label>
     <label className="text-xs font-medium text-slate-600">{t.from}<input required type="date" value={from} onChange={e=>setFrom(e.target.value)} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.to}<input type="date" min={from||undefined} value={to} onChange={e=>setTo(e.target.value)} className={input}/></label>
    </div>
    <WeeklyScheduleEditor language={language} value={pattern} onChange={setPattern} types={policy.shift_types??[]} allowSplit={policy.allow_split_shifts===true} allowOvernight={policy.allow_overnight_shifts===true}/>
    <button disabled={busy||!readSucceeded||scheduleOptions.length===0||zoneOptions.length===0} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.save}</button>
   </form>}
   <p className="text-xs text-slate-500">{t.scheduleInfo}</p>
   <div className="overflow-x-auto rounded-xl border bg-white">
    {loading?<p className="p-8 text-center text-sm text-slate-500">{t.loading}</p>:!readSucceeded?null:schedules.length===0?<p className="p-8 text-center text-sm text-slate-500">{t.noSchedules}</p>:<table className="min-w-full text-start text-sm"><thead className="bg-slate-50 text-xs text-slate-500"><tr><th className="p-3">{t.code}</th><th className="p-3">{t.name}</th><th className="p-3">{t.type}</th><th className="p-3">{t.zone}</th><th className="p-3">{t.from}</th><th className="p-3">{t.to}</th><th className="p-3">{t.status}</th><th className="p-3">{t.decision}</th></tr></thead><tbody>{schedules.map(s=><tr key={s.id} className="border-t"><td className="p-3 font-semibold">{s.schedule_code} · v{s.version}</td><td className="p-3">{language==="KU"?(s.name_ku||s.name):language==="AR"?(s.name_ar||s.name):s.name}</td><td className="p-3">{s.schedule_type}</td><td className="p-3">{s.time_zone}</td><td className="p-3">{s.effective_from}</td><td className="p-3">{s.effective_to||"—"}</td><td className="p-3">{status(s.status)}</td><td className="p-3">{s.status==="pending"&&canApproveSchedules?<div className="flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/schedule-decisions","schedule_id",s.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/schedule-decisions","schedule_id",s.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></div>:"—"}</td></tr>)}</tbody></table>}
   </div>
   <AttendanceRegisterNav page={schedulePage} more={scheduleMore} onPage={setSchedulePage} language={language} busy={loading||busy}/>
  </>:tab==="assignments"?<>
   <AttendanceSharedSchedulesPanel permissions={permissions} language={language} schedules={approvedSchedules} employees={employees}/>
   {canManageAssignments&&!permissions.includes("hr.view")?<p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">{t.employeeAccess}</p>:null}
   {canAssignWithEmployeeAccess&&<form onSubmit={submitAssignment} className="space-y-3 rounded-xl border bg-white p-5">
    <h4 className="font-semibold text-[#10294b]">{t.assign}</h4>
    <div className="grid gap-3 sm:grid-cols-2">
     <label className="text-xs font-medium text-slate-600">{t.employee}<WorkforceEmployeePicker language={language} value={employeeId} onChange={id=>setEmployeeId(id)} className={input}  fallback={employees.find(e=>e.id===employeeId)} /></label>
     <label className="text-xs font-medium text-slate-600">{t.schedule}<AttendanceApprovedPicker kind="schedule" language={language} value={scheduleId} onChange={setScheduleId} date={assignmentFrom} end={assignmentTo} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.from}<input required type="date" value={assignmentFrom} onChange={e=>{setAssignmentFrom(e.target.value);setScheduleId("");}} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.to}<input required={assignmentReplacement==="temporary"} type="date" min={assignmentFrom||undefined} value={assignmentTo} onChange={e=>{setAssignmentTo(e.target.value);setScheduleId("");}} className={input}/></label>
    </div>
    <label className="block text-xs font-medium text-slate-600">{replacementCopy.label}<select value={assignmentReplacement} onChange={e=>setAssignmentReplacement(e.target.value)} className={input}><option value="">{replacementCopy.ordinary}</option><option value="permanent">{replacementCopy.permanent}</option><option value="temporary">{replacementCopy.temporary}</option></select></label>
    <label className="block text-xs font-medium text-slate-600">{t.note}<input maxLength={2000} value={assignmentNote} onChange={e=>setAssignmentNote(e.target.value)} className={input}/></label>
    <button disabled={busy||!readSucceeded||!scheduleId||!employeeId||(assignmentReplacement==="temporary"&&!assignmentTo)} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.save}</button>
   </form>}
   <div className="overflow-x-auto rounded-xl border bg-white">
    {loading?<p className="p-8 text-center text-sm text-slate-500">{t.loading}</p>:!readSucceeded?null:assignments.length===0?<p className="p-8 text-center text-sm text-slate-500">{t.noAssignments}</p>:<table className="min-w-full text-start text-sm"><thead className="bg-slate-50 text-xs text-slate-500"><tr><th className="p-3">{t.employee}</th><th className="p-3">{t.schedule}</th><th className="p-3">{t.from}</th><th className="p-3">{t.to}</th><th className="p-3">{t.status}</th><th className="p-3">{t.decision}</th></tr></thead><tbody>{assignments.map(a=><tr key={a.id} className="border-t"><td className="p-3">{employees.find(e=>e.id===a.employee_id)?.full_name??a.employee_id}</td><td className="p-3">{schedules.find(s=>s.id===a.schedule_id)?.schedule_code??a.schedule_id}</td><td className="p-3">{a.effective_from}</td><td className="p-3">{a.effective_to||"—"}</td><td className="p-3">{status(a.status)}{a.replacement_kind?<span className="block text-xs text-slate-600">{replacementCopy[a.replacement_kind]}</span>:null}</td><td className="p-3">{a.status==="pending"&&canApproveAssignments?<div className="flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/assignment-decisions","assignment_id",a.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/assignment-decisions","assignment_id",a.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></div>:"—"}</td></tr>)}</tbody></table>}
   </div>
   <AttendanceRegisterNav page={assignmentPage} more={assignmentMore} onPage={setAssignmentPage} language={language} busy={loading||busy}/>
  </>:tab==="records"?<>
   {canRecord&&!permissions.includes("hr.view")?<p className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">{t.recordEmployeeAccess}</p>:null}
   {canRecordWithEmployeeAccess&&<form onSubmit={submitRecord} className="space-y-3 rounded-xl border bg-white p-5">
    <h4 className="font-semibold text-[#10294b]">{t.recordTitle}</h4>
    {recordDate&&!currentRecordPolicy?<p role="status" className="text-sm text-slate-500">{t.loading}</p>:null}
    {currentRecordPolicy?.failed?<div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{t.error} <button type="button" disabled={busy} onClick={()=>{invalidateRecordPolicy();retryRecordPolicy(n=>n+1);}} className="rounded border px-2 py-1">{t.refresh}</button></div>:null}
    {currentRecordPolicy&&!currentRecordPolicy.failed&&(recordPolicy.manual_attendance_allowed!==true||typeof recordPolicy.attendance_approval_required!=="boolean"||recordStatusOptions.length===0)?<p className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-900">{t.recordPolicyMissing}</p>:null}
    <fieldset disabled={busy} className="space-y-3">
    <div className="grid gap-3 sm:grid-cols-2">
     <label className="text-xs font-medium text-slate-600">{t.attendanceDate}<input required type="date" value={recordDate} onChange={e=>{invalidateRecordPolicy();setRecordDate(e.target.value);setRecordEmployeeId("");resetRecordContext();}} className={input}/></label>
     <label className="text-xs font-medium text-slate-600">{t.employee}<WorkforceEmployeePicker language={language} value={recordEmployeeId} onChange={id=>{if(id!==recordEmployeeId){setRecordEmployeeId(id);resetRecordContext();}}} className={input} date={recordDate} fallback={recordEmployees.find(e=>e.id===recordEmployeeId)} /></label>
     <label className="text-xs font-medium text-slate-600">{t.attendanceStatus}<select required disabled={!currentRecordPolicy||currentRecordPolicy.failed||!recordEmployeeId} value={recordStatus} onChange={e=>setRecordStatus(e.target.value)} className={input}><option value="">—</option>{recordStatusOptions.map(o=><option key={o.value} value={o.value}>{optionLabel(o,language)}</option>)}</select></label>
     <div className="text-xs font-medium text-slate-600">{t.schedule}<p className={input+" min-h-10"} role="status">{!recordDate||!recordEmployeeId?resolutionCopy.select:!effectiveRecordSchedule?resolutionCopy.loading:effectiveRecordSchedule.resolution.status==="failed"?resolutionCopy.failed:effectiveRecordSchedule.resolution.status!=="assigned"?resolutionCopy.none:[effectiveRecordSchedule.schedule?.schedule_code??effectiveRecordSchedule.resolution.schedule_id,effectiveRecordSchedule.schedule?(language==="KU"?(effectiveRecordSchedule.schedule.name_ku||effectiveRecordSchedule.schedule.name):language==="AR"?(effectiveRecordSchedule.schedule.name_ar||effectiveRecordSchedule.schedule.name):effectiveRecordSchedule.schedule.name):"",effectiveRecordSchedule.resolution.scope?resolutionCopy[effectiveRecordSchedule.resolution.scope as "individual"|"department"|"group"]:""].filter(Boolean).join(" · ")}</p></div>
    </div>
    <AttendanceSessionsEditor language={language} value={recordSessions} onChange={setRecordSessions} date={recordDate} zone={effectiveRecordSchedule?.schedule?.time_zone} requirement={recordStatusOptions.find(x=>x.value===recordStatus)?.session_requirement} allowSplit={recordPolicy.allow_split_shifts===true}/>
    <label className="block text-xs font-medium text-slate-600">{t.note}<input maxLength={2000} value={recordNotes} onChange={e=>setRecordNotes(e.target.value)} className={input}/></label>
    <button disabled={busy||!recordDate||!recordEmployeeId||!effectiveRecordSchedule||effectiveRecordSchedule.resolution.status==="failed"||!recordPolicyReady} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.createRecord}</button>
    </fieldset>
   </form>}
   {canCorrect&&correctionRecordId&&<form onSubmit={submitCorrection} className="space-y-3 rounded-xl border border-amber-200 bg-amber-50 p-5">
    <h4 className="font-semibold text-[#10294b]">{t.correctionTitle}</h4>
    <p className="text-sm text-slate-700">{t.employee}: {correctionEmployee} · {t.attendanceDate}: {correctionDate}</p>
    <fieldset disabled={busy} className="space-y-3">
    <div className="grid gap-3 sm:grid-cols-2">
     <label className="text-xs font-medium text-slate-600">{t.proposedStatus}<select required value={correctionStatus} onChange={e=>setCorrectionStatus(e.target.value)} className={input}><option value="">—</option>{correctionStatusOptions.map(o=><option key={o.value} value={o.value}>{optionLabel(o,language)}</option>)}</select></label>
     <label className="text-xs font-medium text-slate-600">{t.proposedNotes}<input maxLength={2000} value={correctionNotes} onChange={e=>setCorrectionNotes(e.target.value)} className={input}/></label>
    </div>
    <AttendanceSessionsEditor language={language} value={correctionSessions} onChange={setCorrectionSessions} date={correctionDate} requirement={correctionStatusOptions.find(x=>x.value===correctionStatus)?.session_requirement} allowSplit={effectiveCorrectionPolicy.allow_split_shifts===true}/>
    <label className="block text-xs font-medium text-slate-600">{t.correctionReason}<textarea required maxLength={2000} rows={2} value={correctionReason} onChange={e=>setCorrectionReason(e.target.value)} className={input}/></label>
    <div className="flex flex-wrap gap-2"><button disabled={busy||!correctionStatusOptions.some(x=>x.value===correctionStatus)||!correctionReason.trim()} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.submitCorrection}</button><button type="button" disabled={busy} onClick={()=>setCorrectionRecordId("")} className="rounded-lg border px-4 py-2 text-sm">{t.cancel}</button></div>
    </fieldset>
   </form>}
   <div className="overflow-x-auto rounded-xl border bg-white">
    <div className="mb-2 flex flex-wrap items-center gap-2 text-sm">
      <label>{pageLabels[2]} <input type="date" value={historyDate}
        onChange={e=>{setHistoryDate(e.target.value);setRecordPage(1);}} className={input} /></label>
      <button type="button" disabled={recordPage===1} onClick={()=>setRecordPage(p=>p-1)} className="rounded border px-2 py-1 disabled:opacity-50">{pageLabels[0]}</button>
      <button type="button" disabled={!recordsHaveMore} onClick={()=>setRecordPage(p=>p+1)} className="rounded border px-2 py-1 disabled:opacity-50">{pageLabels[1]}</button>
    </div>
    {loading?<p className="p-8 text-center text-sm text-slate-500">{t.loading}</p>:!readSucceeded?null:records.length===0?<p className="p-8 text-center text-sm text-slate-500">{t.noRecords}</p>:<table className="min-w-full text-start text-sm"><thead className="bg-slate-50 text-xs text-slate-500"><tr><th className="p-3">{t.employee}</th><th className="p-3">{t.attendanceDate}</th><th className="p-3">{t.attendanceStatus}</th><th className="p-3">{t.sessions}</th><th className="p-3">{t.status}</th><th className="p-3">{t.decision}</th></tr></thead><tbody>{records.map(r=>{const effective=r.effective;const person=r.employee??recordEmployees.find(e=>e.id===r.employee_id)??employees.find(e=>e.id===r.employee_id);return <tr key={r.id} className="border-t align-top"><td className="p-3">{person?person.employee_number+" · "+person.full_name:r.employee_id}<span className="block text-xs text-slate-500">v{r.version}</span></td><td className="p-3">{r.attendance_date}</td><td className="p-3">{effective?.attendance_status??r.attendance_status}</td><td className="p-3">{effective?.sessions?.length??r.sessions.length}</td><td className="p-3">{!r.approval_required?t.recorded:status(r.status)}</td><td className="p-3"><div className="flex flex-wrap gap-2">{r.status==="pending"&&canReview?<><button disabled={busy} onClick={()=>void decide("/api/attendance/record-decisions","record_id",r.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-xs text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/record-decisions","record_id",r.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-xs text-white">{t.reject}</button></>:null}{effective&&canCorrect?<button disabled={busy} onClick={()=>startCorrection(r)} className="rounded border px-2 py-1 text-xs">{t.requestCorrection}</button>:null}</div>{r.corrections.length>0&&<details className="mt-2"><summary className="cursor-pointer text-xs text-slate-600">{t.corrections} ({r.corrections.length})</summary><div className="mt-2 space-y-2">{r.corrections.map(c=><div key={c.id} className="rounded border p-2 text-xs"><p>{c.proposed_status} · {status(c.decision?.decision??"pending")}</p><p className="text-slate-500">{c.reason}</p>{!c.decision&&canApproveCorrections?<div className="mt-2 flex gap-2"><button disabled={busy} onClick={()=>void decide("/api/attendance/correction-decisions","correction_request_id",c.id,"approved")} className="rounded bg-emerald-700 px-2 py-1 text-white">{t.approve}</button><button disabled={busy} onClick={()=>void decide("/api/attendance/correction-decisions","correction_request_id",c.id,"rejected")} className="rounded bg-red-700 px-2 py-1 text-white">{t.reject}</button></div>:null}</div>)}</div></details>}</td></tr>})}</tbody></table>}
   </div>
  </>:tab==="modes"?<AttendanceOperatingModesPanel permissions={permissions} language={language}/>:tab==="devices"?<AttendanceBiometricDevicesPanel permissions={permissions} language={language}/>:tab==="calculationRules"?<><AttendanceCalculationRulesPanel permissions={permissions} language={language}/><AttendanceCalculationPreviewPanel permissions={permissions} language={language}/></>:tab==="financialPolicies"?<AttendanceFinancialPoliciesPanel permissions={permissions} language={language}/>:<AttendanceHolidayCalendarsPanel permissions={permissions} language={language}/>}
 </section>;
}