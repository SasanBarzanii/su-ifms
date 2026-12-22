import { describe,expect,it } from "vitest";
import JSZip from "jszip";
import { REPORT_CATALOG } from "./catalog";
import { writeReportWorkbook } from "./workbook";
import { mayExportRegister,mayReadRegister,readRegisterQuery,reportRegisters } from "@/src/lib/reporting-workspace";

describe("recovered report catalogue and acceptance exports",()=>{
 it("preserves all approved catalogue IDs without numbering drift",()=>{
   expect(REPORT_CATALOG.map(x=>x.number)).toEqual(Array.from({length:63},(_,i)=>i+1));
   expect(new Set(REPORT_CATALOG.map(x=>x.id)).size).toBe(63);
   expect(REPORT_CATALOG.every(x=>Object.values(x.title).length===3&&Object.values(x.title).every(Boolean))).toBe(true);
   expect(reportRegisters).toHaveLength(55);
   expect(new Set(reportRegisters.map(r=>r.n)).size).toBe(55);
   expect(REPORT_CATALOG.filter(x=>!reportRegisters.some(r=>r.n===x.number)&&![16,17,19].includes(x.number)).map(x=>x.number)).toEqual([2,3,60,62,63]);
 });
 it("requires a scoped payroll unit and separately checks payroll export capability",()=>{
   const r=reportRegisters.find(x=>x.n===38)!;
   const perms=["reports.view","reports.view_payroll","reports.export_payroll","payroll.view"];
   expect(mayReadRegister(r,perms)).toBe(true);
   expect(mayExportRegister(r,perms)).toBe(false);
   expect(mayExportRegister(r,[...perms,"payroll.export"])).toBe(true);
   const base="https://example.invalid/r?report=38&start_date=2026-01-01&end_date=2026-01-02";
   expect(readRegisterQuery(base)).toBeNull();
   expect(readRegisterQuery(base+"&unit=10000000-0000-4000-8000-000000000001&format=xlsx")?.filters)
     .toEqual({start_date:"2026-01-01",end_date:"2026-01-02",org_unit_id:"10000000-0000-4000-8000-000000000001"});
 });
 it("stores formula-looking text safely and high-precision decimals exactly in a real XLSX worksheet",async()=>{
   const r=reportRegisters.find(x=>x.n===4)!;
   const bytes=await writeReportWorkbook(r,[{account_code:"007",account_name_ku:"=1+2",debit:"900719925474099.01",credit:"10.04"}],"KU",{start_date:"2026-01-01",end_date:"2026-01-02"});
   const archive=await JSZip.loadAsync(bytes);
   const worksheet=await archive.file("xl/worksheets/sheet1.xml")!.async("string");
   expect(worksheet).toContain('rightToLeft="1"');
   expect(worksheet).toContain('<t xml:space="preserve">=1+2</t>');
   expect(worksheet).toContain('<t xml:space="preserve">900719925474099.01</t>');
   expect(worksheet).toContain('<v>10.04</v>');
   expect(worksheet).not.toContain("<f>");
 });
});
