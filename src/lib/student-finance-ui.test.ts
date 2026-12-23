import { describe, expect, it } from "vitest";
import { studentFinanceAuditText, studentFinanceDirection, studentFinanceError, studentFinanceName, studentFinanceWorkflowLabel } from "./student-finance-ui";
import { encodeRegisterCsv, printRegisterHtml, registerCell, reportRegisters } from "./reporting-workspace";

describe("student and reporting display localization", () => {
  it("renders the known result and filter codes in Sorani and Arabic without changing custom data", () => {
    expect(studentFinanceWorkflowLabel("partial", "KU")).toBe("بەشێکی دراوە");
    expect(studentFinanceWorkflowLabel("parallel", "AR")).toBe("موازٍ");
    expect(studentFinanceWorkflowLabel("bank_transfer", "AR")).toBe("تحويل مصرفي");
    expect(studentFinanceWorkflowLabel("custom_historical_value", "KU")).toBe("custom_historical_value");
    expect(studentFinanceDirection("KU")).toBe("rtl");
    expect(studentFinanceDirection("AR")).toBe("rtl");
    expect(studentFinanceDirection("EN")).toBe("ltr");
  });

  it("uses a stored translation only and preserves audit descriptions that aren't fixed system text", () => {
    expect(studentFinanceName("Student A", "خوێندکار", "طالب", "KU")).toBe("خوێندکار");
    expect(studentFinanceName("Original name", "   ", "", "KU")).toBe("Original name");
    expect(studentFinanceAuditText("STUDENT_CREATED", "Student record created", "AR")).toBe("تسجيل طالب");
    expect(studentFinanceAuditText("STUDENT_UPDATED", "Original institution note", "AR")).toContain("Original institution note");
  });

  it("renders actionable translated validation and suppresses raw payloads on unknown non-English errors", () => {
    expect(studentFinanceError(new Error("That student number is already registered."), "KU", "fallback")).toBe("ئەم ژمارەی خوێندکارە پێشتر تۆمار کراوە.");
    expect(studentFinanceError(new Error("Permission denied."), "AR", "fallback")).toBe("ليس لديك صلاحية لتنفيذ هذا الإجراء.");
    expect(studentFinanceError(new Error("Unknown transport directive"), "AR", "تعذّر الطلب")).toBe("تعذّر الطلب");
  });

  it("uses the same localized status in the report UI, CSV and printable HTML and keeps precise amounts", () => {
    const register = reportRegisters.find(({ n }) => n === 7)!;
    const row = { status: "posted", description: "posted", debit: "900719925474099.01" };
    expect(registerCell(row, "status", "KU")).toBe("گوازراوەتەوە بۆ دەفتەر");
    expect(registerCell(row, "status", "AR")).toBe("مرحل");
    expect(registerCell(row, "description", "KU")).toBe("posted");
    expect(registerCell(row, "debit", "AR")).toBe("900719925474099.01");
    expect(encodeRegisterCsv(register, [row], "AR")).toContain('"مرحل"');
    expect(printRegisterHtml(register, [row], {}, "KU")).toContain("گوازراوەتەوە بۆ دەفتەر");
  });
});
