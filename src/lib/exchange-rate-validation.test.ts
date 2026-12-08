import { describe, expect, it } from "vitest";
import { validateExchangeRateInsert } from "./exchange-rate-validation";

const validRate = {
  currency_code: "USD",
  rate_to_iqd: "1310.123456789012",
  rate_type: "treasury reference",
  source: "Synthetic local test source",
  effective_date: "2026-12-08",
};

describe("validateExchangeRateInsert", () => {
  it("accepts decimal strings at the proposed precision without conversion", () => {
    expect(validateExchangeRateInsert(validRate)).toEqual({ data: validRate });
    expect(validateExchangeRateInsert({ ...validRate, rate_to_iqd: "1" }).data?.rate_to_iqd)
      .toBe("1");
  });

  it.each([
    ["number instead of decimal string", { rate_to_iqd: 1310.25 }],
    ["zero", { rate_to_iqd: "0" }],
    ["negative", { rate_to_iqd: "-1" }],
    ["NaN", { rate_to_iqd: "NaN" }],
    ["exponent notation", { rate_to_iqd: "1.31e3" }],
    ["too many fractional digits", { rate_to_iqd: "1.1234567890123" }],
    ["too many integer digits", { rate_to_iqd: "1234567890123" }],
    ["lowercase code", { currency_code: "usd" }],
    ["base currency rate row", { currency_code: "IQD" }],
    ["invalid date", { effective_date: "2026-02-30" }],
    ["system-owned field", { created_by: "forged" }],
    ["approval field", { is_approved: true }],
  ])("rejects %s", (_label, override) => {
    expect(validateExchangeRateInsert({ ...validRate, ...override }).data).toBeUndefined();
  });

  it("requires rate source and type", () => {
    expect(validateExchangeRateInsert({ ...validRate, source: " " }).data).toBeUndefined();
    expect(validateExchangeRateInsert({ ...validRate, rate_type: " " }).data).toBeUndefined();
  });
});
