export const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type ValidatedJournalLine = {
  account_id: string;
  description: string | null;
  debit: number;
  credit: number;
};

export type ValidatedJournalEntry = {
  entry_date: string;
  description: string;
  reference_number: string | null;
  accounting_period_id: string | null;
  lines: ValidatedJournalLine[];
};

type ValidationResult =
  | { data: ValidatedJournalEntry; error?: undefined }
  | { data?: undefined; error: string };

export function isIsoDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;

  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));

  return (
    date.getUTCFullYear() === year &&
    date.getUTCMonth() === month - 1 &&
    date.getUTCDate() === day
  );
}

// Keep dollar values below 2^46 so every cent survives JSON number serialization.
const MAX_SAFE_CENTS = "7036874417766399";
const MAX_NUMERIC_20_2_CENTS = "99999999999999999999";

function normalizeCents(value: string): string {
  const normalized = value.replace(/^0+(?=\d)/, "");
  return normalized || "0";
}

function compareCents(left: string, right: string): number {
  const normalizedLeft = normalizeCents(left);
  const normalizedRight = normalizeCents(right);

  if (normalizedLeft.length !== normalizedRight.length) {
    return normalizedLeft.length < normalizedRight.length ? -1 : 1;
  }

  if (normalizedLeft === normalizedRight) return 0;
  return normalizedLeft < normalizedRight ? -1 : 1;
}

function addCents(left: string, right: string): string {
  let leftIndex = normalizeCents(left).length - 1;
  let rightIndex = normalizeCents(right).length - 1;
  let carry = 0;
  let result = "";

  while (leftIndex >= 0 || rightIndex >= 0 || carry > 0) {
    const leftDigit =
      leftIndex >= 0 ? Number(normalizeCents(left)[leftIndex]) : 0;
    const rightDigit =
      rightIndex >= 0 ? Number(normalizeCents(right)[rightIndex]) : 0;
    const sum = leftDigit + rightDigit + carry;
    result = String(sum % 10) + result;
    carry = Math.floor(sum / 10);
    leftIndex -= 1;
    rightIndex -= 1;
  }

  return normalizeCents(result);
}

function parseDecimalCents(value: unknown): string | null {
  let text: string;
  const isNumber = typeof value === "number";

  if (isNumber) {
    if (!Number.isFinite(value)) return null;
    text = String(value);
  } else if (typeof value === "string") {
    text = value.trim();
  } else {
    return null;
  }

  if (!/^(?:0|[1-9]\d*)(?:\.\d{1,2})?$/.test(text)) {
    return null;
  }

  const [whole, fraction = ""] = text.split(".");
  const cents = normalizeCents(
    `${normalizeCents(whole)}${fraction.padEnd(2, "0")}`
  );

  if (compareCents(cents, MAX_NUMERIC_20_2_CENTS) > 0) return null;
  if (isNumber && compareCents(cents, MAX_SAFE_CENTS) > 0) return null;

  return cents;
}

function parseAmount(value: unknown): string | null {
  const cents = parseDecimalCents(value);

  if (cents === null) return null;
  if (compareCents(cents, MAX_SAFE_CENTS) > 0) return null;

  return cents;
}

export function formatMonetaryTotal(
  amounts: Array<number | string>
): string | null {
  let totalCents = "0";

  for (const amount of amounts) {
    const cents = parseDecimalCents(amount);

    if (cents === null) return null;
    totalCents = addCents(totalCents, cents);
  }

  return formatCents(totalCents);
}

export function formatMonetaryAmount(value: number | string): string | null {
  const cents = parseDecimalCents(value);

  return cents === null ? null : formatCents(cents);
}

function formatCents(cents: string): string {
  const paddedCents = normalizeCents(cents).padStart(3, "0");
  const whole = paddedCents.slice(0, -2);
  const fraction = paddedCents.slice(-2);

  return `${whole.replace(/\B(?=(\d{3})+(?!\d))/g, ",")}.${fraction}`;
}

function centsToNumber(cents: string): number | null {
  const amount = Number(cents) / 100;
  const serializedAmount = JSON.stringify(amount);

  return parseAmount(serializedAmount) === cents ? amount : null;
}

// A blank draft field means zero. Keep the input in decimal text until
// the server validates and converts it; summing IEEE-754 amounts here
// would disagree with the server on large, otherwise valid journals.
export function parseJournalDraftAmount(input: string): { cents: string; decimal: string } | null {
  const text = input.trim() || "0";
  if (!/^\d+(?:\.\d{1,2})?$/.test(text)) return null;

  const cents = parseAmount(text.replace(/^0+(?=\d)/, ""));
  if (cents === null || centsToNumber(cents) === null) return null;
  const padded = cents.padStart(3, "0");
  return { cents, decimal: `${padded.slice(0, -2)}.${padded.slice(-2)}` };
}

export function getJournalDraftTotals(lines: Array<{ debit: string; credit: string }>) {
  let debitCents = "0";
  let creditCents = "0";
  let validDebit = true;
  let validCredit = true;

  for (const line of lines) {
    const debit = parseJournalDraftAmount(line.debit);
    const credit = parseJournalDraftAmount(line.credit);
    if (debit === null) validDebit = false;
    else debitCents = addCents(debitCents, debit.cents);
    if (credit === null) validCredit = false;
    else creditCents = addCents(creditCents, credit.cents);
  }

  return {
    totalDebit: validDebit ? formatCents(debitCents) : null,
    totalCredit: validCredit ? formatCents(creditCents) : null,
    balanced: validDebit && validCredit && debitCents !== "0" && debitCents === creditCents,
  };
}

export function validateJournalEntryBody(body: unknown): ValidationResult {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return { error: "Invalid journal entry request body." };
  }

  const input = body as Record<string, unknown>;
  const entryDate = input.entry_date;
  const description = input.description;
  const referenceNumber = input.reference_number;
  const periodId = input.accounting_period_id;
  const lines = input.lines;

  if (typeof entryDate !== "string" || !isIsoDate(entryDate)) {
    return { error: "A valid journal date is required." };
  }

  if (typeof description !== "string" || !description.trim()) {
    return { error: "A journal description is required." };
  }

  if (
    referenceNumber !== null &&
    referenceNumber !== undefined &&
    typeof referenceNumber !== "string"
  ) {
    return { error: "Invalid reference number." };
  }

  if (
    periodId !== null &&
    periodId !== undefined &&
    (typeof periodId !== "string" || !UUID_REGEX.test(periodId))
  ) {
    return { error: "Invalid accounting period." };
  }

  if (!Array.isArray(lines) || lines.length < 2) {
    return { error: "At least two valid journal lines are required." };
  }

  let totalDebit = "0";
  let totalCredit = "0";
  const validatedLines: ValidatedJournalLine[] = [];

  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index];

    if (!line || typeof line !== "object" || Array.isArray(line)) {
      return { error: `Journal line ${index + 1} is invalid.` };
    }

    const inputLine = line as Record<string, unknown>;
    const accountId = inputLine.account_id;
    const lineDescription = inputLine.description;
    const debit = parseAmount(inputLine.debit);
    const credit = parseAmount(inputLine.credit);

    if (
      typeof accountId !== "string" ||
      !UUID_REGEX.test(accountId)
    ) {
      return { error: `Journal line ${index + 1} has an invalid account ID.` };
    }

    if (
      lineDescription !== null &&
      lineDescription !== undefined &&
      typeof lineDescription !== "string"
    ) {
      return { error: `Journal line ${index + 1} has an invalid description.` };
    }

    if (debit === null || credit === null) {
      return {
        error:
          `Journal line ${index + 1} amounts must be valid numbers with no more than two decimal places.`,
      };
    }

    if (
      (compareCents(debit, "0") > 0 && compareCents(credit, "0") > 0) ||
      (compareCents(debit, "0") === 0 && compareCents(credit, "0") === 0)
    ) {
      return {
        error:
          `Journal line ${index + 1} must contain either a debit or a credit, but not both or neither.`,
      };
    }

    const debitAmount = centsToNumber(debit);
    const creditAmount = centsToNumber(credit);

    if (debitAmount === null || creditAmount === null) {
      return {
        error:
          `Journal line ${index + 1} amounts cannot be represented without losing precision.`,
      };
    }

    totalDebit = addCents(totalDebit, debit);
    totalCredit = addCents(totalCredit, credit);
    validatedLines.push({
      account_id: accountId.toLowerCase(),
      description:
        typeof lineDescription === "string"
          ? lineDescription.trim() || null
          : null,
      debit: debitAmount,
      credit: creditAmount,
    });
  }

  if (
    compareCents(totalDebit, "0") === 0 ||
    compareCents(totalDebit, totalCredit) !== 0
  ) {
    return { error: "Total debits must equal total credits and be greater than zero." };
  }

  return {
    data: {
      entry_date: entryDate,
      description: description.trim(),
      reference_number:
        typeof referenceNumber === "string"
          ? referenceNumber.trim() || null
          : null,
      accounting_period_id:
        typeof periodId === "string" ? periodId : null,
      lines: validatedLines,
    },
  };
}

export function isIsoDateWithinPeriod(
  entryDate: string,
  startDate: string,
  endDate: string
): boolean {
  return (
    isIsoDate(entryDate) &&
    isIsoDate(startDate) &&
    isIsoDate(endDate) &&
    entryDate >= startDate &&
    entryDate <= endDate
  );
}

export function validateJournalAccounts(
  accountIds: string[],
  accounts: Array<{
    id: string;
    is_active: boolean;
    is_postable: boolean;
  }> | null
): string | null {
  const accountsById = new Map(
    (accounts ?? []).map((account) => [account.id.toLowerCase(), account])
  );

  for (const accountId of accountIds) {
    const account = accountsById.get(accountId.toLowerCase());

    if (!account) {
      return "One or more journal accounts do not exist.";
    }

    if (!account.is_active || !account.is_postable) {
      return "Every journal account must be active and postable.";
    }
  }

  return null;
}

export function validateAccountingPeriod(
  entryDate: string,
  period:
    | {
        status: string;
        start_date: string;
        end_date: string;
      }
    | null
): string | null {
  if (!period) {
    return "The selected accounting period does not exist.";
  }

  if (period.status !== "open") {
    return "The selected accounting period must be open.";
  }

  if (!isIsoDateWithinPeriod(entryDate, period.start_date, period.end_date)) {
    return "The journal date must fall within the selected accounting period.";
  }

  return null;
}
