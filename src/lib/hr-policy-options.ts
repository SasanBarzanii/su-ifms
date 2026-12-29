export type HrPolicyOption = {value:string;label?:string;label_en?:string;label_ku?:string;label_ar?:string};

export function normalizeHrOptions<const K extends string>(keys: readonly K[]) {
  return (raw: unknown): Record<K,HrPolicyOption[]> | null => {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
    const data = raw as Record<string, unknown>;
    const result = {} as Record<K,HrPolicyOption[]>;
    for (const key of keys) {
      const entries = data[key];
      if (entries !== undefined && !Array.isArray(entries)) return null;
      const options: HrPolicyOption[] = [];
      for (const entry of entries ?? []) {
        if (!entry || typeof entry !== "object" || Array.isArray(entry) || typeof entry.value !== "string" || !entry.value.trim()) return null;
        const option: HrPolicyOption = {value:entry.value};
        for (const label of ["label","label_en","label_ku","label_ar"] as const) {
          if (typeof entry[label] === "string") option[label] = entry[label];
        }
        options.push(option);
      }
      result[key] = options;
    }
    return result;
  };
}

export const hrPolicyLookupCopy = {
  EN:{loading:"Loading approved options for this date…",unavailable:"Unable to load approved options for this date. Check the date or reload."},
  KU:{loading:"هەڵبژاردە پەسەندکراوەکانی ئەم بەروارە بار دەکرێن…",unavailable:"بارکردنی هەڵبژاردە پەسەندکراوەکانی ئەم بەروارە سەرکەوتوو نەبوو. بەروارەکە بپشکنە یان نوێی بکەرەوە."},
  AR:{loading:"جارٍ تحميل الخيارات المعتمدة لهذا التاريخ…",unavailable:"تعذر تحميل الخيارات المعتمدة لهذا التاريخ. تحقق من التاريخ أو أعد التحميل."},
} as const;
