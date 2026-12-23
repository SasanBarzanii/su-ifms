import { describe, expect, it } from "vitest";
import { emptyExpensePolicyOptions, normalizeExpensePolicyOptions } from "./expense-policy-options";

describe("expense option normalization", () => {
  it.each([{}, null, undefined, { categories: null }])("accepts an unconfigured response %#", (input) => {
    expect(normalizeExpensePolicyOptions(input)).toEqual(emptyExpensePolicyOptions());
  });

  it.each([
    [], "no", { categories: "wrong" }, { currencies: [null] },
    { payment_methods: [{}] }, { require_supporting_document: "true" },
  ])("rejects malformed configuration %#", (input) => {
    expect(normalizeExpensePolicyOptions(input)).toBeNull();
  });

  it("keeps the institution's option codes and translations unchanged", () => {
    expect(normalizeExpensePolicyOptions({
      currencies: [{ value: "IQD", label_ku: "دینار", unrelated: 42 }],
      require_supporting_document: true,
    })).toEqual({ ...emptyExpensePolicyOptions(), currencies: [{ value: "IQD", label_ku: "دینار" }],
      require_supporting_document: true });
  });
});
