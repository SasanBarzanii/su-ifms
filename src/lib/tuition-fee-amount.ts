/** Exact positive numeric(18,2) input; do not convert monetary strings to Number. */
export const tuitionFeeAmountError = "Enter a positive annual fee with at most 16 integral digits and two decimal places.";

export function isValidTuitionFeeAmount(value: unknown): value is string {
  return typeof value === "string" && /^\d{1,16}(\.\d{1,2})?$/.test(value.trim()) && /[1-9]/.test(value);
}
