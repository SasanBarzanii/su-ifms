import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { payrollCopy, payrollDynamicCopy } from "@/src/lib/payroll-ui-copy";
import { PayrollFinance } from "./payroll-panel";

const hooks = vi.hoisted(() => ({ states: [] as unknown[], cursor: 0 }));
vi.mock("react", async original => ({
  ...await original<typeof import("react")>(),
  useState: (initial: unknown) => {
    const index = hooks.cursor++;
    return [index < hooks.states.length ? hooks.states[index] : initial, vi.fn()];
  },
  useEffect: vi.fn(),
}));

const run = "synthetic-run";
const key = JSON.stringify([run, 0]);
const languages = ["EN", "KU", "AR"] as const;
type Language = typeof languages[number];
function render(language: Language, states: unknown[]) {
  hooks.states = states;
  hooks.cursor = 0;
  return renderToStaticMarkup(createElement(PayrollFinance, {
    run,
    t: name => payrollCopy(language, name),
    translate: (name, fallback) => payrollDynamicCopy(language, name, fallback),
    busy: false,
    beginWrite: () => false,
    endWrite: () => {},
  }));
}

describe("Payroll accounting and budget reconciliation read state", () => {
  for (const lang of languages) {
    it(`does not report empty reconciliation data until the current read succeeds (${lang})`, () => {
      const loaded = { key, data: { events: [], budget: [], can_generate: false } };
      const pending = render(lang, [undefined, undefined, "", "", 0]);
      expect(pending).toContain(payrollCopy(lang, "loading"));
      expect(pending).not.toContain(payrollCopy(lang, "noData"));
      const stale = render(lang, [loaded, undefined, "", "", 1]);
      expect(stale).toContain(payrollCopy(lang, "loading"));
      expect(stale).not.toContain(payrollCopy(lang, "noData"));
      const empty = render(lang, [loaded, undefined, "", "", 0]);
      expect(empty).not.toContain(payrollCopy(lang, "loading"));
      expect(empty.split(payrollCopy(lang, "noData"))).toHaveLength(3);
    });

    it(`shows a localized read failure and retry but no false-empty data (${lang})`, () => {
      const loaded = { key, data: { events: [{ id: "stale", amount: "42.00" }], budget: [] } };
      const failed = render(lang, [loaded, key, "payroll_finance_failure", "", 0]);
      expect(failed).toContain('role="alert"');
      expect(failed).toContain(payrollDynamicCopy(lang, "payroll_finance_failure", "payroll_failed"));
      expect(failed).toContain(payrollCopy(lang, "load"));
      expect(failed).not.toContain(payrollCopy(lang, "noData"));
      expect(failed).not.toContain(payrollCopy(lang, "loading"));
      expect(failed).not.toContain("42.00");
    });
  }

  it("renders exact financial and budget records after the current successful load", () => {
    const loaded = {
      key,
      data: {
        events: [{ id: "event", kind: "payroll_accrual", event_date: "2026-12-31", amount: "16050000.00", currency: "IQD", status: "posted", journal_id: "journal" }],
        budget: [{ id: "budget", account_id: "expense-account", allocation_id: "allocation", amount: "16050000.00", currency: "IQD", spend_id: "spend" }],
        can_generate: false,
      },
    };
    const html = render("EN", [loaded, undefined, "", "", 0]);
    expect(html).toContain("16050000.00 IQD");
    expect(html).toContain("journal");
    expect(html).toContain("allocation");
    expect(html).not.toContain(payrollCopy("EN", "noData"));
    expect(html).not.toContain(payrollCopy("EN", "loading"));
  });
});
