import { workspaceTimestamp } from "./workspace-format";

/**
 * Attendance records are instants; always display a timezone and preserve
 * the instant when the browser lacks Sorani ICU data.
 */
export function attendanceTimestamp(value: string, language: string) {
  const instant = new Date(value);
  if (!Number.isFinite(instant.getTime())) return "—";
  if (language === "KU" && !Intl.DateTimeFormat.supportedLocalesOf(["ckb-IQ"]).length) {
    return instant.toISOString();
  }
  return workspaceTimestamp(value, language);
}
