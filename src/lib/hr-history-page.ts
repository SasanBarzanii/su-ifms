import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

export const HR_HISTORY_PAGE_SIZE = 50;

export function hrHistoryPage(request?: Request) {
  const params = request ? new URL(request.url).searchParams : new URLSearchParams();
  const raw = params.get("page") ?? "1";
  const employee = params.get("employee");
  const pending = params.get("pending") ?? "0";
  if (!/^[1-9]\d{0,4}$/.test(raw) || Number(raw) > 20000 ||
      (employee !== null && !UUID_REGEX.test(employee)) || !["0", "1"].includes(pending)) return null;
  const page = Number(raw);
  return { page, employee, pending: pending === "1", offset: (page - 1) * HR_HISTORY_PAGE_SIZE };
}
