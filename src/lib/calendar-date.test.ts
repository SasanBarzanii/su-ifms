import { describe, expect, it } from "vitest";
import { localCalendarDate, utcCalendarDate } from "./calendar-date";

describe("date input boundary", () => {
  it("uses UTC for factual date boundaries independent of client zone", () => {
    expect(utcCalendarDate(new Date("2027-01-01T00:30:00+03:00"))).toBe("2026-12-31");
    expect(utcCalendarDate(new Date("2027-01-01T03:00:00+03:00"))).toBe("2027-01-01");
  });
  it("keeps a selected local calendar date independent of ISO serialization", () => {
    expect(localCalendarDate(new Date(2027, 0, 1, 0, 30))).toBe("2027-01-01");
  });
});
