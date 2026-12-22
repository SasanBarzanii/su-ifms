import { isIsoDate } from "@/src/lib/journal-entry-validation";

export type ReportLanguage = "EN" | "KU" | "AR";
export type ReportDomain = "accounting" | "audit" | "budget" | "procurement";
type Localized = readonly [string, string, string];
export const tReport = (value: Localized, language: string) => value[language === "KU" ? 1 : language === "AR" ? 2 : 0];

const accounting = ["account_code","account_name","account_type","debit","credit","net_movement"] as const;
const posted = ["date","journal_number","account_code","account_name","journal_description","debit","credit"] as const;
const budget = ["planned_year","account_code","account_name","planned_amount","posted_expense","provisional_difference"] as const;
const audit = ["created_at","module","action","table_name","record_id","description"] as const;

type Register = {
  n: number; domain: ReportDomain; name: Localized; columns: readonly string[];
  slug: string; source?: readonly string[]; provisional?: boolean;
};

// Each label describes the actual SQL output, not an unverified statutory statement.
export const reportRegisters: readonly Register[] = [
  {n:1, domain:"accounting",slug:"income-expense-movement",name:["Income & expense movements","جوڵەی داهات و خەرجی","حركة الإيرادات والمصروفات"],columns:accounting},
  {n:4, domain:"accounting",slug:"trial-movement",name:["Trial balance movements","جوڵەی ترازوی پشکنین","حركة ميزان المراجعة"],columns:accounting},
  {n:5, domain:"accounting",slug:"posted-journal-lines",name:["Posted journal lines","هێڵە تۆمارکراوەکانی ڕۆژنامە","سطور القيود المرحلة"],columns:posted},
  {n:7, domain:"accounting",slug:"journal-register",name:["Journal register","تۆماری ڕۆژنامە","سجل القيود"],columns:["entry_date","entry_number","description","status","line_count","debit","credit"]},
  {n:10,domain:"accounting",slug:"monthly-ledger",name:["Monthly ledger movements","جوڵەی مانگانەی دەفتەر","حركة دفتر الأستاذ الشهرية"],columns:["period",...accounting]},
  {n:11,domain:"accounting",slug:"annual-ledger",name:["Annual ledger movements","جوڵەی ساڵانەی دەفتەر","حركة دفتر الأستاذ السنوية"],columns:["period",...accounting]},
  {n:13,domain:"accounting",slug:"unposted-journals",name:["Unposted journals","ڕۆژنامە ڕانەگوازراوەکان","القيود غير المرحلة"],columns:["entry_date","entry_number","description","status","line_count"]},
  {n:14,domain:"accounting",slug:"period-register",name:["Accounting period register","تۆماری ماوەکانی ژمێریاری","سجل الفترات المحاسبية"],columns:["period_name","financial_year","start_date","end_date","status","posted_journals","pending_journals"]},
  {n:27,domain:"procurement",slug:"purchase-order-register",name:["Purchase order register","تۆماری فەرمانی کڕین","سجل أوامر الشراء"],columns:["order_date","po_number","supplier_code","supplier_name","status","description"]},
  {n:30,domain:"accounting",slug:"monthly-expenses",name:["Monthly posted expenses","خەرجییە تۆمارکراوەکانی مانگ","المصروفات المرحلة شهرياً"],columns:["period",...accounting]},
  {n:31,domain:"accounting",slug:"annual-expenses",name:["Annual posted expenses","خەرجییە تۆمارکراوەکانی ساڵ","المصروفات المرحلة سنوياً"],columns:["period",...accounting]},
  {n:33,domain:"budget",slug:"planned-expense-comparison",name:["Planned budget vs posted expenses","بودجەی پلانکراو بەرامبەر خەرجیی تۆمارکراو","الموازنة المخططة مقابل المصروفات المرحلة"],columns:budget,source:["accounting.view"],provisional:true},
  {n:50,domain:"audit",slug:"recorded-audit-events",name:["Recorded audit events","ڕووداوە تۆمارکراوەکانی وردبینی","أحداث التدقيق المسجلة"],columns:audit},
  {n:52,domain:"audit",slug:"reversal-journal-activity",name:["Journal reversal activity","جوڵەی پێچەوانەکردنەوەی ڕۆژنامە","نشاط عكس القيود"],columns:[...posted,"journal_status"],source:["accounting.view"]},
  {n:53,domain:"audit",slug:"accounting-period-activity",name:["Recorded accounting period activity","جوڵەی تۆمارکراوی ماوەی ژمێریاری","نشاط الفترات المحاسبية المسجل"],columns:audit},
  {n:54,domain:"audit",slug:"recorded-authorization-history",name:["Recorded authorization history","مێژووی تۆمارکراوی دەسەڵات","سجل الصلاحيات المسجل"],columns:audit},
  {n:56,domain:"accounting",slug:"monthly-income-expense",name:["Monthly income & expense movements","جوڵەی مانگانەی داهات و خەرجی","حركة الإيرادات والمصروفات الشهرية"],columns:["period",...accounting]},
  {n:57,domain:"accounting",slug:"quarterly-income-expense",name:["Quarterly income & expense movements","جوڵەی وەرزی داهات و خەرجی","حركة الإيرادات والمصروفات ربع السنوية"],columns:["period",...accounting]},
  {n:58,domain:"accounting",slug:"annual-income-expense",name:["Annual income & expense movements","جوڵەی ساڵانەی داهات و خەرجی","حركة الإيرادات والمصروفات السنوية"],columns:["period",...accounting]},
];

export const reportFields: Record<string, Localized> = {
 period:["Period","ماوە","الفترة"],account_code:["Account code","کۆدی هەژمار","رمز الحساب"],account_name:["Account name","ناوی هەژمار","اسم الحساب"],
 account_type:["Account type","جۆری هەژمار","نوع الحساب"],debit:["Debit","قەرزدار","مدين"],credit:["Credit","قەرزدەر","دائن"],net_movement:["Net movement","جوڵەی خاوێن","صافي الحركة"],
 date:["Date","بەروار","التاريخ"],journal_number:["Journal number","ژمارەی ڕۆژنامە","رقم القيد"],journal_description:["Journal description","وەسفی ڕۆژنامە","وصف القيد"],
 entry_date:["Entry date","بەرواری تۆمار","تاريخ القيد"],entry_number:["Entry number","ژمارەی تۆمار","رقم القيد"],description:["Description","وەسف","الوصف"],
 status:["Status","دۆخ","الحالة"],journal_status:["Journal status","دۆخی ڕۆژنامە","حالة القيد"],line_count:["Lines","هێڵەکان","السطور"],period_name:["Period name","ناوی ماوە","اسم الفترة"],
 financial_year:["Financial year","ساڵی دارایی","السنة المالية"],start_date:["Start date","بەرواری دەستپێک","تاريخ البداية"],end_date:["End date","بەرواری کۆتایی","تاريخ النهاية"],
 posted_journals:["Posted journals","ڕۆژنامە گوازراوەکان","القيود المرحلة"],pending_journals:["Pending journals","ڕۆژنامە چاوەڕوانەکان","القيود المعلقة"],
 order_date:["Order date","بەرواری فەرمان","تاريخ الأمر"],po_number:["Order number","ژمارەی فەرمان","رقم الأمر"],supplier_code:["Supplier code","کۆدی دابینکەر","رمز المورد"],
 supplier_name:["Supplier","دابینکەر","المورد"],planned_year:["Planned year","ساڵی پلان","السنة المخططة"],planned_amount:["Planned amount","بڕی پلانکراو","المبلغ المخطط"],
 posted_expense:["Posted expense","خەرجیی تۆمارکراو","المصروف المرحل"],provisional_difference:["Provisional difference","جیاوازیی کاتی","الفرق المؤقت"],
 created_at:["Recorded at","کاتی تۆمارکردن","وقت التسجيل"],module:["Module","بەش","الوحدة"],action:["Action","کردار","الإجراء"],
 table_name:["Record type","جۆری تۆمار","نوع السجل"],record_id:["Record reference","ئاماژەی تۆمار","مرجع السجل"],
};

export function mayReadRegister(report: Register, permissions: readonly string[]) {
  return ["reports.view",`reports.view_${report.domain}`,`${report.domain}.view`,...(report.source ?? [])].every(p => permissions.includes(p));
}

export function mayExportRegister(report: Register, permissions: readonly string[]) {
  return mayReadRegister(report,permissions) && permissions.includes(report.n === 13 ? "reports.export_operational" : `reports.export_${report.domain}`) && (report.n!==52 || permissions.includes("reports.export_operational"));
}

export function boundedReportDates(start: string | null, end: string | null) {
  return start && end && isIsoDate(start) && isIsoDate(end) && end >= start &&
    (Date.parse(end) - Date.parse(start)) / 86_400_000 <= 365 ? {start_date:start,end_date:end} : null;
}

export function readRegisterQuery(url: string) {
  const q = new URL(url).searchParams;
  const report = reportRegisters.find(x => String(x.n) === q.get("report"));
  const pageText=q.get("page") ?? "1";
  const format=q.get("format") ?? "view";
  if (!report || !/^[1-9]\d{0,3}$/.test(pageText) || !["view","csv","pdf"].includes(format)) return null;
  const year=q.get("year");
  const filters=report.domain==="budget"
    ? year && /^\d{4}$/.test(year) ? {financial_year:year} : null
    : boundedReportDates(q.get("start_date"),q.get("end_date"));
  return filters?{report,page:Number(pageText),format,filters,language:q.get("lang") ?? "EN"}:null;
}

const monetary = new Set(["debit","credit","net_movement","planned_amount","posted_expense","provisional_difference"]);
export function registerCell(row:Record<string,unknown>, column:string, language:string) {
  const selected = column === "account_name" ? row[language === "KU" ? "account_name_ku" : language === "AR" ? "account_name_ar" : "account_name"] : undefined;
  const value = (typeof selected === "string" && selected.trim()) ? selected : row[column];
  return typeof value === "string" || (typeof value === "number" && Number.isSafeInteger(value)) ? String(value) : "";
}

export function encodeRegisterCsv(report:Register,rows:Record<string,unknown>[],language:string) {
  const quote=(s:string)=>'"'+s.replaceAll('"','""')+'"';
  const headers=report.columns.map(c=>quote(tReport(reportFields[c],language)));
  return "\uFEFF"+[headers.join(","),...rows.map(row=>report.columns.map(column=>{
    const value=registerCell(row,column,language);
    const isExactAmount=monetary.has(column)&&/^-?\d+(\.\d+)?$/.test(value);
    // Operational text must not be executed as a spreadsheet formula on opening.
    return quote(!isExactAmount && (/^[\u0000-\u0020]*[=+\-@]/.test(value)||/^[\t\r\n]/.test(value))?"'"+value:value);
  }).join(","))].join("\r\n")+"\r\n";
}

export const privateReportHeaders={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff"};

const escapeHtml=(value:string)=>value.replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]??c));

export function printRegisterHtml(report:Register,rows:Record<string,unknown>[],filters:Record<string,string>,language:string) {
 const locale=language==="KU"?{lang:"ckb",dir:"rtl"}:language==="AR"?{lang:"ar",dir:"rtl"}:{lang:"en",dir:"ltr"};
 const institution=tReport(["Soran University","زانکۆی سۆران","جامعة سوران"],language);
 const title=escapeHtml(tReport(report.name,language));
 const scope=Object.entries(filters).map(([key,value])=>`<bdi>${escapeHtml(tReport(reportFields[key],language))}: ${escapeHtml(value)}</bdi>`).join(" · ");
 return `<!doctype html><html lang="${locale.lang}" dir="${locale.dir}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
 <title>${title} · SU-IFMS</title><style>
 @page{size:A4 landscape;margin:13mm}body{font:14px Arial,sans-serif;color:#172b45;padding:20px}
 header{display:flex;align-items:center;gap:16px;border-bottom:2px solid #d6b45a}img{width:62px;height:62px;object-fit:contain}
 table{width:100%;border-collapse:collapse}td,th{border-bottom:1px solid #d3dbe6;text-align:start;padding:6px;overflow-wrap:anywhere}
 th{background:#eef2f7}thead{display:table-header-group}tr,header{break-inside:avoid}@media print{body{padding:0}}
 </style></head><body><header><img src="/brand/soran-university.jpg" alt=""><div><strong>${escapeHtml(institution)} · SU-IFMS</strong><h1>${title}</h1></div></header>
 <p>${scope}</p><p>${escapeHtml(tReport(["Operational register, not a certified statement.","تۆماری کارگێڕییە، نەک بڕوانامەی دارایی.","سجل تشغيلي وليس قائمة مالية معتمدة."],language))}</p>
 <table><thead><tr>${report.columns.map(c=>`<th scope="col">${escapeHtml(tReport(reportFields[c],language))}</th>`).join("")}</tr></thead>
 <tbody>${rows.map(row=>`<tr>${report.columns.map(c=>`<td><bdi>${escapeHtml(registerCell(row,c,language))}</bdi></td>`).join("")}</tr>`).join("")}</tbody></table></body></html>`;
}
