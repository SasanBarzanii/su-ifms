/** Calendar input defaults are not timestamps. Keep their date basis explicit. */
export function utcCalendarDate(now = new Date()): string {
  return now.toISOString().slice(0, 10);
}
export function localCalendarDate(now = new Date()): string {
  const year = String(now.getFullYear()).padStart(4, "0");
  const month = String(now.getMonth() + 1).padStart(2, "0");
  const day = String(now.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}
