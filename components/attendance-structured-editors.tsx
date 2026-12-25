"use client";

export type AttendanceLanguage="EN"|"KU"|"AR";
type Choice={value:string;label?:string;label_en?:string;label_ku?:string;label_ar?:string};
export type ShiftDraft={shift_type:string;start_time:string;end_time:string;end_day_offset:0|1;break_minutes:string};
export type WeekdayDraft={weekday:number;shifts:ShiftDraft[]};
export type SessionDraft={checkIn:string;inOffset:string;checkOut:string;outOffset:string};
export const blankWeek=():WeekdayDraft[]=>Array.from({length:7},(_,i)=>({weekday:i+1,shifts:[]}));
export const blankShift=():ShiftDraft=>({shift_type:"",start_time:"",end_time:"",end_day_offset:0,break_minutes:""});
export function weeklyPayload(days:WeekdayDraft[],options:Choice[],allowSplit:boolean,allowOvernight:boolean){
 if(days.length!==7||new Set(days.map(x=>x.weekday)).size!==7||days.some(x=>x.weekday<1||x.weekday>7))throw Error("All seven weekdays must be explicitly defined.");
 const minutes=(s:string)=>Number(s.slice(0,2))*60+Number(s.slice(3,5));
 return days.map(day=>{
  if(day.shifts.length>1&&!allowSplit)throw Error("Split shifts require an approved policy.");
  return {weekday:day.weekday,shifts:day.shifts.map(s=>{
   if(!options.some(x=>x.value===s.shift_type))throw Error("Select an approved shift type.");
   if(!/^([01]\d|2[0-3]):[0-5]\d$/.test(s.start_time)||!/^([01]\d|2[0-3]):[0-5]\d$/.test(s.end_time))throw Error("Enter valid shift start and end times.");
   if(s.end_day_offset===1&&!allowOvernight)throw Error("Overnight shifts require an approved policy.");
   const start=minutes(s.start_time),end=minutes(s.end_time),duration=end-start+s.end_day_offset*1440;
   if(duration<=0||(s.end_day_offset===1&&end>start))throw Error("Shift end time must match the selected end day.");
   const b=s.break_minutes===""?null:Number(s.break_minutes);
   if(b!==null&&(!/^\d+$/.test(s.break_minutes)||!Number.isSafeInteger(b)||b>=duration))throw Error("Break minutes must be a whole number shorter than the shift.");
   return {...s,break_minutes:b};
  })};
 });
}
export function sessionDrafts(sessions:{check_in_at:string;check_out_at:string}[]):SessionDraft[]{
 const split=(s:string)=>{const m=/^(.*?)(Z|[+-]\d{2}:\d{2})$/.exec(s);return m?[m[1],m[2]==="Z"?"+00:00":m[2]]:[s,""];};
 return sessions.map(s=>{const [checkIn,inOffset]=split(s.check_in_at),[checkOut,outOffset]=split(s.check_out_at);return {checkIn,inOffset,checkOut,outOffset};});
}
/** Infer an offset only when the approved zone resolves the selected wall time uniquely.
 * Gaps and ambiguous daylight-saving transitions require an explicit operator offset. */
export function uniqueWallOffset(value:string,zone?:string):string{
 if(!zone||!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(value))return "";
 try{
  const naive=Date.parse(value+"Z");
  if(!Number.isFinite(naive))return "";
  const fmt=new Intl.DateTimeFormat("en-GB",{timeZone:zone,year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit",hourCycle:"h23",timeZoneName:"shortOffset"});
  const candidates=new Set<string>();
  for(const delta of [-86400000,0,86400000]){
   const name=fmt.formatToParts(new Date(naive+delta)).find(p=>p.type==="timeZoneName")?.value;
   const match=/^GMT([+-])(\d{1,2})(?::(\d{2}))?$/.exec(name??"");
   if(name==="GMT")candidates.add("+00:00");
   else if(match)candidates.add(match[1]+match[2].padStart(2,"0")+":"+(match[3]??"00"));
  }
  const matching=[...candidates].filter(offset=>{
   const parts=Object.fromEntries(fmt.formatToParts(new Date(value+offset)).map(p=>[p.type,p.value]));
   return parts.year+"-"+parts.month+"-"+parts.day+"T"+parts.hour+":"+parts.minute===value.slice(0,16);
  });
  return matching.length===1?matching[0]:"";
 }catch{return "";}
}
export function sessionPayload(rows:SessionDraft[],requirement?:string){
 if(requirement==="required"&&!rows.length)throw Error("This attendance status requires at least one session.");
 if(requirement==="forbidden"&&rows.length)throw Error("This attendance status does not allow sessions.");
 let prev=-Infinity;
 const stamp=(value:string,offset:string)=>{
  if(!/^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?$/.test(value)||!(/^[+-](?:0\d|1[0-4]):[0-5]\d$/.test(offset)))throw Error("Enter a session date, time and UTC offset.");
  const date=value.slice(0,10),dateValue=new Date(date+"T00:00:00Z");
  if(!Number.isFinite(dateValue.getTime())||dateValue.toISOString().slice(0,10)!==date)throw Error("Enter a session date, time and UTC offset.");
  const full=(value.length===16?value+":00":value)+offset;
  if(!Number.isFinite(Date.parse(full)))throw Error("Enter a session date, time and UTC offset.");
  return full;
 };
 return rows.map(r=>{const check_in_at=stamp(r.checkIn,r.inOffset),check_out_at=stamp(r.checkOut,r.outOffset),a=Date.parse(check_in_at),b=Date.parse(check_out_at);
  if(a>=b||a<=prev)throw Error("Sessions must be chronological, positive and non-overlapping.");
  prev=b;return {check_in_at,check_out_at};});
}
const text={
 EN:{days:["Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"],off:"Non-working day",add:"Add shift",remove:"Remove",kind:"Shift type",start:"Start time",end:"End time",same:"Same day",next:"Following day",endDay:"End day",break:"Break minutes (blank = unspecified)",session:"Session",addSession:"Add session",none:"No sessions recorded",checkIn:"Check-in date and time",checkOut:"Check-out date and time",offset:"UTC offset (e.g. +03:00)",zone:"Assigned time zone",sessionHelp:"Enter actual date, time and offset for each session. Use the following date for approved overnight work.",week:"Set work hours individually for each day. Days with no shifts are non-working days. Add split or overnight shifts only when the approved policy allows them."},
 KU:{days:["دووشەممە","سێشەممە","چوارشەممە","پێنجشەممە","هەینی","شەممە","یەکشەممە"],off:"ڕۆژی ناکاری",add:"زیادکردنی شیفت",remove:"لابردن",kind:"جۆری شیفت",start:"کاتی دەستپێک",end:"کاتی کۆتایی",same:"هەمان ڕۆژ",next:"ڕۆژی دواتر",endDay:"ڕۆژی کۆتایی",break:"خولەکی پشوو (بەتاڵ = دیارینەکراو)",session:"دانیشتنی کار",addSession:"زیادکردنی دانیشتنی کار",none:"هیچ کاتێک تۆمار نەکراوە",checkIn:"بەروار و کاتی هاتن",checkOut:"بەروار و کاتی ڕۆیشتن",offset:"جیاوازی کات لە UTC (وەک +03:00)",zone:"ناوچەی کاتی دیاریکراو",sessionHelp:"بەروار و کاتی ڕاستەقینە و جیاوازی کات بۆ هەر دانیشتنێک بنووسە. بۆ کاری شەوانەی پەسەندکراو بەرواری ڕۆژی دواتر بەکاربهێنە.",week:"کاتی کاری هەر ڕۆژێک بە جیاوازی دیاری بکە. ڕۆژانی بێ شیفت ناکارین. تەنها بە پێی سیاسەتی پەسەندکراو شیفتی دابەشکراو یان شەوانە زیاد بکە."},
 AR:{days:["الاثنين","الثلاثاء","الأربعاء","الخميس","الجمعة","السبت","الأحد"],off:"يوم غير عمل",add:"إضافة دوام",remove:"إزالة",kind:"نوع الدوام",start:"وقت البداية",end:"وقت النهاية",same:"نفس اليوم",next:"اليوم التالي",endDay:"يوم النهاية",break:"دقائق الاستراحة (فارغ = غير محدد)",session:"جلسة عمل",addSession:"إضافة جلسة",none:"لا توجد جلسات مسجلة",checkIn:"تاريخ ووقت الدخول",checkOut:"تاريخ ووقت الخروج",offset:"الإزاحة عن UTC (مثل +03:00)",zone:"المنطقة الزمنية المعينة",sessionHelp:"أدخل التاريخ والوقت والإزاحة الفعلية لكل جلسة. استخدم تاريخ اليوم التالي للعمل الليلي المعتمد.",week:"حدد ساعات العمل لكل يوم على حدة. الأيام دون دوام أيام غير عاملة. أضف الدوام المجزأ أو الليلي فقط عندما تسمح السياسة المعتمدة بذلك."}
};
const control="mt-1 block w-full min-w-0 rounded border border-slate-300 bg-white p-2 text-sm";
const button="rounded border px-3 py-2 text-xs";
export function WeeklyScheduleEditor({language,value,onChange,types,allowSplit,allowOvernight}:{language:AttendanceLanguage;value:WeekdayDraft[];onChange:(v:WeekdayDraft[])=>void;types:Choice[];allowSplit:boolean;allowOvernight:boolean}){
 const t=text[language];
 const change=(day:number,shifts:ShiftDraft[])=>onChange(value.map(d=>d.weekday===day?{...d,shifts}:d));
 return <div className="min-w-0 space-y-2"><p className="text-xs text-slate-600">{t.week}</p>{value.map(d=><fieldset key={d.weekday} className="min-w-0 rounded border p-3"><legend className="px-1 font-semibold">{t.days[d.weekday-1]}</legend>
 {!d.shifts.length&&<p className="text-xs text-slate-600">{t.off}</p>}
 {d.shifts.map((s,i)=>{
 const update=(patch:Partial<ShiftDraft>)=>change(d.weekday,d.shifts.map((v,j)=>j===i?{...v,...patch}:v));
 return <div key={i} className="my-2 grid min-w-0 gap-2 border-b pb-2 sm:grid-cols-2">
 <label>{t.kind}<select required className={control} value={s.shift_type} onChange={e=>update({shift_type:e.target.value})}><option value="">—</option>{types.map(x=><option key={x.value} value={x.value}>{(language==="KU"?x.label_ku:language==="AR"?x.label_ar:x.label_en)??x.label??x.value}</option>)}</select></label>
 <label>{t.start}<input required type="time" className={control} value={s.start_time} onChange={e=>update({start_time:e.target.value})}/></label>
 <label>{t.end}<input required type="time" className={control} value={s.end_time} onChange={e=>update({end_time:e.target.value})}/></label>
 <label>{t.endDay}<select className={control} value={s.end_day_offset} onChange={e=>update({end_day_offset:e.target.value==="1"?1:0})}><option value={0}>{t.same}</option>{(allowOvernight||s.end_day_offset===1)&&<option value={1} disabled={!allowOvernight}>{t.next}</option>}</select></label>
 <label>{t.break}<input type="number" inputMode="numeric" min="0" step="1" className={control} value={s.break_minutes} onChange={e=>update({break_minutes:e.target.value})}/></label>
 <button type="button" className={button+" self-end"} onClick={()=>change(d.weekday,d.shifts.filter((_,j)=>j!==i))}>{t.remove} {i+1}</button>
 </div>;})}
 <button type="button" className={button+" mt-2 disabled:opacity-50"} disabled={!types.length||(!allowSplit&&d.shifts.length>0)} onClick={()=>change(d.weekday,[...d.shifts,blankShift()])}>{t.add}</button>
 </fieldset>)}</div>;
}
export function AttendanceSessionsEditor({language,value,onChange,date,zone,requirement,allowSplit}:{language:AttendanceLanguage;value:SessionDraft[];onChange:(v:SessionDraft[])=>void;date:string;zone?:string;requirement?:string;allowSplit:boolean}){
 const t=text[language];
 return <div className="min-w-0 space-y-2"><p className="text-xs text-slate-600">{t.sessionHelp}</p>{zone&&<p className="text-xs">{t.zone}: <bdi>{zone}</bdi></p>}
 {!value.length&&<p className="text-xs">{t.none}</p>}{value.map((s,i)=>{
 const update=(patch:Partial<SessionDraft>)=>onChange(value.map((x,j)=>i===j?{...x,...patch}:x));
 return <fieldset key={i} className="grid min-w-0 gap-2 rounded border p-3 sm:grid-cols-2"><legend>{t.session} {i+1}</legend>
 <label>{t.checkIn}<input required type="datetime-local" step="any" className={control} value={s.checkIn} onChange={e=>update({checkIn:e.target.value,...(zone?{inOffset:uniqueWallOffset(e.target.value,zone)}:{})})}/></label>
 <label>{t.offset}<input required dir="ltr" className={control} maxLength={6} placeholder="+03:00" value={s.inOffset} onChange={e=>update({inOffset:e.target.value})}/></label>
 <label>{t.checkOut}<input required type="datetime-local" step="any" className={control} value={s.checkOut} onChange={e=>update({checkOut:e.target.value,...(zone?{outOffset:uniqueWallOffset(e.target.value,zone)}:{})})}/></label>
 <label>{t.offset}<input required dir="ltr" className={control} maxLength={6} placeholder="+03:00" value={s.outOffset} onChange={e=>update({outOffset:e.target.value})}/></label>
 <button type="button" className={button} onClick={()=>onChange(value.filter((_,j)=>j!==i))}>{t.remove}</button></fieldset>;})}
 <button type="button" className={button+" disabled:opacity-50"} disabled={requirement==="forbidden"||(!allowSplit&&value.length>0)||!date} onClick={()=>onChange([...value,{checkIn:"",checkOut:"",inOffset:"",outOffset:""}])}>{t.addSession}</button></div>;
}
