import { describe,expect,it } from "vitest";
import { boundedReportDates, encodeRegisterCsv, mayExportRegister, mayReadRegister, readRegisterQuery, printRegisterHtml, registerCell, reportFields, reportRegisters, tReport } from "./reporting-workspace";
import { modulePermissions } from "./module-permissions";
import { workspaceModuleLabels } from "./workspace-navigation";

describe("authorized financial registers",()=>{
 it("has complete shell labels for every permissions-backed module and all displayed columns",()=>{
   expect(Object.keys(workspaceModuleLabels).sort()).toEqual(Object.keys(modulePermissions).sort());
   for(const report of reportRegisters){
     expect(new Set(report.columns).size).toBe(report.columns.length);
     for(const column of report.columns)for(const language of ["EN","KU","AR"]){
       expect(tReport(reportFields[column],language)).toBeTruthy();
     }
   }
 });
 it("requires both reporting and source-level capabilities, including extra audit source scopes",()=>{
   const report=reportRegisters.find(x=>x.n===52)!;
   expect(mayReadRegister(report,["reports.view","reports.view_audit","audit.view"])).toBe(false);
   expect(mayReadRegister(report,["reports.view","reports.view_audit","audit.view","accounting.view"])).toBe(true);
   expect(mayExportRegister(report,["reports.view","reports.view_audit","audit.view","accounting.view"])).toBe(false);
 });
 it("does not give confidential operational exports to regular accounting report exporters",()=>{
   const report=reportRegisters.find(x=>x.n===13)!;
   const read=["reports.view","reports.view_accounting","accounting.view"];
   expect(mayExportRegister(report,[...read,"reports.export_accounting"])).toBe(false);
   expect(mayExportRegister(report,[...read,"reports.export_operational"])).toBe(true);
 });
 it("requires real, bounded dates and rejects unknown reports or output formats",()=>{
   expect(boundedReportDates("2024-02-30","2024-03-01")).toBeNull();
   expect(boundedReportDates("2024-01-01","2025-01-10")).toBeNull();
   expect(readRegisterQuery("https://example.invalid/?report=4&start_date=2025-01-01&end_date=2025-12-31")?.page).toBe(1);
   expect(readRegisterQuery("https://example.invalid/?report=4&format=exe&start_date=2025-01-01&end_date=2025-12-31")).toBeNull();
   expect(readRegisterQuery("https://example.invalid/?report=33&year=2025")?.filters).toEqual({financial_year:"2025"});
 });
 it("preserves explicit supplier report date bases in filters and localized exports",()=>{
   const url="https://example.invalid/?report=26&start_date=2025-01-01&end_date=2025-02-28";
   expect(readRegisterQuery(url)?.filters.date_basis).toBe("accounting");
   expect(readRegisterQuery(url+"&date_basis=confirmation")?.filters.date_basis).toBe("confirmation");
   expect(readRegisterQuery(url+"&date_basis=unknown")).toBeNull();
   expect(readRegisterQuery(url.replace("report=26","report=29")+"&date_basis=confirmation")).toBeNull();
   const report=reportRegisters.find(x=>x.n===26)!;
   const row={date_basis:"accounting",transaction_date:"2025-01-31",confirmation_date:"2025-02-01",journal_amount:"-20.005"};
   const csv=encodeRegisterCsv(report,[row],"EN");
   expect(csv).toContain('"Accounting date"');
   expect(csv).toContain('"2025-02-01"');
   expect(csv).toContain('"-20.005"');
   expect(printRegisterHtml(report,[row],{date_basis:"accounting"},"AR")).toContain("التاريخ المحاسبي");
 });
 it("preserves authorized date, year and approved-version metadata even when the register is empty",()=>{
   const statement=reportRegisters.find(x=>x.columns.includes("statement_version"))!;
   const csv=encodeRegisterCsv(statement,[],"EN",{start_date:"2026-12-01",end_date:"2026-12-23",statement_version:"2",org_unit_id:"internal-id"});
   expect(csv).toContain('"2026-12-01","2026-12-23","2"');
   expect(csv).toContain('"Approved version"');
   expect(csv).not.toContain("internal-id");
   const budget=reportRegisters.find(x=>x.domain==="budget")!;
   expect(encodeRegisterCsv(budget,[],"EN",{financial_year:"2026"})).toContain('"2026"');
   const settlement=reportRegisters.find(x=>x.n===26)!;
   expect(encodeRegisterCsv(settlement,[],"AR",{date_basis:"accounting"})).toContain('"التاريخ المحاسبي"');
 });
 it("escapes report data for localized, branded printable HTML",()=>{
   const report=reportRegisters.find(x=>x.n===4)!;
   const page=printRegisterHtml(report,[{account_name:"<bad>"}],{start_date:"2025-01-01"},"AR");
   expect(page).toContain('dir="rtl"');
   expect(page).toContain("/brand/soran-university.png");
   expect(page).toContain("&lt;bad&gt;");
   expect(page).not.toContain("<bad>");
 });
 it("keeps mixed-direction identifiers and exact amounts separate in RTL print",()=>{
   const report=reportRegisters.find(x=>x.n===4)!;
   for(const language of ["KU","AR"]){
     const html=printRegisterHtml(report,[{account_code:"DEMO-01/2026",account_name:"هەژمار",debit:"1100.08"}],{},language);
     expect(html).toContain('<bdi>DEMO-01/2026</bdi>');
     expect(html).toContain('<bdi>1100.08</bdi>');
     expect(html).toContain("/brand/saen.png");
   }
 });
 it("displays closed and open budget allocation evidence in every language instead of blank cells",()=>{
   for(const [language,open,closed] of [["EN","Open","Closed"],["KU","کراوە","داخراو"],["AR","مفتوح","مغلق"]]){
     expect(registerCell({closed:false},"closed",language)).toBe(open);
     expect(registerCell({closed:true},"closed",language)).toBe(closed);
     expect(registerCell({},"closed",language)).toBe("");
     const report=reportRegisters.find(x=>x.domain==="budget"&&x.columns.includes("closed"))!;
     expect(encodeRegisterCsv(report,[{closed:false},{closed:true}],language)).toContain('"'+closed+'"');
     expect(printRegisterHtml(report,[{closed:false},{closed:true}],{},language)).toContain('<bdi>'+open+'</bdi>');
   }
 });
 it("exports exact decimal text and neutralizes formula-style text",()=>{
   const report=reportRegisters.find(x=>x.n===4)!;
   const csv=encodeRegisterCsv(report,[{account_code:"012",account_name:"  =invalid()",account_name_ku:"هەژمار",debit:"900719925474099.01",net_movement:"-0.01"}],"EN");
   expect(csv).toContain('"\'  =invalid()"');
   expect(csv).toContain('"900719925474099.01"');
   expect(csv).toContain('"-0.01"');
   expect(encodeRegisterCsv(report,[{account_name:"Name",account_name_ku:"هەژمار"}],"KU")).toContain('"هەژمار"');
 });
});
