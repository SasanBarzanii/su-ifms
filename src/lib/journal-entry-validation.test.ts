import { describe, expect, it } from "vitest";
import {
  formatMonetaryAmount,
  formatMonetaryTotal,
  getJournalDraftTotals,
  parseJournalDraftAmount,
  isIsoDateWithinPeriod,
  validateAccountingPeriod,
  validateJournalAccounts,
  validateJournalEntryBody,
} from "./journal-entry-validation";

const ACCOUNT_A = "11111111-1111-4111-8111-111111111111";
const ACCOUNT_B = "22222222-2222-4222-8222-222222222222";
const HEX_ACCOUNT_A = "abcdefab-cdef-4abc-8def-abcdefabcdef";
const HEX_ACCOUNT_B = "abcdefcd-abcd-4abc-8def-abcdefabcdef";

describe("formatMonetaryAmount", () => {
  it("preserves exact cents for large database decimal strings", () => {
    expect(formatMonetaryAmount("90071992547409.93")).toBe(
      "90,071,992,547,409.93"
    );
    expect(formatMonetaryAmount("90071992547409.94")).toBe(
      "90,071,992,547,409.94"
    );
    expect(formatMonetaryAmount("999999999999999999.99")).toBe(
      "999,999,999,999,999,999.99"
    );
  });

  it("fails safely for unsafe JavaScript numbers and out-of-range values", () => {
    const roundedDatabaseValue = Number("90071992547409.93");
    expect(roundedDatabaseValue).toBe(90071992547409.94);
    expect(formatMonetaryAmount(roundedDatabaseValue)).toBeNull();
    expect(formatMonetaryAmount("1000000000000000000.00")).toBeNull();
  });
});

describe("formatMonetaryTotal", () => {
  it("preserves the exact total for the verified three-line example", () => {
    expect(
      formatMonetaryTotal([
        "9706433954845.56",
        "9589151670551.32",
        "7424094318592.92",
      ])
    ).toBe("26,719,679,943,989.80");
  });

  it("preserves cents when numeric inputs carry across whole units", () => {
    expect(formatMonetaryTotal([0.1, 0.2, "0.70"])).toBe("1.00");
    expect(formatMonetaryTotal(["999999999999.99", "0.01"])).toBe(
      "1,000,000,000,000.00"
    );
    expect(formatMonetaryTotal(["90071992547409.93", "0.01"])).toBe(
      "90,071,992,547,409.94"
    );
  });

  it("returns an explicit failure for malformed amounts", () => {
    expect(formatMonetaryTotal(["10.001"])).toBeNull();
  });

  it("fails safely when a large database value arrives as an unsafe number", () => {
    expect(formatMonetaryTotal([90071992547409.94, "1.00"])).toBeNull();
  });
});

function validBody(overrides: Record<string, unknown> = {}) {
  return {
    entry_date: "2026-03-15",
    description: "Test journal",
    reference_number: null,
    accounting_period_id: null,
    lines: [
      { account_id: ACCOUNT_A, debit: "100.25", credit: 0, description: null },
      { account_id: ACCOUNT_B, debit: 0, credit: "100.25", description: null },
    ],
    ...overrides,
  };
}

describe("journal draft exact totals", () => {
  it("agrees with server validation on large balanced totals composed of unequal line amounts", () => {
    const lines = [
      { debit: "9706433954845.56", credit: "" },
      { debit: "9589151670551.32", credit: "0" },
      { debit: "7424094318592.92", credit: "" },
      { debit: "", credit: "26719679943989.80" },
    ];
    expect(getJournalDraftTotals(lines)).toEqual({
      totalDebit: "26,719,679,943,989.80",
      totalCredit: "26,719,679,943,989.80",
      balanced: true,
    });
    const wireLines = lines.map(line => ({
      account_id: ACCOUNT_A,
      debit: parseJournalDraftAmount(line.debit)?.decimal,
      credit: parseJournalDraftAmount(line.credit)?.decimal,
    }));
    expect(validateJournalEntryBody(validBody({ lines: wireLines })).error).toBeUndefined();
    expect(getJournalDraftTotals([...lines.slice(0, 3), { debit: "", credit: "26719679943989.81" }]).balanced).toBe(false);
  });

  it("preserves exact amounts as strings and rejects unsafe or malformed inputs", () => {
    expect(parseJournalDraftAmount("00015.2")).toEqual({ cents: "1520", decimal: "15.20" });
    expect(parseJournalDraftAmount("")).toEqual({ cents: "0", decimal: "0.00" });
    for (const amount of ["-1", "10.001", "2e3", "70368744177664.00", "abc"]) {
      expect(parseJournalDraftAmount(amount)).toBeNull();
      expect(getJournalDraftTotals([{ debit: amount, credit: "0" }])).toMatchObject({
        totalDebit: null, totalCredit: "0.00", balanced: false,
      });
    }
    expect(getJournalDraftTotals([{ debit: "", credit: "" }]).balanced).toBe(false);
  });
});

describe("validateJournalEntryBody", () => {
  it("accepts balanced two-line journal entries", () => {
    const result = validateJournalEntryBody(validBody());

    expect(result.error).toBeUndefined();
    expect(result.data?.lines[0].debit).toBe(100.25);
    expect(result.data?.lines[1].credit).toBe(100.25);
  });

  it("normalizes uppercase account UUIDs before lookup", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          {
            account_id: HEX_ACCOUNT_A.toUpperCase(),
            debit: "100.25",
            credit: 0,
          },
          {
            account_id: HEX_ACCOUNT_B.toUpperCase(),
            debit: 0,
            credit: "100.25",
          },
        ],
      })
    );

    expect(result.data?.lines.map((line) => line.account_id)).toEqual([
      HEX_ACCOUNT_A,
      HEX_ACCOUNT_B,
    ]);
    expect(
      validateJournalAccounts(
        [HEX_ACCOUNT_A.toUpperCase(), HEX_ACCOUNT_B.toUpperCase()],
        [
          { id: HEX_ACCOUNT_A, is_active: true, is_postable: true },
          { id: HEX_ACCOUNT_B, is_active: true, is_postable: true },
        ]
      )
    ).toBeNull();
    expect(
      validateJournalAccounts(
        [HEX_ACCOUNT_A],
        [{ id: HEX_ACCOUNT_A.toUpperCase(), is_active: true, is_postable: true }]
      )
    ).toBeNull();
  });

  it("preserves cents at the maximum JSON-safe monetary amount", () => {
    const maximumAmount = "70368744177663.99";
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: ACCOUNT_A, debit: maximumAmount, credit: 0 },
          { account_id: ACCOUNT_B, debit: 0, credit: maximumAmount },
        ],
      })
    );

    expect(result.error).toBeUndefined();
    expect(JSON.stringify(result.data?.lines[0].debit)).toBe(
      "70368744177663.99"
    );
    expect(JSON.stringify(result.data?.lines[1].credit)).toBe(
      "70368744177663.99"
    );
  });

  it("rejects the next cent beyond the JSON-safe monetary limit", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: ACCOUNT_A, debit: "70368744177664.00", credit: 0 },
          { account_id: ACCOUNT_B, debit: 0, credit: "70368744177664.00" },
        ],
      })
    );

    expect(result.error).toContain("amounts must be valid numbers");
  });

  it("requires at least two lines", () => {
    const result = validateJournalEntryBody(
      validBody({ lines: [validBody().lines[0]] })
    );

    expect(result.error).toBe("At least two valid journal lines are required.");
  });

  it("rejects malformed line structures", () => {
    const result = validateJournalEntryBody(validBody({ lines: [null, {}] }));

    expect(result.error).toBe("Journal line 1 is invalid.");
  });

  it("rejects invalid account IDs", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: "not-a-uuid", debit: 10, credit: 0 },
          { account_id: ACCOUNT_B, debit: 0, credit: 10 },
        ],
      })
    );

    expect(result.error).toBe("Journal line 1 has an invalid account ID.");
  });

  it("rejects more than two decimal places", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: ACCOUNT_A, debit: "10.001", credit: 0 },
          { account_id: ACCOUNT_B, debit: 0, credit: "10.001" },
        ],
      })
    );

    expect(result.error).toContain("no more than two decimal places");
  });

  it("rejects negative, nonnumeric, and zero values", () => {
    expect(
      validateJournalEntryBody(
        validBody({
          lines: [
            { account_id: ACCOUNT_A, debit: "-1", credit: 0 },
            { account_id: ACCOUNT_B, debit: 0, credit: "-1" },
          ],
        })
      ).error
    ).toContain("valid numbers");

    expect(
      validateJournalEntryBody(
        validBody({
          lines: [
            { account_id: ACCOUNT_A, debit: "abc", credit: 0 },
            { account_id: ACCOUNT_B, debit: 0, credit: 10 },
          ],
        })
      ).error
    ).toContain("valid numbers");

    expect(
      validateJournalEntryBody(
        validBody({
          lines: [
            { account_id: ACCOUNT_A, debit: 0, credit: 0 },
            { account_id: ACCOUNT_B, debit: 0, credit: 10 },
          ],
        })
      ).error
    ).toContain("but not both or neither");
  });

  it("rejects lines containing both debit and credit", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: ACCOUNT_A, debit: 10, credit: 10 },
          { account_id: ACCOUNT_B, debit: 0, credit: 20 },
        ],
      })
    );

    expect(result.error).toContain("but not both or neither");
  });

  it("rejects unbalanced totals", () => {
    const result = validateJournalEntryBody(
      validBody({
        lines: [
          { account_id: ACCOUNT_A, debit: 10, credit: 0 },
          { account_id: ACCOUNT_B, debit: 0, credit: 9 },
        ],
      })
    );

    expect(result.error).toBe(
      "Total debits must equal total credits and be greater than zero."
    );
  });

  it("rejects invalid calendar dates", () => {
    expect(
      validateJournalEntryBody(validBody({ entry_date: "2026-02-30" })).error
    ).toBe("A valid journal date is required.");
  });

  it("normalizes description and reference fields", () => {
    const result = validateJournalEntryBody(
      validBody({
        description: "  Test journal  ",
        reference_number: "  REF-100  ",
      })
    );

    expect(result.data?.description).toBe("Test journal");
    expect(result.data?.reference_number).toBe("REF-100");
  });
});

describe("isIsoDateWithinPeriod", () => {
  it("accepts a date inside an open period range", () => {
    expect(
      isIsoDateWithinPeriod("2026-03-15", "2026-03-01", "2026-03-31")
    ).toBe(true);
  });

  it("rejects dates outside the period range", () => {
    expect(
      isIsoDateWithinPeriod("2026-04-01", "2026-03-01", "2026-03-31")
    ).toBe(false);
  });

  it("rejects malformed period boundaries", () => {
    expect(
      isIsoDateWithinPeriod("2026-03-15", "2026-02-30", "2026-03-31")
    ).toBe(false);
  });
});

describe("validateJournalAccounts", () => {
  it("accepts active, postable referenced accounts", () => {
    expect(
      validateJournalAccounts(
        [ACCOUNT_A, ACCOUNT_B],
        [
          { id: ACCOUNT_A, is_active: true, is_postable: true },
          { id: ACCOUNT_B, is_active: true, is_postable: true },
        ]
      )
    ).toBeNull();
  });

  it("rejects missing accounts", () => {
    expect(
      validateJournalAccounts(
        [ACCOUNT_A],
        []
      )
    ).toBe("One or more journal accounts do not exist.");
  });

  it("rejects inactive or non-postable accounts", () => {
    expect(
      validateJournalAccounts(
        [ACCOUNT_A],
        [{ id: ACCOUNT_A, is_active: false, is_postable: true }]
      )
    ).toBe("Every journal account must be active and postable.");

    expect(
      validateJournalAccounts(
        [ACCOUNT_A],
        [{ id: ACCOUNT_A, is_active: true, is_postable: false }]
      )
    ).toBe("Every journal account must be active and postable.");
  });
});

describe("validateAccountingPeriod", () => {
  const openPeriod = {
    status: "open",
    start_date: "2026-03-01",
    end_date: "2026-03-31",
  };

  it("accepts an open period containing the journal date", () => {
    expect(
      validateAccountingPeriod("2026-03-15", openPeriod)
    ).toBeNull();
  });

  it("rejects a missing period", () => {
    expect(validateAccountingPeriod("2026-03-15", null)).toBe(
      "The selected accounting period does not exist."
    );
  });

  it("rejects a closed period", () => {
    expect(
      validateAccountingPeriod("2026-03-15", {
        ...openPeriod,
        status: "closed",
      })
    ).toBe("The selected accounting period must be open.");
  });

  it("rejects a journal date outside the period", () => {
    expect(
      validateAccountingPeriod("2026-04-01", openPeriod)
    ).toBe(
      "The journal date must fall within the selected accounting period."
    );
  });
});
