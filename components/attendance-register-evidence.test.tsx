import {describe,expect,it} from "vitest";
import {renderToStaticMarkup} from "react-dom/server";
import AttendancePayrollHandoffPanel from "./attendance-payroll-handoff-panel";
import {biometricNotice,type BiometricNotice} from "@/src/lib/attendance-biometric-copy";
describe("Attendance register presentation evidence",()=>{
  it("does not announce that eligible periods or export batches are missing while loading",()=>{
    const html=renderToStaticMarkup(<AttendancePayrollHandoffPanel language="EN" permissions={["attendance.view","hr.view","attendance.export_financial_impacts"]}/>);
    expect(html).toContain('role="status"');
    expect(html).not.toContain("No latest approved period summaries are ready for export.");
    expect(html).not.toContain("No export batches.");
  });
  it.each(["KU","AR"] as const)("localizes all nine biometric successful-operation messages in %s",language=>{
    const keys:BiometricNotice[]=["deviceSubmitted","deviceApproved","deviceRejected","mappingSubmitted","mappingApproved","mappingRejected","batchImported","eventAccepted","eventRejected"];
    for(const key of keys){
      const message=biometricNotice(language,key);
      expect(message).toMatch(/\p{Script=Arabic}/u);
      expect(message).not.toMatch(/[a-zA-Z]/);
    }
  });
});
