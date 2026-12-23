import {
  formatMonetaryAmount,
  formatMonetaryTotal,
  isIsoDate,
} from "@/src/lib/journal-entry-validation";

export type LedgerDateRange = {
  startDate: string | null;
  endDate: string | null;
};

type LedgerDateRangeValidation =
  | { data: LedgerDateRange; error?: undefined; code?: undefined }
  | { data?: undefined; error: string; code: "ledger_invalid_start" | "ledger_invalid_end" | "ledger_invalid_order" };

export type LedgerAccount = {
  id: string;
  account_code: string;
  account_name: string;
  account_name_ku: string | null;
  account_name_ar: string | null;
  account_type: string;
  normal_balance: string;
  parent_id: string | null;
};

export type LedgerParentAccount = Pick<
  LedgerAccount,
  "id" | "account_code" | "account_name" | "account_name_ku" | "account_name_ar"
>;

export type LedgerJournalLine = {
  id: string;
  account_id: string;
  description: string | null;
  debit: string | number;
  credit: string | number;
  chart_of_accounts: LedgerAccount | LedgerAccount[] | null;
};

export type LedgerJournalEntry = {
  id: string;
  entry_number: string;
  entry_date: string;
  description: string;
  reference_number: string | null;
  status: string;
  journal_entry_lines: LedgerJournalLine[] | null;
};

export type LedgerTransaction = {
  line_id: string;
  date: string;
  journal_entry_id: string;
  journal_number: string;
  journal_description: string;
  reference_number: string | null;
  line_description: string | null;
  debit: string | number;
  credit: string | number;
};

export type GeneralLedgerAccount = LedgerAccount & {
  debit_total: string;
  credit_total: string;
  parent_account: LedgerParentAccount | null;
  transactions: LedgerTransaction[];
};

export type GeneralLedgerResponse = {
  scope: "posted_journal_lines";
  opening_balance: null;
  opening_balance_available: false;
  opening_balance_note: string;
  debit_total: string;
  credit_total: string;
  transaction_count: number;
  accounts: GeneralLedgerAccount[];
};

export type LedgerActivityPage = {
  account_id: string;
  page: number;
  page_size: number;
  has_more: boolean;
  transactions: LedgerTransaction[];
};

export type LedgerTieOut = {
  balanced: boolean;
  message: string;
};

export async function runLatestLedgerRequest<T>(
  requestId: number,
  latestRequestId: { current: number },
  request: () => Promise<T>,
  callbacks: {
    onSuccess: (result: T) => void;
    onError: (error: unknown) => void;
    onComplete: () => void;
  }
): Promise<void> {
  try {
    const result = await request();

    if (requestId === latestRequestId.current) {
      callbacks.onSuccess(result);
    }
  } catch (error) {
    if (requestId === latestRequestId.current) {
      callbacks.onError(error);
    }
  } finally {
    if (requestId === latestRequestId.current) {
      callbacks.onComplete();
    }
  }
}

export function attachLedgerParentAccounts(
  ledger: GeneralLedgerResponse,
  parentAccounts: LedgerParentAccount[]
): GeneralLedgerResponse {
  const parentsById = new Map(
    parentAccounts.map((parentAccount) => [
      parentAccount.id,
      parentAccount,
    ])
  );

  return {
    ...ledger,
    accounts: ledger.accounts.map((account) => ({
      ...account,
      parent_account: account.parent_id
        ? (parentsById.get(account.parent_id) ?? null)
        : null,
    })),
  };
}

export function getLedgerParentContext(
  account: Pick<GeneralLedgerAccount, "parent_id" | "parent_account">
): string {
  if (account.parent_account) {
    return `Parent account: ${account.parent_account.account_code} · ${account.parent_account.account_name}`;
  }

  return account.parent_id
    ? "Parent account details unavailable."
    : "Top-level account.";
}

export function validateGeneralLedgerDateRange(
  startDate: string | null,
  endDate: string | null
): LedgerDateRangeValidation {
  if (startDate !== null && !isIsoDate(startDate)) {
    return { error: "Invalid start date. Use a valid YYYY-MM-DD date.", code: "ledger_invalid_start" };
  }

  if (endDate !== null && !isIsoDate(endDate)) {
    return { error: "Invalid end date. Use a valid YYYY-MM-DD date.", code: "ledger_invalid_end" };
  }

  if (startDate !== null && endDate !== null && startDate > endDate) {
    return { error: "Start date must be on or before end date.", code: "ledger_invalid_order" };
  }

  return { data: { startDate, endDate } };
}

type AccountActivity = {
  account: LedgerAccount;
  transactions: LedgerTransaction[];
};

function isValidAmount(value: string | number): boolean {
  return formatMonetaryAmount(value) !== null;
}

function totalFor(
  transactions: LedgerTransaction[],
  side: "debit" | "credit"
): string {
  const total = formatMonetaryTotal(
    transactions.map((transaction) => transaction[side])
  );

  if (total === null) {
    throw new Error("General Ledger contains an invalid monetary amount.");
  }

  return total;
}

export function getLedgerTieOut(
  debitTotal: string,
  creditTotal: string,
  scopeLabel = "Posted"
): LedgerTieOut {
  const balanced = debitTotal === creditTotal;

  return {
    balanced,
    message: balanced
      ? `${scopeLabel} debit and credit totals agree.`
      : `${scopeLabel} debit and credit totals do not agree.`,
  };
}

export function buildGeneralLedger(
  entries: LedgerJournalEntry[],
  dateRange: LedgerDateRange = { startDate: null, endDate: null }
): GeneralLedgerResponse {
  const activityByAccount = new Map<string, AccountActivity>();
  const allTransactions: LedgerTransaction[] = [];

  for (const entry of entries) {
    if (entry.status !== "posted") continue;
    if (dateRange.startDate && entry.entry_date < dateRange.startDate) {
      continue;
    }
    if (dateRange.endDate && entry.entry_date > dateRange.endDate) continue;

    for (const line of entry.journal_entry_lines ?? []) {
      const account = Array.isArray(line.chart_of_accounts)
        ? line.chart_of_accounts.length === 1
          ? line.chart_of_accounts[0]
          : null
        : line.chart_of_accounts;

      if (
        !account ||
        account.id !== line.account_id ||
        !isValidAmount(line.debit) ||
        !isValidAmount(line.credit)
      ) {
        throw new Error("General Ledger contains invalid journal line data.");
      }

      const transaction: LedgerTransaction = {
        line_id: line.id,
        date: entry.entry_date,
        journal_entry_id: entry.id,
        journal_number: entry.entry_number,
        journal_description: entry.description,
        reference_number: entry.reference_number,
        line_description: line.description,
        debit: line.debit,
        credit: line.credit,
      };
      const accountActivity = activityByAccount.get(line.account_id) ?? {
        account,
        transactions: [],
      };

      accountActivity.transactions.push(transaction);
      activityByAccount.set(line.account_id, accountActivity);
      allTransactions.push(transaction);
    }
  }

  const accounts = Array.from(activityByAccount.values())
    .map(({ account, transactions }) => ({
      ...account,
      debit_total: totalFor(transactions, "debit"),
      credit_total: totalFor(transactions, "credit"),
      parent_account: null,
      transactions: transactions.sort(
        (left, right) =>
          left.date.localeCompare(right.date) ||
          left.journal_number.localeCompare(right.journal_number) ||
          left.journal_entry_id.localeCompare(right.journal_entry_id)
      ),
    }))
    .sort((left, right) =>
      left.account_code.localeCompare(right.account_code)
    );

  return {
    scope: "posted_journal_lines",
    opening_balance: null,
    opening_balance_available: false,
    opening_balance_note:
      "Unavailable because historical completeness has not been established.",
    debit_total: totalFor(allTransactions, "debit"),
    credit_total: totalFor(allTransactions, "credit"),
    transaction_count: allTransactions.length,
    accounts,
  };
}
