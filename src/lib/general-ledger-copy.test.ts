import { describe, expect, it } from "vitest";
import { ledgerAccountName, ledgerCount, ledgerDate, ledgerErrorKey, ledgerParentLabel, ledgerRangeLabel, ledgerText } from "./general-ledger-copy";

const account = { id: "cash", account_code: "1001", account_name: "Cash", account_name_ku: "پارەی نەخت", account_name_ar: "النقدية" };

describe("General Ledger localized workspace", () => {
  it("prefers saved names in the active language and never fabricates missing names", () => {
    expect(ledgerAccountName(account, "EN")).toBe("Cash");
    expect(ledgerAccountName(account, "KU")).toBe("پارەی نەخت");
    expect(ledgerAccountName(account, "AR")).toBe("النقدية");
    expect(ledgerAccountName({ ...account, account_name_ku: "   " }, "KU")).toBe("Cash");
    expect(ledgerAccountName({ ...account, account_name_ar: null }, "AR")).toBe("Cash");
  });

  it("localizes parent-account context independently of the child name", () => {
    expect(ledgerParentLabel({ parent_id: "cash", parent_account: account }, "KU")).toContain("پارەی نەخت");
    expect(ledgerParentLabel({ parent_id: "cash", parent_account: account }, "AR")).toContain("النقدية");
    expect(ledgerParentLabel({ parent_id: "unknown", parent_account: null }, "KU")).not.toContain("unavailable");
    expect(ledgerParentLabel({ parent_id: null, parent_account: null }, "AR")).not.toContain("Top-level");
  });

  it("formats Gregorian date ranges and paging in each selected locale without changing the accounting date", () => {
    const range = { startDate: "2026-12-01", endDate: "2026-12-31" };
    expect(ledgerRangeLabel(range, "EN")).toBe("Showing posted activity from 1 December 2026 through 31 December 2026");
    expect(ledgerRangeLabel(range, "KU")).toContain(ledgerDate(range.startDate, "KU"));
    expect(ledgerRangeLabel(range, "AR")).toContain(ledgerDate(range.endDate, "AR"));
    expect(ledgerRangeLabel(range, "KU")).not.toContain("December");
    expect(ledgerRangeLabel(range, "AR")).not.toContain("December");
    expect(ledgerText("paging", "KU", { page: ledgerCount(2, "KU"), limit: ledgerCount(50, "KU") })).not.toContain("{");
  });

  it("distinguishes recorded movements from a separately approved external opening snapshot", () => {
    expect(ledgerText("balanceScope", "EN")).toContain("not verified opening or closing balances");
    expect(ledgerText("balanceScope", "EN")).toContain("does not create a ledger posting");
    expect(ledgerText("balanceScope", "KU")).not.toBe(ledgerText("balanceScope", "EN"));
    expect(ledgerText("balanceScope", "AR")).not.toBe(ledgerText("balanceScope", "EN"));
  });

  it("localizes recognized validation errors and never displays arbitrary API messages", () => {
    const endError = ledgerErrorKey("ledger_invalid_end", 400, "loadLedgerFailed");
    expect(endError).toBe("invalidEnd");
    expect(ledgerText(endError, "AR")).toBe("أدخل تاريخ نهاية صالحاً.");
    expect(ledgerErrorKey(undefined, 403, "loadLedgerFailed")).toBe("forbidden");
    expect(ledgerErrorKey("internal English database failure", 500, "loadActivityFailed")).toBe("loadActivityFailed");
  });
});
