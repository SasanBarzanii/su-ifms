export const workspaceLocale = (language: string) => language === "KU" ? "ckb-IQ" : language === "AR" ? "ar-IQ" : "en-GB";

export function workspaceDate(value: string, language: string) {
  const date = new Date(`${value.slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(date.getTime())) return "—";
  // Chromium builds without ICU Sorani data fall back to English. Preserve
  // the exact Gregorian date with an unambiguous ISO fallback instead.
  if (language === "KU" && !Intl.DateTimeFormat.supportedLocalesOf(["ckb-IQ"]).length) return date.toISOString().slice(0, 10);
  return new Intl.DateTimeFormat(workspaceLocale(language), {
    day: "numeric", month: "long", year: "numeric", timeZone: "UTC", calendar: "gregory",
  }).format(date);
}

export function workspaceTimestamp(value: string, language: string, timeZone?: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "—";
  return new Intl.DateTimeFormat(workspaceLocale(language), {
    day: "numeric", month: "long", year: "numeric", hour: "2-digit", minute: "2-digit", second: "2-digit", timeZoneName: "short", timeZone, calendar: "gregory",
  }).format(date);
}

export function workspaceYear(value: number | string | null, language: string) {
  if (typeof value === "number" && Number.isSafeInteger(value)) return workspaceCount(value, language, false);
  if (typeof value === "string" && value.trim()) {
    return /^\d{1,4}$/.test(value) ? workspaceCount(Number(value), language, false) : value;
  }
  return "—";
}

export function workspaceCount(value: number, language: string, useGrouping = true) {
  return new Intl.NumberFormat(workspaceLocale(language), { useGrouping }).format(value);
}
