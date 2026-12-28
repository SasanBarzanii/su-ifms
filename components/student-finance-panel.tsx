"use client";
import { localCalendarDate } from "@/src/lib/calendar-date";
import {useEffect,useReducer,useRef,useState} from "react";
import {initialRegisterState,studentRegisterCanUse,studentRegisterReducer} from "./student-finance-register-state";
import StudentRegisterPager from "@/components/student-register-pager";
import {academicOptionLabel,useStudentAcademicOptions} from "@/components/use-student-academic-options";
import { studentFinanceAuditText, studentFinanceDirection, studentFinanceError, studentFinanceLocale, studentFinanceName, studentFinanceWorkflowLabel } from "@/src/lib/student-finance-ui";
type Enrollment={id:string;academic_year:string;faculty_name:string;department_name:string;study_level:string;study_mode:string;enrollment_start_date:string;enrollment_end_date:string|null;is_current:boolean;created_at:string};
type Student={id:string;student_number:string;full_name:string;full_name_ku:string|null;full_name_ar:string|null;email:string|null;phone:string|null;admission_date:string;archived_at:string|null;student_enrollments:Enrollment[]};
type Props={language:string;canView:boolean;canCreate:boolean;canEdit:boolean;canArchive:boolean;canManageEnrollments:boolean;canViewAudit:boolean};
type StudentForm={student_number:string;full_name:string;full_name_ku:string;full_name_ar:string;email:string;phone:string;admission_date:string;academic_year:string;faculty_name:string;department_name:string;study_level:string;study_mode:string;enrollment_start_date:string;is_current:boolean};
type EnrollmentForm={academic_year:string;faculty_name:string;department_name:string;study_level:string;study_mode:string;enrollment_start_date:string;enrollment_end_date:string;is_current:boolean};
type AuditItem={action:string;description:string;created_at:string};
const today=localCalendarDate;
const emptyStudent=():StudentForm=>({student_number:"",full_name:"",full_name_ku:"",full_name_ar:"",email:"",phone:"",admission_date:today(),academic_year:"",faculty_name:"",department_name:"",study_level:"",study_mode:"",enrollment_start_date:today(),is_current:true});
const emptyEnrollment=():EnrollmentForm=>({academic_year:"",faculty_name:"",department_name:"",study_level:"",study_mode:"",enrollment_start_date:today(),enrollment_end_date:"",is_current:true});
const words={
 EN:{title:"Student Register",subtitle:"Student identity records and academic-year enrollment history. Tuition charges and payment plans are managed in Tuition & Installments.",search:"Search student number or name",new:"Register student",edit:"Edit student",save:"Save student",update:"Update student",studentNo:"Student number",name:"Full name",kuName:"Kurdish name",arName:"Arabic name",email:"Email",phone:"Phone",admission:"Admission date",year:"Academic year (e.g. 2026-2027)",faculty:"Faculty",department:"Department",level:"Study level",levelBachelor:"Bachelor's",levelMasters:"Master's",levelPhd:"PhD / Doctorate",levelHigherDiploma:"Higher Diploma",mode:"Study mode",morning:"Morning",parallel:"Parallel",evening:"Evening",start:"Enrollment start date",end:"Enrollment end date",current:"Current enrollment",create:"Create student",cancel:"Cancel",loading:"Loading student register…",registerFailed:"Unable to load the student register. Retry to view current results.",retry:"Retry student register",empty:"No student records found.",all:"Active students",archived:"Archived students",archive:"Archive",confirmArchive:"Confirm archive",history:"Enrollment history",addEnrollment:"Add enrollment",saveEnrollment:"Save enrollment",audit:"Audit history",noAudit:"No audit events recorded.",noPermission:"You do not have permission to view student records.",created:"Student record and initial enrollment created.",updated:"Student details updated.",archivedMsg:"Student record archived. Enrollment history is preserved.",enrollmentSaved:"Enrollment saved.",close:"Close",actions:"Actions",program:"Programme details",identity:"Student identity",contact:"Contact details",recorded:"Recorded",noCurrent:"No current enrollment",endHint:"Leave blank while enrollment remains open.",required:"Required fields are marked by the form.",error:"Unable to complete the request."},
 KU:{title:"تۆماری خوێندکاران",subtitle:"تۆمارەکانی ناسنامەی خوێندکار و مێژووی تۆمارکردنی ساڵانە. کرێی خوێندن و پلانی پارەدان لە بەشی کرێی خوێندن و قسطەکان بەڕێوە دەبرێن.",search:"گەڕان بە ژمارەی خوێندکار یان ناو",new:"تۆمارکردنی خوێندکار",edit:"دەستکاریکردنی خوێندکار",save:"پاشەکەوتکردنی خوێندکار",update:"نوێکردنەوەی خوێندکار",studentNo:"ژمارەی خوێندکار",name:"ناوی تەواو",kuName:"ناوی کوردی",arName:"ناوی عەرەبی",email:"ئیمەیڵ",phone:"ژمارەی تەلەفۆن",admission:"بەرواری وەرگرتن",year:"ساڵی خوێندن (وەک 2026-2027)",faculty:"کۆلێژ",department:"بەش",level:"ئاستی خوێندن",levelBachelor:"بەکالۆریۆس",levelMasters:"ماستەر",levelPhd:"دکتۆرا",levelHigherDiploma:"بڕوانامەی باڵای پیشەیی",mode:"جۆری خوێندن",morning:"بەیانی",parallel:"هاوتەریب",evening:"ئێواران",start:"بەرواری دەستپێکی تۆمارکردن",end:"بەرواری کۆتایی تۆمارکردن",current:"تۆمارکردنی ئێستا",create:"تۆمارکردنی خوێندکار",cancel:"هەڵوەشاندنەوە",loading:"تۆماری خوێندکاران بار دەکرێت…",registerFailed:"بارکردنی تۆماری خوێندکاران سەرکەوتوو نەبوو. دووبارە هەوڵ بدە بۆ بینینی ئەنجامەکانی ئێستا.",retry:"دووبارە بارکردنی تۆماری خوێندکاران",empty:"هیچ تۆمارێکی خوێندکار نەدۆزرایەوە.",all:"خوێندکارانی چالاک",archived:"خوێندکارە ئەرشیفکراوەکان",archive:"ئەرشیفکردن",confirmArchive:"پشتڕاستکردنەوەی ئەرشیفکردن",history:"مێژووی تۆمارکردن",addEnrollment:"زیادکردنی تۆمارکردن",saveEnrollment:"پاشەکەوتکردنی تۆمارکردن",audit:"مێژووی چاودێری",noAudit:"هیچ ڕووداوێکی چاودێری تۆمار نەکراوە.",noPermission:"مافی بینینی تۆماری خوێندکارانت نییە.",created:"تۆماری خوێندکار و تۆمارکردنی سەرەتایی دروستکران.",updated:"زانیارییەکانی خوێندکار نوێکرانەوە.",archivedMsg:"تۆماری خوێندکار ئەرشیف کرا. مێژووی تۆمارکردن پارێزراوە.",enrollmentSaved:"تۆمارکردن پاشەکەوت کرا.",close:"داخستن",actions:"کردارەکان",program:"زانیارییەکانی بەرنامە",identity:"ناسنامەی خوێندکار",contact:"زانیاری پەیوەندی",recorded:"تۆمارکراوە",noCurrent:"هیچ تۆمارکردنێکی ئێستا نییە",endHint:"ئەگەر تۆمارکردن بەردەوامە، بەتاڵی بهێڵەرەوە.",required:"خانە پێویستەکان لەلایەن فۆڕمەوە دیاریکراون.",error:"نەتوانرا داواکارییەکە تەواو بکرێت."},
 AR:{title:"سجل الطلبة",subtitle:"سجلات هوية الطلبة وسجل التسجيل الأكاديمي السنوي. تُدار الرسوم وخطط الأقساط في تبويب الرسوم والأقساط.",search:"البحث برقم الطالب أو الاسم",new:"تسجيل طالب",edit:"تعديل بيانات الطالب",save:"حفظ الطالب",update:"تحديث الطالب",studentNo:"الرقم الطلابي",name:"الاسم الكامل",kuName:"الاسم الكردي",arName:"الاسم العربي",email:"البريد الإلكتروني",phone:"الهاتف",admission:"تاريخ القبول",year:"السنة الدراسية (مثال 2026-2027)",faculty:"الكلية",department:"القسم",level:"المرحلة الدراسية",levelBachelor:"بكالوريوس",levelMasters:"ماجستير",levelPhd:"دكتوراه",levelHigherDiploma:"دبلوم عالٍ",mode:"نوع الدراسة",morning:"صباحي",parallel:"موازي",evening:"مسائي",start:"تاريخ بدء التسجيل",end:"تاريخ انتهاء التسجيل",current:"التسجيل الحالي",create:"إنشاء سجل الطالب",cancel:"إلغاء",loading:"جارٍ تحميل سجل الطلبة…",registerFailed:"تعذّر تحميل سجل الطلبة. أعد المحاولة لعرض النتائج الحالية.",retry:"إعادة تحميل سجل الطلبة",empty:"لا توجد سجلات طلبة.",all:"الطلبة النشطون",archived:"الطلبة المؤرشفون",archive:"أرشفة",confirmArchive:"تأكيد الأرشفة",history:"سجل التسجيلات",addEnrollment:"إضافة تسجيل",saveEnrollment:"حفظ التسجيل",audit:"سجل التدقيق",noAudit:"لا توجد أحداث تدقيق مسجلة.",noPermission:"ليس لديك إذن لعرض سجلات الطلبة.",created:"تم إنشاء سجل الطالب والتسجيل الأولي.",updated:"تم تحديث بيانات الطالب.",archivedMsg:"تمت أرشفة سجل الطالب مع الحفاظ على سجل التسجيلات.",enrollmentSaved:"تم حفظ التسجيل.",close:"إغلاق",actions:"الإجراءات",program:"بيانات البرنامج",identity:"هوية الطالب",contact:"بيانات الاتصال",recorded:"مسجل",noCurrent:"لا يوجد تسجيل حالي",endHint:"اتركه فارغاً ما دام التسجيل مستمراً.",required:"الحقول المطلوبة محددة في النموذج.",error:"تعذر إكمال الطلب."}
};
export default function StudentFinancePanel(p:Props){
 const t=words[p.language as keyof typeof words]??words.EN;
 // Changing permissions discards selections and pending register evidence. A
 // viewer without permission never mounts a component that requests records.
 if(!p.canView)return <div dir={studentFinanceDirection(p.language)} className="rounded-xl border border-amber-200 bg-amber-50 p-5 text-sm text-amber-900">{t.noPermission}</div>;
 const permissionScope=[p.canCreate,p.canEdit,p.canArchive,p.canManageEnrollments,p.canViewAudit].join(":");
 return <StudentFinanceRegister {...p} key={permissionScope}/>;
}
function StudentFinanceRegister(p:Props){
 const t=words[p.language as keyof typeof words]??words.EN;
 const [register,dispatchRegister]=useReducer(studentRegisterReducer<Student>,initialRegisterState<Student>());
 const registerRevision=useRef(0),mutation=useRef(""),auditRevision=useRef(0);
 const [busy,setBusy]=useState(""),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [page,setPage]=useState(1);
 const {rows,count}=register;
 const loading=register.status==="loading";
 const [query,setQuery]=useState(""),[showArchived,setShowArchived]=useState(false),[form,setForm]=useState<StudentForm>(emptyStudent()),[editing,setEditing]=useState<Student|null>(null);
 const [enrolling,setEnrolling]=useState<Student|null>(null),[enrollmentForm,setEnrollmentForm]=useState<EnrollmentForm>(emptyEnrollment()),[editingEnrollment,setEditingEnrollment]=useState<Enrollment|null>(null);
 const [archiving,setArchiving]=useState(""),[auditOpen,setAuditOpen]=useState(""),[audit,setAudit]=useState<Record<string,{items:AuditItem[];page:number;count:number}>>({});
 const academicDate=enrolling?enrollmentForm.enrollment_start_date:form.enrollment_start_date;
 const academic=useStudentAcademicOptions(academicDate,p.canView&&p.canManageEnrollments&&!editing&&(Boolean(enrolling)||p.canCreate),p.language);
 const historical=enrolling&&academicDate===editingEnrollment?.enrollment_start_date?editingEnrollment:null;
 const permits=(level:string,mode:string)=>(academic.study_levels.some(e=>e.value===level)&&academic.study_modes.some(e=>e.value===mode))||(historical?.study_level===level&&historical.study_mode===mode);
 const revision=register.revision;
 useEffect(()=>{
  const controller=new AbortController();
  const currentRequest=()=>!controller.signal.aborted&&revision===registerRevision.current;
  const timer=window.setTimeout(()=>{void (async()=>{
   try{
    const params=new URLSearchParams({page:String(page)});
    if(query.trim())params.set("q",query.trim());
    if(showArchived)params.set("archived","true");
    const r=await fetch("/api/student-finance/students?"+params.toString(),{cache:"no-store",signal:controller.signal}),d=await r.json();
    if(!r.ok)throw new Error(d.error||"");
    if(!Array.isArray(d.students)||!Number.isSafeInteger(d.count)||d.count<0)throw new Error("");
    if(currentRequest())dispatchRegister({type:"success",revision,rows:d.students,count:d.count});
   }catch(e){if(currentRequest())dispatchRegister({type:"failure",revision,error:e instanceof Error?e.message:""});}
  })();},180);
  return()=>{window.clearTimeout(timer);controller.abort();};
 },[query,showArchived,page,revision]);

 // Invalidate immediately, not after the debounce or network response. The
 // ref also rejects already-captured callbacks before the next render.
 function refreshRegister(){
  dispatchRegister({type:"start",revision:++registerRevision.current});
  if(editing)resetStudent();
  setEnrolling(null);setEditingEnrollment(null);setArchiving("");
  ++auditRevision.current;setAuditOpen("");setAudit({});
 }
 function changeFilter(change:()=>void){
  refreshRegister();setError("");setNotice("");change();
 }
 function currentRecord(id:string){
  return !mutation.current&&studentRegisterCanUse(register,registerRevision.current,id);
 }
 function beginMutation(key:string){
  if(mutation.current)return false;
  mutation.current=key;setBusy(key);setError("");setNotice("");return true;
 }
 function finishMutation(){mutation.current="";setBusy("");}
 function selectAcademic(kind:"study_levels"|"study_modes",value:string,onChange:(value:string)=>void){
  const label=kind==="study_levels"?t.level:t.mode;
  const choices=academic[kind];
  const oldValue=kind==="study_levels"?historical?.study_level:historical?.study_mode;
  return <label className="block text-sm text-slate-700">{label}<select required disabled={Boolean(busy)} value={choices.some(option=>option.value===value)||oldValue===value?value:""} onChange={e=>onChange(e.target.value)} className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2 text-sm">
   <option value="">{academic.placeholder}</option>
   {oldValue&&!choices.some(option=>option.value===oldValue)&&<option value={oldValue}>{studentFinanceWorkflowLabel(oldValue,p.language)}</option>}
   {choices.map(option=><option key={option.value} value={option.value}>{academicOptionLabel(option,p.language)}</option>)}
  </select></label>;
 }
 function resetStudent(){setEditing(null);setForm(emptyStudent());}
 function startEdit(s:Student){
  if(!p.canEdit||showArchived||!currentRecord(s.id))return;
  setEditing(s);setEnrolling(null);setEditingEnrollment(null);setArchiving("");
  setForm({student_number:s.student_number,full_name:s.full_name,full_name_ku:s.full_name_ku??"",full_name_ar:s.full_name_ar??"",email:s.email??"",phone:s.phone??"",admission_date:s.admission_date,academic_year:"",faculty_name:"",department_name:"",study_level:"",study_mode:"",enrollment_start_date:today(),is_current:true});
 }
 function startEnrollment(s:Student,e?:Enrollment){
  if(!p.canManageEnrollments||showArchived||!currentRecord(s.id)||e&&!s.student_enrollments.some(item=>item.id===e.id))return;
  resetStudent();setArchiving("");setEnrolling(s);setEditingEnrollment(e??null);
  setEnrollmentForm(e?{academic_year:e.academic_year,faculty_name:e.faculty_name,department_name:e.department_name,study_level:e.study_level,study_mode:e.study_mode,enrollment_start_date:e.enrollment_start_date,enrollment_end_date:e.enrollment_end_date??"",is_current:e.is_current}:emptyEnrollment());
 }
 async function submitStudent(event:React.FormEvent<HTMLFormElement>){
  event.preventDefault();
  if(showArchived||(editing?(!p.canEdit||!currentRecord(editing.id)):(!p.canCreate||!p.canManageEnrollments||!permits(form.study_level,form.study_mode)))||!beginMutation("student"))return;
  const body=editing?{student_number:form.student_number,full_name:form.full_name,full_name_ku:form.full_name_ku||null,full_name_ar:form.full_name_ar||null,email:form.email||null,phone:form.phone||null,admission_date:form.admission_date}:form;
  let certainResponse=false;
  try{
   const r=await fetch(editing?"/api/student-finance/students/"+editing.id:"/api/student-finance/students",{method:editing?"PATCH":"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),d=await r.json();
   certainResponse=r.status<500;
   if(!r.ok)throw new Error(d.error||t.error);
   setNotice(editing?t.updated:t.created);resetStudent();refreshRegister();
  }catch(e){setError(studentFinanceError(e,p.language,t.error));if(!certainResponse)refreshRegister();}finally{finishMutation();}
 }
 async function submitEnrollment(event:React.FormEvent<HTMLFormElement>){
  event.preventDefault();
  if(!enrolling||!p.canManageEnrollments||showArchived||!currentRecord(enrolling.id)||!permits(enrollmentForm.study_level,enrollmentForm.study_mode)||!beginMutation("enrollment"))return;
  const body={...enrollmentForm,enrollment_end_date:enrollmentForm.enrollment_end_date||null};
  let certainResponse=false;
  try{
   const r=await fetch(editingEnrollment?"/api/student-finance/enrollments/"+editingEnrollment.id:"/api/student-finance/students/"+enrolling.id+"/enrollments",{method:editingEnrollment?"PATCH":"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}),d=await r.json();
   certainResponse=r.status<500;
   if(!r.ok)throw new Error(d.error||t.error);
   setNotice(t.enrollmentSaved);refreshRegister();
  }catch(e){setError(studentFinanceError(e,p.language,t.error));if(!certainResponse)refreshRegister();}finally{finishMutation();}
 }
 function chooseArchive(id:string){
  if(!p.canArchive||showArchived||!currentRecord(id))return;
  setArchiving(archiving===id?"":id);
 }
 async function archive(id:string){
  if(!p.canArchive||showArchived||archiving!==id||!currentRecord(id)||!beginMutation(id))return;
  let certainResponse=false;
  try{
   const r=await fetch("/api/student-finance/students/"+id+"/archive",{method:"POST"}),d=await r.json();
   certainResponse=r.status<500;
   if(!r.ok)throw new Error(d.error||t.error);
   setNotice(t.archivedMsg);refreshRegister();
  }catch(e){setError(studentFinanceError(e,p.language,t.error));if(!certainResponse)refreshRegister();}finally{finishMutation();}
 }
 async function showAudit(id:string,page?:number){
  if(!p.canViewAudit||!currentRecord(id))return;
  const requestedAudit=++auditRevision.current;
  if(page===undefined&&auditOpen===id){setAuditOpen("");return;}
  setAuditOpen(id);
  // A new page or reopened audit view must not present stale evidence.
  setAudit(old=>{const next={...old};delete next[id];return next;});
  setError("");
  try{
   const r=await fetch("/api/student-finance/students/"+id+"/audit-history?page="+(page??1),{cache:"no-store"}),d=await r.json();
   if(!r.ok)throw new Error(d.error||t.error);
   if(requestedAudit===auditRevision.current&&revision===registerRevision.current)setAudit(old=>({...old,[id]:{items:d.audit_history??[],count:d.count??0,page:d.page??1}}));
  }catch(e){if(requestedAudit===auditRevision.current&&revision===registerRevision.current){setAuditOpen("");setError(studentFinanceError(e,p.language,t.error));}}
 }
 const field=(label:string,value:string,onChange:(value:string)=>void,required=true,type="text",max=200)=><label className="block text-sm text-slate-700">{label}<input required={required} disabled={Boolean(busy)} type={type} maxLength={max} value={value} onChange={e=>onChange(e.target.value)} className="mt-1 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus:border-[#d6b45a] focus:outline-none"/></label>;
 const current=(s:Student)=>s.student_enrollments.find(e=>e.is_current);
 return <div className="space-y-5" dir={studentFinanceDirection(p.language)}>
  <header><h2 className="text-xl font-bold text-[#10294b]">{t.title}</h2><p className="mt-1 text-sm text-slate-500">{t.subtitle}</p></header>
  {error&&<div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{error}</div>}
  {notice&&<div role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{notice}</div>}
  <div className="flex flex-wrap items-end justify-between gap-3 rounded-xl border border-slate-200 bg-white p-4">
   <label className="min-w-0 flex-1 basis-48 text-sm">{t.search}<input value={query} onChange={e=>changeFilter(()=>{setQuery(e.target.value);setPage(1);})} className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2"/></label>
   <div className="flex flex-wrap gap-2">{p.canArchive&&<button type="button" onClick={()=>changeFilter(()=>{setShowArchived(!showArchived);setPage(1);})} className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold text-[#10294b]">{showArchived?t.all:t.archived}</button>}{p.canCreate&&p.canManageEnrollments&&!showArchived&&<button type="button" disabled={Boolean(busy)} onClick={()=>{resetStudent();setEnrolling(null);setEditingEnrollment(null);setArchiving("");}} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t.new}</button>}</div>
  </div>
  {p.canCreate&&p.canManageEnrollments&&!editing&&!enrolling&&!showArchived&&<section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"><h3 className="font-bold text-[#10294b]">{t.new}</h3>
   <form onSubmit={submitStudent} className="mt-4 space-y-4">
    <div><h4 className="mb-2 text-sm font-semibold text-[#10294b]">{t.identity}</h4><div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">{field(t.studentNo,form.student_number,v=>setForm({...form,student_number:v}),true,"text",50)}{field(t.name,form.full_name,v=>setForm({...form,full_name:v}))}{field(t.kuName,form.full_name_ku,v=>setForm({...form,full_name_ku:v}),false)}{field(t.arName,form.full_name_ar,v=>setForm({...form,full_name_ar:v}),false)}{field(t.admission,form.admission_date,v=>setForm({...form,admission_date:v}),true,"date")}</div></div>
    <div><h4 className="mb-2 text-sm font-semibold text-[#10294b]">{t.contact}</h4><div className="grid gap-3 md:grid-cols-2">{field(t.email,form.email,v=>setForm({...form,email:v}),false,"email",254)}{field(t.phone,form.phone,v=>setForm({...form,phone:v}),false,"tel",50)}</div></div>
    <div><h4 className="mb-2 text-sm font-semibold text-[#10294b]">{t.program}</h4><div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">{field(t.year,form.academic_year,v=>setForm({...form,academic_year:v}),true,"text",9)}{field(t.faculty,form.faculty_name,v=>setForm({...form,faculty_name:v}))}{field(t.department,form.department_name,v=>setForm({...form,department_name:v}))}{selectAcademic("study_levels",form.study_level,v=>setForm({...form,study_level:v}))}{selectAcademic("study_modes",form.study_mode,v=>setForm({...form,study_mode:v}))}{field(t.start,form.enrollment_start_date,v=>setForm({...form,enrollment_start_date:v}),true,"date")}</div></div>
    {academic.guidance&&<p role="status" className="text-sm text-amber-800">{academic.guidance}</p>}
    <div className="flex flex-wrap gap-2"><button disabled={Boolean(busy)||!permits(form.study_level,form.study_mode)} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{busy==="student"?t.loading:t.create}</button><span className="self-center text-xs text-slate-400">{t.required}</span></div>
   </form></section>}
  {editing&&<section className="rounded-xl border border-slate-200 bg-white p-5"><div className="flex items-center justify-between"><h3 className="font-bold text-[#10294b]">{t.edit}: {editing.student_number}</h3><button type="button" disabled={Boolean(busy)} onClick={resetStudent} className="text-sm text-slate-500 underline">{t.cancel}</button></div><form onSubmit={submitStudent} className="mt-4 grid gap-3 md:grid-cols-2 xl:grid-cols-3">{field(t.studentNo,form.student_number,v=>setForm({...form,student_number:v}),true,"text",50)}{field(t.name,form.full_name,v=>setForm({...form,full_name:v}))}{field(t.kuName,form.full_name_ku,v=>setForm({...form,full_name_ku:v}),false)}{field(t.arName,form.full_name_ar,v=>setForm({...form,full_name_ar:v}),false)}{field(t.email,form.email,v=>setForm({...form,email:v}),false,"email",254)}{field(t.phone,form.phone,v=>setForm({...form,phone:v}),false,"tel",50)}{field(t.admission,form.admission_date,v=>setForm({...form,admission_date:v}),true,"date")}<button disabled={Boolean(busy)||loading} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t.update}</button></form></section>}
  {enrolling&&<section className="rounded-xl border border-slate-200 bg-white p-5"><div className="flex items-center justify-between"><h3 className="font-bold text-[#10294b]">{editingEnrollment?t.edit:t.addEnrollment}: {enrolling.student_number}</h3><button type="button" disabled={Boolean(busy)} onClick={()=>{setEnrolling(null);setEditingEnrollment(null);}} className="text-sm text-slate-500 underline">{t.cancel}</button></div><form onSubmit={submitEnrollment} className="mt-4 grid gap-3 md:grid-cols-2 xl:grid-cols-3">{field(t.year,enrollmentForm.academic_year,v=>setEnrollmentForm({...enrollmentForm,academic_year:v}),true,"text",9)}{field(t.faculty,enrollmentForm.faculty_name,v=>setEnrollmentForm({...enrollmentForm,faculty_name:v}))}{field(t.department,enrollmentForm.department_name,v=>setEnrollmentForm({...enrollmentForm,department_name:v}))}{selectAcademic("study_levels",enrollmentForm.study_level,v=>setEnrollmentForm({...enrollmentForm,study_level:v}))}{selectAcademic("study_modes",enrollmentForm.study_mode,v=>setEnrollmentForm({...enrollmentForm,study_mode:v}))}{field(t.start,enrollmentForm.enrollment_start_date,v=>setEnrollmentForm({...enrollmentForm,enrollment_start_date:v}),true,"date")}{field(t.end,enrollmentForm.enrollment_end_date,v=>setEnrollmentForm({...enrollmentForm,enrollment_end_date:v}),false,"date")}<label className="flex items-center gap-2 text-sm"><input type="checkbox" disabled={Boolean(busy)} checked={enrollmentForm.is_current} onChange={e=>setEnrollmentForm({...enrollmentForm,is_current:e.target.checked})}/>{t.current}</label>{academic.guidance&&!historical&&<p role="status" className="md:col-span-2 text-sm text-amber-800">{academic.guidance}</p>}<button disabled={Boolean(busy)||loading||!permits(enrollmentForm.study_level,enrollmentForm.study_mode)} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t.saveEnrollment}</button></form><p className="mt-2 text-xs text-slate-400">{t.endHint}</p></section>}
  <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="flex items-center justify-between border-b border-slate-200 p-4"><h3 className="font-bold text-[#10294b]">{showArchived?t.archived:t.all}</h3><span className="text-xs text-slate-500">{register.status==="ready"?rows.length:"—"} · {t.recorded}</span></div>
   {loading?<p role="status" className="p-8 text-center text-sm text-slate-500">{t.loading}</p>:register.status==="failed"?<div className="p-8 text-center"><p role="alert" className="text-sm text-red-800">{studentFinanceError(new Error(register.error),p.language,t.registerFailed)}</p><button type="button" onClick={refreshRegister} className="mt-3 rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold text-[#10294b]">{t.retry}</button></div>:rows.length===0?<p className="p-8 text-center text-sm text-slate-500">{t.empty}</p>:<div className="divide-y divide-slate-100">{rows.map(s=>{const cur=current(s);return <article key={s.id} className="p-4">
    <div className="flex flex-wrap items-start justify-between gap-3"><div><p className="font-bold text-[#10294b]"><bdi>{s.student_number}</bdi> · <bdi>{studentFinanceName(s.full_name,s.full_name_ku,s.full_name_ar,p.language)}</bdi></p><p className="mt-1 text-sm text-slate-500">{cur?cur.faculty_name+" · "+cur.department_name:t.noCurrent}</p><p className="mt-1 text-xs text-slate-400">{cur?cur.academic_year+" · "+studentFinanceWorkflowLabel(cur.study_level,p.language)+" · "+(studentFinanceWorkflowLabel(cur.study_mode,p.language)):""}</p></div><div className="flex flex-wrap gap-2">{!showArchived&&p.canEdit&&<button type="button" disabled={Boolean(busy)} onClick={()=>startEdit(s)} className="rounded-md border px-3 py-1.5 text-xs font-semibold">{t.edit}</button>}{!showArchived&&p.canManageEnrollments&&<button type="button" disabled={Boolean(busy)} onClick={()=>startEnrollment(s)} className="rounded-md border px-3 py-1.5 text-xs font-semibold">{t.addEnrollment}</button>}{p.canViewAudit&&<button type="button" disabled={Boolean(busy)} onClick={()=>void showAudit(s.id)} className="rounded-md border px-3 py-1.5 text-xs font-semibold">{t.audit}</button>}{!showArchived&&p.canArchive&&<button type="button" disabled={Boolean(busy)} onClick={()=>chooseArchive(s.id)} className="rounded-md border border-amber-300 px-3 py-1.5 text-xs font-semibold text-amber-800">{t.archive}</button>}</div></div>
    {archiving===s.id&&<div className="mt-3 flex items-center gap-2 rounded-lg bg-amber-50 p-3 text-sm"><span className="flex-1">{t.confirmArchive} · {s.student_number}</span><button type="button" disabled={Boolean(busy)} onClick={()=>void archive(s.id)} className="rounded bg-amber-700 px-3 py-1.5 text-white">{t.confirmArchive}</button><button type="button" onClick={()=>setArchiving("")} className="underline">{t.cancel}</button></div>}
    {s.student_enrollments.length>0&&<details className="mt-3 rounded-lg bg-slate-50 p-3"><summary className="cursor-pointer text-sm font-semibold text-[#10294b]">{t.history} ({s.student_enrollments.length})</summary><div className="mt-2 space-y-2">{s.student_enrollments.map(e=><div key={e.id} className="flex flex-wrap items-center justify-between gap-2 rounded border border-slate-200 bg-white p-3 text-sm"><div><p className="font-semibold">{e.academic_year} · {e.faculty_name} · {e.department_name}</p><p className="text-xs text-slate-500">{studentFinanceWorkflowLabel(e.study_level,p.language)} · {studentFinanceWorkflowLabel(e.study_mode,p.language)} · {e.is_current?t.current:t.recorded}</p></div>{p.canManageEnrollments&&!showArchived&&<button type="button" disabled={Boolean(busy)} onClick={()=>startEnrollment(s,e)} className="text-xs font-semibold text-[#10294b] underline">{t.edit}</button>}</div>)}</div></details>}
    {p.canViewAudit&&auditOpen===s.id&&<div className="mt-3 rounded-lg border border-slate-200 p-3"><p className="mb-2 text-sm font-semibold">{t.audit}</p>{!audit[s.id]?<p role="status" className="text-xs text-slate-500">{t.loading}</p>:audit[s.id].items.length===0?<p className="text-xs text-slate-500">{t.noAudit}</p>:<ul className="space-y-1 text-xs text-slate-500">{audit[s.id].items.map((a,i)=><li key={i}><bdi>{new Date(a.created_at).toLocaleString(studentFinanceLocale(p.language))}</bdi> · <bdi>{studentFinanceAuditText(a.action,a.description,p.language)}</bdi></li>)}</ul>}{audit[s.id]&&<StudentRegisterPager language={p.language} page={audit[s.id].page} count={audit[s.id].count} onPage={n=>void showAudit(s.id,n)} busy={Boolean(busy)} />}</div>}
   </article>})}</div>}
   {register.status==="ready"&&<StudentRegisterPager language={p.language} page={page} count={count} onPage={n=>changeFilter(()=>setPage(n))} busy={Boolean(busy)} />}
  </section>
 </div>;
}
