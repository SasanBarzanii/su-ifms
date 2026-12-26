import { describe, expect, it } from "vitest";
import { isValidTuitionFeeAmount, tuitionFeeAmountError } from "./tuition-fee-amount";
import { studentFinanceError } from "./student-finance-ui";

describe("exact annual fee", () => {
  it.each(["0.01", "123", "123.4", "123.45", " 123.45 ", "90071992547409.93", "9999999999999999.99"])("accepts exact amount %s", value => {
    expect(isValidTuitionFeeAmount(value)).toBe(true);
  });
  it.each(["123.456", "123.450", "0", "0.00", "-1", "1e3", "+1", "1.", "1,000.00", "Infinity", "NaN", "10000000000000000.00", "", 123.45, null])("rejects %s", value => {
    expect(isValidTuitionFeeAmount(value)).toBe(false);
  });
  it.each(["KU", "AR"])("localizes the validation for %s", language => {
    expect(studentFinanceError(new Error(tuitionFeeAmountError),language,"fallback")).not.toMatch(/fallback|Enter a positive annual fee/);
  });
});
