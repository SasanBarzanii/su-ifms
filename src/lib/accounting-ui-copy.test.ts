import { describe, expect, it } from "vitest";
import { accountingAccountName, accountingBalance, accountingStatus, accountingText, accountingType } from "@/components/accounting-ui-language";
import { accountingUiCopy } from "./accounting-ui-copy";

describe("accounting language", () => {
  it("provides an Arabic and Sorani label for every built-in phrase", () => {
    expect(Object.entries(accountingUiCopy).length).toBeGreaterThan(150);
    for (const [phrase, [sorani, arabic]] of Object.entries(accountingUiCopy)) {
      expect(sorani).toMatch(/[\u0600-\u06ff]/u);
      expect(arabic).toMatch(/[\u0600-\u06ff]/u);
      expect(accountingText(phrase, "EN")).toBe(phrase);
      expect(accountingText(phrase, "KU")).toBe(sorani);
      expect(accountingText(phrase, "AR")).toBe(arabic);
    }
  });

  it("uses stored account translations without inventing missing names", () => {
    const account = { account_name: "Petty Cash", account_name_ku: "کاشی بچووک", account_name_ar: null };
    expect(accountingAccountName(account, "KU")).toBe("کاشی بچووک");
    expect(accountingAccountName(account, "AR")).toBe("Petty Cash");
  });

  it("translates the display label, not the financial status or option code", () => {
    expect(accountingText(accountingStatus("submitted"), "AR")).toBe("مرسَل");
    expect(accountingText(accountingType("asset"), "KU")).toBe("دارایی");
    expect(accountingBalance(undefined)).toBe("Unknown balance");
    expect(accountingType("constructor")).toBe("Unknown type");
  });
});
