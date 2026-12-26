export const registryPageSize = 50;
export function registryPage(request?: Request) {
  const params = new URL(request?.url ?? "http://localhost").searchParams;
  const raw = params.get("page") ?? "1";
  if (!/^[1-9]\d{0,7}$/.test(raw)) return null;
  const page = Number(raw), offset = (page - 1) * registryPageSize;
  if (!Number.isSafeInteger(page) || offset + registryPageSize > 2147483647) return null;
  return { params, page, offset, end: offset + registryPageSize - 1 };
}
// Limit PostgREST filter syntax to ordinary name and reference characters.
export function registrySearch(params: URLSearchParams) {
  return (params.get("q") ?? "").replace(/[^\p{L}\p{M}\p{N}\s.'-]/gu, " ").replace(/\s+/g," ").trim().slice(0,80);
}
export function registryDate(raw:string|null) {
  if(!raw)return true;
  if(!/^\d{4}-\d{2}-\d{2}$/.test(raw))return false;
  const date=new Date(raw+"T00:00:00Z");
  return Number.isFinite(date.valueOf())&&date.toISOString().slice(0,10)===raw;
}
export function registryMeta(page: number, count: number | null, length: number) {
  const total = count ?? length;
  return { page, page_size: registryPageSize, total, has_more: page * registryPageSize < total };
}
export type RegistryMeta = ReturnType<typeof registryMeta>;
export async function fetchRegistryOptions<T>(url: string, field: string, signal?: AbortSignal): Promise<T[]> {
  const results: T[] = [];
  let page = 1;
  let expectedTotal: number | undefined;
  for (;;) {
    const target = `${url}${url.includes("?") ? "&" : "?"}page=${page}`;
    const response = await fetch(target, {cache:"no-store", ...(signal ? {signal} : {})});
    const data = await response.json();
    if (!response.ok || !Array.isArray(data[field]) || data.pagination?.page !== page ||
        !Number.isSafeInteger(data.pagination.total) || data.pagination.total < 0 ||
        !Number.isSafeInteger(data.pagination.page_size) || data.pagination.page_size <= 0) {
      throw new Error("Unable to load registry options.");
    }
    const total: number = data.pagination.total;
    const size: number = data.pagination.page_size;
    if ((expectedTotal !== undefined && total !== expectedTotal) ||
        size !== registryPageSize || data[field].length !== Math.min(size, Math.max(0,total-(page-1)*size)) ||
        data.pagination.has_more !== (page*size<total)) {
      throw new Error("Unable to load registry options.");
    }
    expectedTotal = total;
    results.push(...data[field]);
    if (!data.pagination.has_more) return results;
    page += 1;
  }
}
