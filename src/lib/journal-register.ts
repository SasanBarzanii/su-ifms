export const journalRegisterStatuses = ["draft", "submitted", "posted", "reversed"] as const;
export type JournalRegisterStatus = typeof journalRegisterStatuses[number];
export const journalRegisterPageSize = 25;
export const journalRegisterSearchLimit = 200;

export type JournalRegisterQuery = {
  page: number;
  pageSize: number;
  search: string;
  status: JournalRegisterStatus | "";
};

export type JournalRegisterLine = {
  id: string;
  line_number: number;
  description: string | null;
  debit: string;
  credit: string;
  chart_of_accounts: {
    account_code: string;
    account_name: string;
    account_name_ku: string | null;
    account_name_ar: string | null;
  } | null;
};
export type JournalRegisterEntry = {
  id: string;
  entry_number: string;
  entry_date: string;
  description: string;
  reference_number: string | null;
  status: JournalRegisterStatus;
  created_at: string;
  posted_at: string | null;
  accounting_period_id: string | null;
  journal_entry_lines: JournalRegisterLine[];
};
export type JournalRegisterResponse = {
  total: number;
  count: number;
  page: number;
  page_size: number;
  has_more: boolean;
  debit_total: string;
  credit_total: string;
  entries: JournalRegisterEntry[];
};

export function readJournalRegisterQuery(url: string): JournalRegisterQuery | null {
  const params = new URL(url).searchParams;
  // Deterministic, bounded SQL offset; no hidden fixed cap on the number of visible records.
  const pageText = params.get("page") ?? "1";
  const sizeText = params.get("page_size") ?? String(journalRegisterPageSize);
  const search = (params.get("q") ?? "").trim();
  const status = params.get("status") ?? "";
  if (!/^[1-9]\d*$/.test(pageText) || !/^[1-9]\d*$/.test(sizeText)) return null;
  const page = Number(pageText), pageSize = Number(sizeText);
  if (!Number.isSafeInteger(page) || !Number.isSafeInteger(pageSize)
    || pageSize > 100 || (page - 1) * pageSize > 2_147_483_647
    || search.length > journalRegisterSearchLimit
    || (status !== "" && !journalRegisterStatuses.includes(status as JournalRegisterStatus))) return null;
  return { page, pageSize, search, status: status as JournalRegisterStatus | "" };
}

// The individual line precision limit does not limit an aggregate across all
// matching rows. Keep the exact SQL decimal string and never cast to JS Number.
export function displayJournalRegisterTotal(amount: string) {
  if (!/^(?:0|[1-9]\d*)\.\d{2}$/.test(amount)) return null;
  const [whole, fraction] = amount.split(".");
  return whole.replace(/\B(?=(\d{3})+(?!\d))/g, ",") + "." + fraction;
}
