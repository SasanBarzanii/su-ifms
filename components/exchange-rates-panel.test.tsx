import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { ExchangeRatesRegister } from "./exchange-rates-panel";

type Props = ComponentProps<typeof ExchangeRatesRegister>;
const currency = { currency_code: "USD", currency_name: "US Dollar" };
const rate = {
  id: "rate-1", currency_code: "USD", rate_to_iqd: "1310.123456789012",
  rate_type: "reference", source: "Synthetic source", effective_date: "2026-12-08",
  created_by: "synthetic-user-id", created_at: "2026-12-08T00:00:00Z",
};
const defaults: Props = {
  currencies: [], rates: [], loading: false, error: "", canManage: false,
  onCreate: vi.fn(),
};
function render(overrides: Partial<Props> = {}) {
  return renderToStaticMarkup(createElement(ExchangeRatesRegister, { ...defaults, ...overrides }));
}

describe("Exchange-rate registry panel", () => {
  it("displays recorded source data without implying a selected rate", () => {
    const markup = render({ currencies: [currency], rates: [rate] });
    expect(markup).toContain("1310.123456789012");
    expect(markup).toContain("Synthetic source");
    expect(markup).toContain("synthetic-user-id");
    expect(markup).toContain("Source records only.");
    expect(markup).toContain('aria-label="Filter exchange-rate records by currency"');
    expect(markup).not.toMatch(/\b(current|approved|operational rate)\b/i);
  });

  it("lets rate managers pick either direction explicitly without defaulting a base", () => {
    const markup = render({ currencies: [
      { currency_code: "IQD", currency_name: "Iraqi Dinar" }, currency,
    ], canManage: true });
    expect(markup).toContain("Record exchange-rate source");
    const recordCurrencyOptions = markup.match(/<select name="currency_code"[^>]*>(.*?)<\/select>/)?.[1] ?? "";
    expect(recordCurrencyOptions).toContain('value="USD"');
    expect(recordCurrencyOptions).toContain('value="IQD"');
    expect(recordCurrencyOptions).toContain('<option value="" selected="">');
    expect(markup).toContain('name="target_currency_code"');
    expect(markup).toContain('name="conversion_rate"');
    expect(markup).toContain('aria-label="Filter exchange-rate records by currency"');
    expect(render({ currencies: [currency] })).not.toContain("Record exchange-rate source");
  });

  it("renders loading, empty, and error states", () => {
    expect(render({ loading: true })).toContain("Loading exchange-rate records");
    expect(render()).toContain("No exchange-rate records found.");
    expect(render({ error: "Unable to load." })).toContain('role="alert"');
  });
});
