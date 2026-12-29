import { isIsoDate } from "@/src/lib/journal-entry-validation";

// Calendar vocabulary, not institutional policy. Dates are normalized without
// Date.parse, timezone conversion or guessing ambiguous numeric conventions.
const monthNames=[
 ["january","jan","يناير","كانون الثاني","کانوونی دووەم","کانونی دووەم"],
 ["february","feb","فبراير","شباط","شوبات"],
 ["march","mar","مارس","آذار","اذار","ئادار"],
 ["april","apr","أبريل","ابريل","نيسان","نیسان"],
 ["may","مايو","أيار","ايار","ئایار"],
 ["june","jun","يونيو","حزيران","حوزەیران"],
 ["july","jul","يوليو","تموز","تەممووز"],
 ["august","aug","أغسطس","اغسطس","آب","اب","ئاب"],
 ["september","sept","sep","سبتمبر","أيلول","ايلول","ئەیلوول"],
 ["october","oct","أكتوبر","اكتوبر","تشرين الأول","تشرين الاول","تشرینی یەکەم"],
 ["november","nov","نوفمبر","تشرين الثاني","تشرینی دووەم"],
 ["december","dec","ديسمبر","كانون الأول","كانون الاول","کانوونی یەکەم","کانونی یەکەم"]
] as const;
const monthIndex=new Map<string,number>(monthNames.flatMap((names,i)=>names.map(n=>[n,i+1] as const)));
const monthPattern=[...monthIndex.keys()].sort((a,b)=>b.length-a.length).join("|");
const normalize=(value:string)=>value.normalize("NFKC").replace(/[٠-٩]/g,c=>String(c.charCodeAt(0)-0x660)).replace(/[۰-۹]/g,c=>String(c.charCodeAt(0)-0x6f0)).replace(/\s+/g," ").toLocaleLowerCase("en");

export function explicitQuestionDates(question:string):{dates:string[];invalid:boolean}{
 const text=normalize(question),dates=new Set<string>();let invalid=false;
 const add=(year:string,month:string|number,day:string)=>{
  const date=year+"-"+String(month).padStart(2,"0")+"-"+day.padStart(2,"0");
  if(isIsoDate(date))dates.add(date);else invalid=true;
 };
 for(const m of text.matchAll(/\b(\d{4})[-/](\d{1,2})[-/](\d{1,2})\b/g))add(m[1],m[2],m[3]);
 const monthFirst=new RegExp("(?<![\\p{L}\\p{N}])("+monthPattern+")\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,|\\s)\\s*(\\d{4})(?!\\d)","giu");
 for(const m of text.matchAll(monthFirst))add(m[3],monthIndex.get(m[1])!,m[2]);
 const dayFirst=new RegExp("(?<![\\p{L}\\p{N}])(\\d{1,2})(?:st|nd|rd|th)?\\s+("+monthPattern+")(?:,|\\s)\\s*(\\d{4})(?!\\d)","giu");
 for(const m of text.matchAll(dayFirst))add(m[3],monthIndex.get(m[2])!,m[1]);
 for(const m of text.matchAll(/\b(\d{1,2})\/(\d{1,2})\/(\d{4})\b/g)){
  const a=Number(m[1]),b=Number(m[2]);
  if(a>12&&b<=12)add(m[3],b,m[1]);
  else if(b>12&&a<=12)add(m[3],a,m[2]);
  else if(a===b&&a<=12)add(m[3],a,m[2]);
  else invalid=true;
 }
 return {dates:[...dates],invalid};
}
