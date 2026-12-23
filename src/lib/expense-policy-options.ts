export type ExpensePolicyOption = {
  value: string;
  label?: string;
  label_en?: string;
  label_ku?: string;
  label_ar?: string;
};

export type ExpensePolicyOptions = {
  categories: ExpensePolicyOption[];
  currencies: ExpensePolicyOption[];
  payment_methods: ExpensePolicyOption[];
  require_supporting_document?: boolean;
};

export function emptyExpensePolicyOptions(): ExpensePolicyOptions {
  return { categories: [], currencies: [], payment_methods: [] };
}

function record(input: unknown): input is Record<string, unknown> {
  return typeof input === "object" && input !== null && !Array.isArray(input);
}

/** A successful database lookup returns an empty object when nothing is in force. */
export function normalizeExpensePolicyOptions(input: unknown): ExpensePolicyOptions | null {
  if (input == null) return emptyExpensePolicyOptions();
  if (!record(input)) return null;

  const result = emptyExpensePolicyOptions();
  for (const key of ["categories", "currencies", "payment_methods"] as const) {
    const entries = input[key];
    if (entries == null) continue;
    if (!Array.isArray(entries)) return null;
    for (const item of entries) {
      if (!record(item) || typeof item.value !== "string" || !item.value.trim()) return null;
      const option: ExpensePolicyOption = { value: item.value };
      for (const label of ["label", "label_en", "label_ku", "label_ar"] as const) {
        if (typeof item[label] === "string") option[label] = item[label];
      }
      result[key].push(option);
    }
  }
  if (input.require_supporting_document != null) {
    if (typeof input.require_supporting_document !== "boolean") return null;
    result.require_supporting_document = input.require_supporting_document;
  }
  return result;
}
