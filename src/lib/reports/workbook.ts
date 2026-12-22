import JSZip from "jszip";
import { monetaryReportColumns,registerCell,reportFields,tReport,type Register } from "@/src/lib/reporting-workspace";

const escapeXml=(s:string)=>s.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g,"")
  .replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&apos;"}[c]!));

export async function writeReportWorkbook(report:Register,rows:Record<string,unknown>[],language:string,scope:Record<string,string>) {
 const zip=new JSZip();
 const declaration='<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
 const base="http://schemas.openxmlformats.org/";
 const sheetNS=base+"spreadsheetml/2006/main";
 const relNS=base+"package/2006/relationships";
 const office=base+"officeDocument/2006/relationships";
 const inline=(text:string)=>`<c t="inlineStr"><is><t xml:space="preserve">${escapeXml(text)}</t></is></c>`;
 const line=(cells:string[])=>`<row>${cells.join("")}</row>`;
 // Numbers above Excel's fidelity bound stay exact strings. Text is never a formula.
 const workbookCell=(column:string,text:string)=>
   monetaryReportColumns.has(column)&&/^-?\d+(?:\.\d+)?$/.test(text)&&text.replace(/[-.]/g,"").replace(/^0+/,"").length<=15
   ?`<c t="n"><v>${text}</v></c>`:inline(text);
 const title=tReport(report.name,language);
 const scopeText=Object.entries(scope).filter(([key])=>key!=="org_unit_id").map(([key,value])=>`${tReport(reportFields[key],language)}: ${value}`).join(" · ");
 const caveat=report.note?tReport(report.note,language):tReport(["Operational register, not a certified statement.","تۆماری کارگێڕییە، نەک بڕوانامەی دارایی.","سجل تشغيلي وليس قائمة مالية معتمدة."],language);
 const rowsXml=[
  line([inline("SU-IFMS · "+title)]),line([inline(scopeText)]),line([inline(caveat)]),
  line(report.columns.map(c=>inline(tReport(reportFields[c],language)))),
  ...rows.map(row=>line(report.columns.map(c=>workbookCell(c,registerCell(row,c,language))))),
 ].join("");
 zip.file("[Content_Types].xml",`${declaration}<Types xmlns="${base}package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>`);
 zip.file("_rels/.rels",`${declaration}<Relationships xmlns="${relNS}"><Relationship Id="rId1" Type="${office}/officeDocument" Target="xl/workbook.xml"/></Relationships>`);
 zip.file("xl/workbook.xml",`${declaration}<workbook xmlns="${sheetNS}" xmlns:r="${office}"><sheets><sheet name="SU-IFMS" sheetId="1" r:id="rId1"/></sheets></workbook>`);
 zip.file("xl/_rels/workbook.xml.rels",`${declaration}<Relationships xmlns="${relNS}"><Relationship Id="rId1" Type="${office}/worksheet" Target="worksheets/sheet1.xml"/></Relationships>`);
 zip.file("xl/worksheets/sheet1.xml",`${declaration}<worksheet xmlns="${sheetNS}"><sheetViews><sheetView workbookViewId="0" rightToLeft="${language==="KU"||language==="AR"?1:0}"><pane ySplit="4" topLeftCell="A5" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><sheetData>${rowsXml}</sheetData></worksheet>`);
 return zip.generateAsync({type:"uint8array",compression:"DEFLATE"});
}
