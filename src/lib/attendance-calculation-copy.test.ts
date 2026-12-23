import { describe, expect, it } from "vitest";
import { attendanceCalculationReason } from "./attendance-calculation-copy";

describe("Attendance calculation reason copy", () => {
  it("localizes an explicit reason code without rewriting historical evidence", () => {
    const audit = "Full-day absence conditions are not configured.";
    expect(attendanceCalculationReason("KU", "full_day_rule_unconfigured", audit)).toBe("مەرجەکانی غیابی ڕۆژێکی تەواو ڕێکنەخراون.");
    expect(attendanceCalculationReason("AR", "full_day_rule_unconfigured", audit)).toBe("لم تُضبط شروط الغياب ليوم كامل.");
    expect(attendanceCalculationReason("EN", "full_day_rule_unconfigured", audit)).toBe(audit);
  });
  it("localizes supported legacy evidence and uses review copy rather than raw English for unknown reasons", () => {
    expect(attendanceCalculationReason("AR", null, "Schedule assignment is ambiguous.")).toContain("الأولوية");
    expect(attendanceCalculationReason("KU", null, "Legacy unknown reason")).toContain("پێداچوونەوە");
  });
});
