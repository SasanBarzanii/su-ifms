import { isIsoDate } from "@/src/lib/journal-entry-validation";

export type ExchangeRateInsert = {
  currency_code: string;
  rate_to_iqd?: string;
  target_currency_code?: string;
  conversion_rate?: string;
  rate_type: string;
  source: string;
  effective_date: string;
};

type ValidationResult =
  | { data: ExchangeRateInsert; error?: undefined }
  | { data?: undefined; error: string };

const ISO_CURRENCY_CODE = /^[A-Z]{3}$/;
// numeric(24,12) leaves twelve integer and twelve fractional digits.
const RATE_DECIMAL = /^(?:0|[1-9]\d{0,11})(?:\.\d{1,12})?$/;

export function validateExchangeRateInsert(body: unknown): ValidationResult {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return { error: "Invalid exchange-rate request body." };
  }

  const input = body as Record<string, unknown>;
  const allowedFields = new Set([
    "currency_code",
    "rate_to_iqd",
    "target_currency_code",
    "conversion_rate",
    "rate_type",
    "source",
    "effective_date",
  ]);
  if (Object.keys(input).some((field) => !allowedFields.has(field))) {
    return { error: "Unsupported exchange-rate field." };
  }

  const legacy = !Object.hasOwn(input,"target_currency_code") && !Object.hasOwn(input,"conversion_rate");
  const target = legacy ? "IQD" : input.target_currency_code;
  const value = legacy ? input.rate_to_iqd : input.conversion_rate;
  if (typeof input.currency_code !== "string" || !ISO_CURRENCY_CODE.test(input.currency_code) ||
      typeof target !== "string" || !ISO_CURRENCY_CODE.test(target) || input.currency_code === target ||
      (!legacy && Object.hasOwn(input,"rate_to_iqd"))) {
    return { error: "Choose two different valid currency codes." };
  }
  // Rates must remain decimal strings across JSON/API boundaries.
  if (typeof value !== "string" || !RATE_DECIMAL.test(value) || !/[1-9]/.test(value)) {
    return { error: "The conversion rate must be a positive decimal string with at most 12 fractional digits." };
  }

  if (typeof input.rate_type !== "string" || !input.rate_type.trim()) {
    return { error: "Rate type is required." };
  }
  if (typeof input.source !== "string" || !input.source.trim()) {
    return { error: "Rate source is required." };
  }
  if (
    typeof input.effective_date !== "string" ||
    !isIsoDate(input.effective_date)
  ) {
    return { error: "A valid effective date is required." };
  }

  return {
    data: {
      currency_code: input.currency_code,
      ...(legacy ? {rate_to_iqd:value} : target==="IQD"
        ? {target_currency_code:target,rate_to_iqd:value} : {target_currency_code:target,conversion_rate:value}),
      rate_type: input.rate_type.trim(),
      source: input.source.trim(),
      effective_date: input.effective_date,
    },
  };
}
