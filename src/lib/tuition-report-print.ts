import { brandCopy, PRINT_BRAND_CSS, printBrandMarks } from "@/src/lib/brand";
import { studentFinanceText } from "@/src/lib/student-finance-ui";
import { tuitionReportColumns, tuitionReportLabels, tuitionReportNames, tuitionReportTerm, tuitionReportScope } from "@/src/lib/tuition-report-display";

const escape=(value:unknown)=>String(value??"—").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]??c));
type CurrencyTotal={currency:string;assessed?:string|null;collected?:string|null;outstanding?:string|null};
export function renderTuitionReport(
 report:number,language:string,scope:{start:string|null;end:string|null;year:string|null},
 rows:Record<string,unknown>[],totals:CurrencyTotal[],
){
 const brand=brandCopy(language),labels=tuitionReportLabels(language);
 const title=escape(tuitionReportNames.find(x=>Number(x[0])===report)?.[language==="AR"?2:language==="KU"?3:1]??labels.title);
 const disclosure=studentFinanceText(["Operational register, not a certified financial statement.","تۆماری کارگێڕییە، نەک لیستی دارایی پەسەندکراو.","سجل تشغيلي وليس قائمة مالية معتمدة."],language);
 const columns=[...tuitionReportColumns.map(([label,key])=>[labels[label],key]),...(
  [17,18,23].includes(report)?[[studentFinanceText(["Status / Movement","دۆخ / جووڵە","الحالة / الحركة"],language),"receipt_status"]]:[]),
  ...(report===23?[[studentFinanceText(["Refunded","گەڕێنراوە","المسترد"],language),"refunded_amount"],[studentFinanceText(["Reversed","پێچەوانەکراوە","المعكوس"],language),"reversed_amount"]]:[])];
 return `<!doctype html><html lang="${brand.lang}" dir="${brand.dir}"><meta charset="utf-8"><title>${title} · SU-IFMS</title><style>
 ${PRINT_BRAND_CSS}
 @page{size:A4 landscape;margin:12mm}body{font:12px Arial,sans-serif;color:#172b45;padding:12px}
 header{display:flex;align-items:center;gap:15px;border-bottom:2px solid #d6b45a}
 table{width:100%;border-collapse:collapse}th,td{border-bottom:1px solid #dae0e8;text-align:start;padding:5px}
 thead{display:table-header-group;background:#edf2f7}tr,header{break-inside:avoid}@media print{body{padding:0}}
 </style><body><header>${printBrandMarks(language)}<div><strong>${escape(brand.institution)} · SU-IFMS</strong><h1>${title}</h1></div></header>
 <p>${escape(labels.year)}: <bdi>${escape(scope.year)}</bdi> · ${escape(labels.from)}: <bdi>${escape(scope.start)}</bdi> · ${escape(labels.to)}: <bdi>${escape(scope.end)}</bdi></p>
 <p>${escape(disclosure)} · ${rows.length} ${escape(labels.rows)} · ${escape(labels.currencies)}</p>
 <p>${escape(tuitionReportScope(report,language))}</p>
 ${totals.map(t=>`<p><bdi>${escape(t.currency)}</bdi>${(["assessed","collected","outstanding"] as const).map(k=>t[k]==null?"":` · ${escape(labels[k])}: <bdi>${escape(t[k])}</bdi>`).join("")}</p>`).join("")}
 <table><thead><tr>${columns.map(([label])=>`<th scope="col">${escape(label)}</th>`).join("")}</tr></thead>
 <tbody>${rows.map(row=>`<tr>${columns.map(([,key])=>`<td><bdi>${escape(key==="study_mode"||key==="receipt_status"?tuitionReportTerm(row[key],language):row[key])}</bdi></td>`).join("")}</tr>`).join("")}</tbody></table></body></html>`;
}
