export const workspaceLocale = (language: string) => language === "KU" ? "ckb-IQ" : language === "AR" ? "ar-IQ" : "en-GB";

export function workspaceDate(value: string, language: string) {
  const date = new Date(`${value.slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(date.getTime())) return "—";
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

export function workspaceCount(value: number, language: string, useGrouping = true) {
  return new Intl.NumberFormat(workspaceLocale(language), { useGrouping }).format(value);
}
