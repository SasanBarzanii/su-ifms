import { describe, expect, it } from "vitest";
import {
  attachLedgerParentAccounts,
  buildGeneralLedger,
  getLedgerParentContext,
  getLedgerTieOut,
  runLatestLedgerRequest,
  validateGeneralLedgerDateRange,
  type LedgerJournalEntry,
} from "./general-ledger";

const ACCOUNT_A = {
  id: "11111111-1111-4111-8111-111111111111",
  account_code: "1000",
  account_name: "Cash",
  account_name_ku: null,
  account_name_ar: null,
  account_type: "asset",
  normal_balance: "debit",
  parent_id: null,
};
const ACCOUNT_B = {
  ...ACCOUNT_A,
  id: "22222222-2222-4222-8222-222222222222",
  account_code: "2000",
  account_name: "Payables",
  account_type: "liability",
  normal_balance: "credit",
  parent_id: null,
};
const PARENT_ACCOUNT = {
  id: "33333333-3333-4333-8333-333333333333",
  account_code: "1100",
  account_name: "Current Assets",
  account_name_ku: "Current Assets Ku",
  account_name_ar: null,
};

function entry(
  status: string,
  id: string,
  debit: string,
  credit: string,
  entryDate = "2026-03-15"
): LedgerJournalEntry {
  return {
    id,
    entry_number: `JE-${id}`,
    entry_date: entryDate,
    description: "Test journal",
    reference_number: "REF-1",
    status,
    journal_entry_lines: [
      {
        id: `${id}-cash`,
        account_id: ACCOUNT_A.id,
        description: "Cash movement",
        debit,
        credit: "0.00",
        chart_of_accounts: ACCOUNT_A,
      },
      {
        id: `${id}-payables`,
        account_id: ACCOUNT_B.id,
        description: null,
        debit: "0.00",
        credit,
        chart_of_accounts: ACCOUNT_B,
      },
    ],
  };
}

function entryWithParent(): LedgerJournalEntry {
  const sourceEntry = entry("posted", "parented", "1.25", "1.25");

  return {
    ...sourceEntry,
    journal_entry_lines: (sourceEntry.journal_entry_lines ?? []).map((line) =>
      line.account_id === ACCOUNT_A.id
        ? {
            ...line,
            chart_of_accounts: {
              ...ACCOUNT_A,
              parent_id: PARENT_ACCOUNT.id,
            },
          }
        : line
    ),
  };
}

function deferred<T>() {
  const handlers: {
    resolve?: (value: T) => void;
    reject?: (reason: unknown) => void;
  } = {};
  const promise = new Promise<T>((resolve, reject) => {
    handlers.resolve = resolve;
    handlers.reject = reject;
  });

  return {
    promise,
    resolve: (value: T) => handlers.resolve?.(value),
    reject: (reason: unknown) => handlers.reject?.(reason),
  };
}

function createLedgerRequestHarness() {
  const latestRequestId = { current: 0 };
  const state = {
    ledger: null as string | null,
    error: "",
    loading: false,
    refreshing: false,
  };

  const callbacks = {
    onSuccess: (ledger: string) => {
      state.ledger = ledger;
    },
    onError: (error: unknown) => {
      state.error =
        error instanceof Error ? error.message : "Unexpected error";
    },
    onComplete: () => {
      state.loading = false;
      state.refreshing = false;
    },
  };

  return {
    state,
    load: (request: () => Promise<string>) => {
      const requestId = ++latestRequestId.current;
      state.error = "";
      state.loading = true;
      state.refreshing = true;

      return runLatestLedgerRequest(
        requestId,
        latestRequestId,
        request,
        callbacks
      );
    },
  };
}

describe("buildGeneralLedger", () => {
  const dateEntries = () => [
    entry("posted", "before-range", "1.00", "1.00", "2026-03-09"),
    entry("posted", "start-boundary", "0.10", "0.10", "2026-03-10"),
    entry("draft", "draft-in-range", "9.00", "9.00", "2026-03-15"),
    entry("submitted", "submitted-in-range", "8.00", "8.00", "2026-03-16"),
    entry("reversed", "reversed-in-range", "7.00", "7.00", "2026-03-17"),
    entry("posted", "end-boundary", "0.20", "0.20", "2026-03-20"),
    entry("posted", "after-range", "2.00", "2.00", "2026-03-21"),
  ];

  describe("runLatestLedgerRequest", () => {
    it("keeps a newer filtered result when an older unfiltered request succeeds later", async () => {
      const harness = createLedgerRequestHarness();
      const oldUnfiltered = deferred<string>();
      const newFiltered = deferred<string>();
      const oldRequest = harness.load(() => oldUnfiltered.promise);
      const newRequest = harness.load(() => newFiltered.promise);

      newFiltered.resolve("filtered ledger");
      await newRequest;
      oldUnfiltered.resolve("unfiltered ledger");
      await oldRequest;

      expect(harness.state.ledger).toBe("filtered ledger");
      expect(harness.state.error).toBe("");
      expect(harness.state.loading).toBe(false);
    });

    it("does not show an older failure after a newer request succeeds", async () => {
      const harness = createLedgerRequestHarness();
      const oldFailure = deferred<string>();
      const newSuccess = deferred<string>();
      const oldRequest = harness.load(() => oldFailure.promise);
      const newRequest = harness.load(() => newSuccess.promise);

      newSuccess.resolve("filtered ledger");
      await newRequest;
      oldFailure.reject(new Error("stale request failed"));
      await oldRequest;

      expect(harness.state.ledger).toBe("filtered ledger");
      expect(harness.state.error).toBe("");
      expect(harness.state.loading).toBe(false);
      expect(harness.state.refreshing).toBe(false);
    });

    it("keeps loading active when an old request completes while the latest is pending", async () => {
      const harness = createLedgerRequestHarness();
      const oldRequestResult = deferred<string>();
      const latestRequestResult = deferred<string>();
      const oldRequest = harness.load(() => oldRequestResult.promise);
      const latestRequest = harness.load(() => latestRequestResult.promise);

      oldRequestResult.resolve("stale ledger");
      await oldRequest;

      expect(harness.state.ledger).toBeNull();
      expect(harness.state.loading).toBe(true);
      expect(harness.state.refreshing).toBe(true);

      latestRequestResult.resolve("latest ledger");
      await latestRequest;

      expect(harness.state.ledger).toBe("latest ledger");
      expect(harness.state.loading).toBe(false);
      expect(harness.state.refreshing).toBe(false);
    });
  });

  it("includes posted activity only and aggregates each account using exact cents", () => {
    const ledger = buildGeneralLedger([
      entry("draft", "draft", "100.00", "100.00"),
      entry("submitted", "submitted", "200.00", "200.00"),
      entry("posted", "posted-1", "0.10", "0.10"),
      entry("reversed", "reversed", "300.00", "300.00"),
      entry("posted", "posted-2", "0.20", "0.20"),
    ]);

    expect(ledger.transaction_count).toBe(4);
    expect(ledger.debit_total).toBe("0.30");
    expect(ledger.credit_total).toBe("0.30");
    expect(ledger.accounts[0]).toMatchObject({
      ...ACCOUNT_A,
      debit_total: "0.30",
      credit_total: "0.00",
    });
    expect(
      ledger.accounts[0].transactions.map(
        (transaction) => transaction.journal_entry_id
      )
    ).toEqual(["posted-1", "posted-2"]);
    expect(ledger.accounts[1]).toMatchObject({
      ...ACCOUNT_B,
      debit_total: "0.00",
      credit_total: "0.30",
    });
  });

  it("attaches verified parent context without changing ledger amounts or activity", () => {
    const ledger = buildGeneralLedger([entryWithParent()]);
    const enrichedLedger = attachLedgerParentAccounts(ledger, [
      PARENT_ACCOUNT,
    ]);
    const childAccount = enrichedLedger.accounts.find(
      (account) => account.id === ACCOUNT_A.id
    );

    if (!childAccount) {
      throw new Error("Expected posted child account in ledger.");
    }

    expect(childAccount).toMatchObject({
      parent_id: PARENT_ACCOUNT.id,
      parent_account: PARENT_ACCOUNT,
    });
    expect(getLedgerParentContext(childAccount)).toBe(
      "Parent account: 1100 · Current Assets"
    );
    expect(enrichedLedger.debit_total).toBe(ledger.debit_total);
    expect(enrichedLedger.credit_total).toBe(ledger.credit_total);
    expect(enrichedLedger.transaction_count).toBe(ledger.transaction_count);
    expect(enrichedLedger.accounts[0].transactions).toEqual(
      ledger.accounts[0].transactions
    );
  });

  it("distinguishes top-level accounts from unavailable parent metadata", () => {
    const ledger = buildGeneralLedger([entryWithParent()]);
    const withoutParentMetadata = attachLedgerParentAccounts(ledger, []);
    const child = withoutParentMetadata.accounts.find(
      (account) => account.id === ACCOUNT_A.id
    );
    const parent = withoutParentMetadata.accounts.find(
      (account) => account.id === ACCOUNT_B.id
    );

    if (!child || !parent) {
      throw new Error("Expected both child and top-level accounts in ledger.");
    }

    expect(getLedgerParentContext(parent)).toBe(
      "Top-level account."
    );
    expect(getLedgerParentContext(child)).toBe(
      "Parent account details unavailable."
    );
    expect(child.parent_account).toBeNull();
  });

  it("preserves unfiltered behavior when no date range is supplied", () => {
    const ledger = buildGeneralLedger(dateEntries());

    expect(ledger.debit_total).toBe("3.30");
    expect(ledger.credit_total).toBe("3.30");
    expect(ledger.transaction_count).toBe(8);
  });

  it("filters from a start date inclusively when only the start is supplied", () => {
    const ledger = buildGeneralLedger(dateEntries(), {
      startDate: "2026-03-10",
      endDate: null,
    });

    expect(ledger.debit_total).toBe("2.30");
    expect(ledger.transaction_count).toBe(6);
    expect(
      ledger.accounts.flatMap((account) =>
        account.transactions.map((transaction) => transaction.journal_entry_id)
      )
    ).not.toContain("before-range");
  });

  it("filters through an end date inclusively when only the end is supplied", () => {
    const ledger = buildGeneralLedger(dateEntries(), {
      startDate: null,
      endDate: "2026-03-10",
    });

    expect(ledger.debit_total).toBe("1.10");
    expect(ledger.transaction_count).toBe(4);
    expect(
      ledger.accounts.flatMap((account) =>
        account.transactions.map((transaction) => transaction.journal_entry_id)
      )
    ).not.toContain("after-range");
  });

  it("includes both date boundaries and calculates selected-range totals", () => {
    const ledger = buildGeneralLedger(dateEntries(), {
      startDate: "2026-03-10",
      endDate: "2026-03-20",
    });

    expect(ledger.debit_total).toBe("0.30");
    expect(ledger.credit_total).toBe("0.30");
    expect(ledger.transaction_count).toBe(4);
    expect(
      getLedgerTieOut(
        ledger.debit_total,
        ledger.credit_total,
        "Selected-range posted"
      )
    ).toEqual({
      balanced: true,
      message: "Selected-range posted debit and credit totals agree.",
    });

    const journalIds = ledger.accounts.flatMap((account) =>
      account.transactions.map((transaction) => transaction.journal_entry_id)
    );
    expect(journalIds).toContain("start-boundary");
    expect(journalIds).toContain("end-boundary");
    expect(journalIds).not.toContain("draft-in-range");
    expect(journalIds).not.toContain("submitted-in-range");
    expect(journalIds).not.toContain("reversed-in-range");
  });

  it("returns empty scoped totals without an opening balance when the range has no activity", () => {
    const ledger = buildGeneralLedger(dateEntries(), {
      startDate: "2026-04-01",
      endDate: "2026-04-30",
    });

    expect(ledger.accounts).toEqual([]);
    expect(ledger.debit_total).toBe("0.00");
    expect(ledger.credit_total).toBe("0.00");
    expect(ledger.opening_balance).toBeNull();
    expect(ledger.opening_balance_available).toBe(false);
  });

  describe("getLedgerTieOut", () => {
    it("reports when posted debit and credit totals agree", () => {
      expect(getLedgerTieOut("0.30", "0.30")).toEqual({
        balanced: true,
        message: "Posted debit and credit totals agree.",
      });
    });

    it("visibly identifies an unexpected debit and credit mismatch", () => {
      expect(getLedgerTieOut("0.30", "0.31")).toEqual({
        balanced: false,
        message: "Posted debit and credit totals do not agree.",
      });
    });

    it("compares the API's exact decimal representation without losing cents", () => {
      expect(
        getLedgerTieOut(
          "90,071,992,547,409.93",
          "90,071,992,547,409.94"
        )
      ).toEqual({
        balanced: false,
        message: "Posted debit and credit totals do not agree.",
      });
      expect(
        getLedgerTieOut(
          "999,999,999,999,999,999.99",
          "999,999,999,999,999,999.99"
        ).balanced
      ).toBe(true);
    });
  });

  it("preserves maximum supported database amounts and rejects values beyond the bound", () => {
    const maximum = "999999999999999999.99";
    const validLedger = buildGeneralLedger([
      entry("posted", "max", maximum, maximum),
    ]);

    expect(validLedger.debit_total).toBe("999,999,999,999,999,999.99");
    expect(() =>
      buildGeneralLedger([
        entry("posted", "too-large", "1000000000000000000.00", "1.00"),
      ])
    ).toThrow("invalid journal line data");
    expect(() =>
      buildGeneralLedger([entry("posted", "bad-scale", "1.001", "1.00")])
    ).toThrow("invalid journal line data");
  });

  it("returns an explicit empty ledger without inventing an opening balance", () => {
    expect(buildGeneralLedger([])).toEqual({
      scope: "posted_journal_lines",
      opening_balance: null,
      opening_balance_available: false,
      opening_balance_note:
        "Unavailable because historical completeness has not been established.",
      debit_total: "0.00",
      credit_total: "0.00",
      transaction_count: 0,
      accounts: [],
    });
  });

  describe("validateGeneralLedgerDateRange", () => {
    it("accepts unfiltered, start-only, end-only, and ordered ranges", () => {
      expect(validateGeneralLedgerDateRange(null, null)).toEqual({
        data: { startDate: null, endDate: null },
      });
      expect(
        validateGeneralLedgerDateRange("2026-03-01", null).data?.startDate
      ).toBe("2026-03-01");
      expect(
        validateGeneralLedgerDateRange(null, "2026-03-31").data?.endDate
      ).toBe("2026-03-31");
      expect(
        validateGeneralLedgerDateRange("2026-03-01", "2026-03-31").error
      ).toBeUndefined();
    });

    it("rejects malformed and impossible calendar dates", () => {
      expect(validateGeneralLedgerDateRange("2026-3-01", null).error).toBe(
        "Invalid start date. Use a valid YYYY-MM-DD date."
      );
      expect(validateGeneralLedgerDateRange(null, "2026-02-30").error).toBe(
        "Invalid end date. Use a valid YYYY-MM-DD date."
      );
    });

    it("rejects a start date after the end date", () => {
      expect(
        validateGeneralLedgerDateRange("2026-04-01", "2026-03-31").error
      ).toBe("Start date must be on or before end date.");
    });
  });
});
