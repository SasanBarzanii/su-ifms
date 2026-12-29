"use client";
import {useEffect,useState} from "react";
import {useRegisterRevision} from "@/src/lib/use-register-revision";


type Language="EN"|"KU"|"AR";
type Choice={id:string;adapter_key?:string;schedule_code?:string;version?:number;name?:string;name_ku?:string|null;name_ar?:string|null;effective_from?:string;effective_to?:string|null;employee_number?:string;full_name?:string;full_name_ku?:string|null;full_name_ar?:string|null;attendance_date?:string;classification?:string};
const copy={
 EN:{scheduleSearch:"Search approved schedules",calculationSearch:"Search approved calculations by employee name or number",schedule:"Choose an approved schedule",calculation:"Choose an approved calculation",date:"Filter by attendance date",loading:"Loading approved choices…",retry:"Retry loading choices",previous:"Previous",next:"Next",failed:"Unable to load approved choices.",none:"No matching approved choices."},
 KU:{scheduleSearch:"گەڕان بەدوای خشتە کاری پەسەندکراو",calculationSearch:"گەڕان بەدوای هەژمارکردنی پەسەندکراو بە ناو یان ژمارەی کارمەند",schedule:"خشتەیەکی کاری پەسەندکراو هەڵبژێرە",calculation:"هەژمارکردنێکی پەسەندکراو هەڵبژێرە",date:"پاڵاوتن بە بەرواری ئامادەبوون",loading:"هەڵبژاردنە پەسەندکراوەکان بار دەکرێن…",retry:"دووبارە هەوڵی بارکردن بدە",previous:"پێشوو",next:"دواتر",failed:"نەتوانرا هەڵبژاردنە پەسەندکراوەکان بار بکرێن.",none:"هیچ هەڵبژاردنێکی پەسەندکراوی گونجاو نییە."},
 AR:{scheduleSearch:"ابحث في الجداول المعتمدة",calculationSearch:"ابحث في الحسابات المعتمدة باسم الموظف أو رقمه",schedule:"اختر جدولاً معتمداً",calculation:"اختر حساباً معتمداً",date:"التصفية حسب تاريخ الحضور",loading:"جارٍ تحميل الخيارات المعتمدة…",retry:"أعد محاولة التحميل",previous:"السابق",next:"التالي",failed:"تعذر تحميل الخيارات المعتمدة.",none:"لا توجد خيارات معتمدة مطابقة."},
} as const;

const classifications:Record<string,readonly [string,string,string]>={
 on_time:["On time","لە کاتی خۆیدا","في الموعد"],late:["Late","دواکەوتوو","متأخر"],early_departure:["Early departure","ڕۆیشتنی پێشوەخت","انصراف مبكر"],
 late_and_early_departure:["Late and early departure","دواکەوتن و ڕۆیشتنی پێشوەخت","تأخر وانصراف مبكر"],partial_absence:["Partial absence","غیابی بەشێکی ڕۆژ","غياب جزئي"],
 full_day_absence:["Full-day absence","غیابی تەواوی ڕۆژ","غياب يوم كامل"],holiday_exempt:["Holiday exemption","لێخۆشبوونی پشوو","إعفاء عطلة"],
 approved_leave_exempt:["Approved leave exemption","لێخۆشبوونی مۆڵەتی پەسەندکراو","إعفاء إجازة معتمدة"],non_working_day:["Non-working day","ڕۆژی ناکاری","يوم غير عمل"]
};
export default function AttendanceApprovedPicker({kind,language,value,onChange,date,end,className}:{
 kind:"schedule"|"calculation"|"calendar"|"group"|"classification"|"device"|"department";language:Language;value:string;onChange:(id:string,choice?:Choice)=>void;date?:string;end?:string;className?:string
}){
 const [search,setSearch]=useState(""),[filterDate,setFilterDate]=useState("");
 const queryDate=kind==="calculation"?filterDate:date??"";
 const filterKey=JSON.stringify([kind,search,queryDate,end??""]);
 // Reset pagination when the scope changes (including A → B → A).
 const [scope,setScope]=useState({key:filterKey,visit:0,page:1});
 if(scope.key!==filterKey)setScope({key:filterKey,visit:scope.visit+1,page:1});
 const page=scope.key===filterKey?scope.page:1;
 const {revision,invalidate,isCurrent}=useRegisterRevision();
 const requestKey=JSON.stringify([filterKey,scope.visit,page,value,revision]);
 const [response,setResponse]=useState<{key:string;rows:Choice[];selected:Choice|null;more:boolean;failed:boolean}|null>(null);
 const current=scope.key===filterKey&&response?.key===requestKey?response:null;
 const ready=current!==null&&!current.failed;
 const choices=ready?current.rows:[];
 const selected=ready?current.selected:null;
 const more=ready&&current.more;
 const error=current?.failed===true;
 const words=copy[language];
 const additional=language==="KU"?["ساڵنامەی پشووی پەسەندکراو هەڵبژێرە","گەڕان لە ساڵنامە پەسەندکراوەکان","گرووپێکی چالاک هەڵبژێرە","گەڕان لە گرووپە چالاکەکان"]:language==="AR"?["اختر تقويم عطلات معتمداً","ابحث في التقويمات المعتمدة","اختر مجموعة نشطة","ابحث في المجموعات النشطة"]:["Choose an approved holiday calendar","Search approved holiday calendars","Choose an active group","Search active groups"];
 const extra=language==="KU"?["پۆلێنکردنی پەسەندکراو","ئامێری پەسەندکراو"]:language==="AR"?["تصنيف معتمد","جهاز معتمد"]:["Approved classification","Approved device"];
 const department=language==="KU"?"بەشی چالاک":language==="AR"?"قسم نشط":"Active department";
 const label=kind==="department"?department:kind==="classification"?extra[0]:kind==="device"?extra[1]:kind==="schedule"?words.schedule:kind==="calculation"?words.calculation:kind==="calendar"?additional[0]:additional[2],searchLabel=kind==="department"?department:kind==="classification"?extra[0]:kind==="device"?extra[1]:kind==="schedule"?words.scheduleSearch:kind==="calculation"?words.calculationSearch:kind==="calendar"?additional[1]:additional[3];
 const local=(en:string|undefined,ku:string|null|undefined,ar:string|null|undefined)=>(language==="KU"?ku:language==="AR"?ar:en)||en||"";
 const choiceLabel=(row:Choice)=>kind!=="calculation"?[row.schedule_code,row.version?"v"+row.version:"",local(row.name,row.name_ku,row.name_ar),row.effective_from,row.effective_to].filter(Boolean).join(" · "):
  [row.employee_number,local(row.full_name,row.full_name_ku,row.full_name_ar),row.attendance_date,(classifications[row.classification??""]?.[language==="EN"?0:language==="KU"?1:2]??row.classification)].filter(Boolean).join(" · ");
 useEffect(()=>{
  const controller=new AbortController();
  const timer=window.setTimeout(async()=>{
   const params=new URLSearchParams({kind,q:search,page:String(page)});
   if(queryDate)params.set("date",queryDate);
   if((kind==="schedule"||kind==="calendar"||kind==="department")&&end)params.set("end",end);
   if(value)params.set("selected",value);
   try{
    const response=await fetch("/api/attendance/approved-options?"+params,{cache:"no-store",signal:controller.signal});
    if(!response.ok)throw new Error();
    const data=await response.json();
    if(!Array.isArray(data?.rows))throw new Error();
    if(controller.signal.aborted||!isCurrent(revision))return;
    setResponse({key:requestKey,rows:data.rows,selected:data.selected??null,more:data.has_more===true,failed:false});
   }catch{
    if(!controller.signal.aborted&&isCurrent(revision))setResponse({key:requestKey,rows:[],selected:null,more:false,failed:true});
   }
  },search?200:0);
  return()=>{window.clearTimeout(timer);controller.abort();};
 },[kind,search,page,queryDate,end,value,requestKey,revision,isCurrent]);
 const selectedChoice=selected?.id===value?selected:null;
 const input=className??"rounded border bg-white p-2 text-sm";
 return <div className="grid min-w-0 flex-1 gap-2">
  <input aria-label={searchLabel} placeholder={searchLabel} maxLength={200} value={search}
   onChange={e=>{invalidate();setSearch(e.target.value);}} className={input}/>
  {kind==="calculation"&&<input aria-label={words.date} type="date" value={filterDate} onChange={e=>{invalidate();setFilterDate(e.target.value);onChange("");}} className={input}/>}
  <select required aria-label={label} value={value} disabled={!ready} onChange={e=>{
   if(!ready||!isCurrent(revision))return;
   const choice=choices.find(c=>c.id===e.target.value)??(selected?.id===e.target.value?selected:undefined);
   if(e.target.value&&!choice)return;
   invalidate();onChange(e.target.value,choice);
  }} className={input}>
   <option value="">— {label} —</option>
   {selectedChoice&&!choices.some(row=>row.id===value)&&<option value={selectedChoice.id}>{choiceLabel(selectedChoice)}</option>}
   {choices.map(row=><option value={row.id} key={row.id}>{choiceLabel(row)}</option>)}
  </select>
  {error?<><p role="alert" className="text-xs text-red-700">{words.failed}</p><button type="button" className="rounded border px-2 py-1 text-xs" onClick={invalidate}>{words.retry}</button></>:!ready?<p role="status" className="text-xs text-slate-500">{words.loading}</p>:choices.length===0?<p className="text-xs text-slate-500">{words.none}</p>:null}
  {(page>1||more)&&<div className="flex gap-2 text-xs">
   <button type="button" className="rounded border px-2 py-1 disabled:opacity-50" disabled={!ready||page<=1} onClick={()=>{if(!ready||!isCurrent(revision))return;invalidate();setScope(old=>({...old,page:page-1}));}}>{words.previous}</button>
   <button type="button" className="rounded border px-2 py-1 disabled:opacity-50" disabled={!ready||!more} onClick={()=>{if(!ready||!isCurrent(revision))return;invalidate();setScope(old=>({...old,page:page+1}));}}>{words.next}</button>
  </div>}
 </div>;
}
