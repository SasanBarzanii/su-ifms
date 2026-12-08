import { isIsoDate } from "@/src/lib/journal-entry-validation";

export type ExchangeRateInsert = {
  currency_code: string;
  rate_to_iqd: string;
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
    "rate_type",
    "source",
    "effective_date",
  ]);
  if (Object.keys(input).some((field) => !allowedFields.has(field))) {
    return { error: "Unsupported exchange-rate field." };
  }

  if (
    typeof input.currency_code !== "string" ||
    !ISO_CURRENCY_CODE.test(input.currency_code) ||
    input.currency_code === "IQD"
  ) {
    return { error: "A valid non-base currency code is required." };
  }

  // Rates must remain decimal strings across JSON/API boundaries.
  if (
    typeof input.rate_to_iqd !== "string" ||
    !RATE_DECIMAL.test(input.rate_to_iqd) ||
    !/[1-9]/.test(input.rate_to_iqd)
  ) {
    return { error: "Rate to IQD must be a positive decimal string with at most 12 fractional digits." };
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
      rate_to_iqd: input.rate_to_iqd,
      rate_type: input.rate_type.trim(),
      source: input.source.trim(),
      effective_date: input.effective_date,
    },
  };
}
