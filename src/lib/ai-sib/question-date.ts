import { isIsoDate } from "@/src/lib/journal-entry-validation";

// Gregorian calendar vocabulary, not institutional policy. Never use Date.parse
// or guess a locale's numeric order; ambiguous/partial dates require clarification.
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
const normalize=(value:string)=>value.normalize("NFKC")
 .replace(/[٠-٩]/g,c=>String(c.charCodeAt(0)-0x660))
 .replace(/[۰-۹]/g,c=>String(c.charCodeAt(0)-0x6f0))
 .replace(/[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]/g,"")
 .replace(/[\u064b-\u0652\u0640]/g,"")
 .replace(/[\u2010\u2011\u2212]/g,"-")
 .replace(/\s+/g," ").toLocaleLowerCase("en");
const monthIndex=new Map<string,number>(monthNames.flatMap((names,i)=>names.map(n=>[normalize(n),i+1] as const)));
const monthPattern=[...monthIndex.keys()].sort((a,b)=>b.length-a.length).join("|");
const start="(?<![\\p{L}\\p{N}_/-])",end="(?![\\p{L}\\p{N}_/-])";
const month="("+monthPattern+")(?:ی)?(?![\\p{L}\\p{N}])\\.?";
const day="(\\d{1,2})(?:st|nd|rd|th|ی|ى)?";
const gap="(?:\\s*[,،]\\s*|\\s+)";
const connector="(?:\\s+(?:of|من(?: شهر)?)\\s+|\\s+)";
type MatchSpan={start:number;end:number};
export class AmbiguousQuestionDateError extends Error {
 constructor(){super("ambiguous_date");this.name="AmbiguousQuestionDateError";}
}

export function explicitQuestionDates(question:string):{dates:string[];invalid:boolean}{
 const text=normalize(question),dates=new Set<string>(),spans:MatchSpan[]=[];let invalid=false;
 const add=(year:string,month:string|number,day:string)=>{
  const date=year+"-"+String(month).padStart(2,"0")+"-"+day.padStart(2,"0");
  if(isIsoDate(date))dates.add(date);else invalid=true;
 };
 const cover=(m:RegExpMatchArray)=>spans.push({start:m.index!,end:m.index!+m[0].length});
 const overlaps=(m:RegExpMatchArray)=>spans.some(s=>m.index!<s.end&&m.index!+m[0].length>s.start);
 // Capture the full token, including mixed separators: malformed numeric dates
 // must be rejected rather than ignored and silently interpreted as today's date.
 for(const m of text.matchAll(new RegExp(start+"(\\d{4})\\s*([./-])\\s*(\\d{1,2})\\s*([./-])\\s*(\\d{1,2})"+end,"gu"))){
  cover(m);if(m[2]!==m[4])invalid=true;else add(m[1],m[3],m[5]);
 }
 for(const m of text.matchAll(new RegExp(start+"(\\d{1,2})\\s*([./-])\\s*(\\d{1,2})\\s*([./-])\\s*(\\d{4})"+end,"gu"))){
  if(overlaps(m))continue;
  cover(m);const a=Number(m[1]),b=Number(m[3]);
  if(m[2]!==m[4])invalid=true;
  else if(a>12&&b<=12)add(m[5],b,m[1]);
  else if(b>12&&a<=12)add(m[5],a,m[3]);
  else if(a===b&&a<=12)add(m[5],a,m[3]);
  else invalid=true;
 }
 const named=[
  {pattern:start+month+gap+day+gap+"(\\d{4})"+end,order:[3,1,2]},
  {pattern:start+day+connector+month+gap+"(\\d{4})"+end,order:[3,2,1]},
  {pattern:start+"(\\d{4})"+gap+month+"\\s+"+day+end,order:[1,2,3]},
 ];
 for(const {pattern,order:[y,m,d]} of named){
  for(const match of text.matchAll(new RegExp(pattern,"gu"))){
   if(overlaps(match))continue;
   cover(match);add(match[y],monthIndex.get(match[m])!,match[d]);
  }
 }
 // Check the entire question for additional unresolved date-looking fragments.
 // In particular, a day range or an abbreviated/missing year cannot resolve to
 // one policy date even if its right endpoint contains a valid complete date.
 if(new RegExp(start+day+"\\s*(?:[-–—]|to|through|تا|هەتا|إلى|الى)\\s*"+day+connector+month,"u").test(text)
   ||new RegExp(start+month+"\\s+"+day+"\\s*(?:[-–—]|to|through)\\s*"+day,"u").test(text))invalid=true;
 // A complete endpoint followed or preceded by a shortened endpoint is
 // still a range, not a single effective date. Check at the span boundaries
 // so the rule works with every supported full-date notation.
 const rangeSeparator="(?:[-–—]|\\b(?:to|through|until|and)\\b|تا|هەتا|إلى|الى|حتى|و)";
 const shortEndpoint="(?:\\d{1,4}(?:\\s*[./-]\\s*\\d{1,4})?|"+day+")(?![\\p{L}\\p{N}_/-])";
 const beforeRange=new RegExp(start+shortEndpoint+"\\s*"+rangeSeparator+"\\s*$","u");
 const afterRange=new RegExp("^\\s*"+rangeSeparator+"\\s*"+shortEndpoint,"u");
 for(const span of spans){
  if(beforeRange.test(text.slice(0,span.start))||afterRange.test(text.slice(span.end)))invalid=true;
 }
 const partial=[
  start+"\\d{1,4}\\s*[./-]\\s*\\d{1,2}\\s*[./-]\\s*\\d{1,4}\\s*-\\s*\\d{1,4}"+end,
  start+"\\d{1,4}\\s*[./-]\\s*\\d{1,2}\\s*[./-]\\s*\\d{1,4}"+end,
  start+month+"\\s+(?:\\d{4}|"+day+")"+end,
  start+"(?:\\d{4}|"+day+")"+connector+month,
  start+month+"\\s*[,،]?\\s*\\d{4}"+end,
  start+"(?:on|as of|effective on|dated|date)\\s+\\d{1,4}\\s*[./-]\\s*\\d{1,4}"+end,
  start+"\\d{4}\\s*[./-]\\s*\\d{1,2}"+end,
  start+"\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}t\\d",
 ];
 for(const pattern of partial)for(const m of text.matchAll(new RegExp(pattern,"gu")))if(!overlaps(m))invalid=true;
 // Relative dates and incomplete calendar periods are not a single explicit
 // Gregorian date. Do not substitute today's policy for a historical request.
 const relative=/(?:\b(?:yesterday|tomorrow|last\s+(?:week|month|year)|next\s+(?:week|month|year)|\d+\s+days?\s+ago|previous\s+(?:day|week|month|year))\b|(?:^|\s)(?:أمس|امس|غداً|غدا|الشهر الماضي|السنة الماضية|الأسبوع الماضي|مانگی ڕابردوو|ساڵی ڕابردوو|دوێنێ|سبەینێ)(?=\s|[؟.,،!?]|$))/u;
 const yearOnly=/\b(?:in|during|as of|on|from|since)\s+(\d{4})\b/g;
 if(relative.test(text))invalid=true;
 for(const m of text.matchAll(yearOnly))if(!overlaps(m))invalid=true;
 return {dates:[...dates],invalid};
}

/** Only genuinely undated questions use the selected/default date. A clear
 * same-day follow-up can reuse the immediately preceding user's explicit
 * singular date, never an inferred model date or an unrelated older turn. */
export function resolveQuestionDate(question:string,fallback:string,priorQuestions:readonly string[]=[]):string{
 const parsed=explicitQuestionDates(question);
 if(parsed.invalid||parsed.dates.length>1)throw new AmbiguousQuestionDateError();
 if(parsed.dates.length===1)return parsed.dates[0];
 if(/(?:\b(?:same|that)\s+(?:calendar\s+)?(?:date|day)\b|\b(?:previously mentioned|previously specified)\s+date\b|هەمان بەروار|ئەو بەروارە|هەمان ڕۆژ|ئەو ڕۆژە|نفس التاريخ|ذلك التاريخ|نفس اليوم|ذلك اليوم)/u.test(normalize(question))){
  const previous=explicitQuestionDates(priorQuestions.at(-1)??"");
  if(previous.invalid||previous.dates.length!==1)throw new AmbiguousQuestionDateError();
  return previous.dates[0];
 }
 return fallback;
}
