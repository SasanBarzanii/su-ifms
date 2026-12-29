import { describe, expect, it, vi } from "vitest";
import { attendanceTimestamp } from "./attendance-display";

describe("Attendance timestamp display", () => {
  it("uses an unambiguous UTC timestamp, not English fallback, when Sorani is unsupported", () => {
    const spy = vi.spyOn(Intl.DateTimeFormat, "supportedLocalesOf").mockReturnValue([]);
    try {
      expect(attendanceTimestamp("2026-12-23T00:05:00+03:00", "KU")).toBe("2026-12-22T21:05:00.000Z");
    } finally { spy.mockRestore(); }
  });
  it("renders missing or invalid instants safely", () => {
    expect(attendanceTimestamp("not an instant", "KU")).toBe("—");
    expect(attendanceTimestamp("not an instant", "AR")).toBe("—");
  });
  it.each(["EN", "AR"])("gives equivalent displays for the same instant in %s", language => {
    expect(attendanceTimestamp("2026-12-23T00:05:00+03:00", language)).toBe(
      attendanceTimestamp("2026-12-22T21:05:00Z", language)
    );
  });
});
