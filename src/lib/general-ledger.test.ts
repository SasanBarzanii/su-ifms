import { describe, expect, it } from "vitest";
import {
  buildGeneralLedger,
  getLedgerTieOut,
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
};
const ACCOUNT_B = {
  ...ACCOUNT_A,
  id: "22222222-2222-4222-8222-222222222222",
  account_code: "2000",
  account_name: "Payables",
  account_type: "liability",
  normal_balance: "credit",
};

function entry(
  status: string,
  id: string,
  debit: string,
  credit: string
): LedgerJournalEntry {
  return {
    id,
    entry_number: `JE-${id}`,
    entry_date: "2026-03-15",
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

describe("buildGeneralLedger", () => {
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
});
