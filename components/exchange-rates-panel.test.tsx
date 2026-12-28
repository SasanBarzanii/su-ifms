import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import { ExchangeRatesRegister } from "./exchange-rates-panel";

const { locale } = vi.hoisted(() => ({locale: {current: "EN" as "EN" | "KU" | "AR"}}));
vi.mock("./brand-experience", async importOriginal => ({
  ...await importOriginal<typeof import("./brand-experience")>(),
  useBrandLanguage: () => locale.current,
}));
afterEach(() => { locale.current = "EN"; });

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

  it("never presents stale records, totals or pagination as current during a read failure or refresh", () => {
    const previous = { rates: [rate], pagination: {page: 1, page_size: 50, total: 100, has_more: true}, onPage: vi.fn(), onFilter: vi.fn(), onRetry: vi.fn() };
    const failure = render({ ...previous, readError: "Unable to load exchange-rate records." });
    expect(failure).toContain('role="alert"');
    expect(failure).toContain("Retry");
    expect(failure).not.toContain("Synthetic source");
    expect(failure).not.toContain("Matching records");
    expect(failure).not.toContain("Rows on this page:");
    expect(failure).not.toContain("No exchange-rate records found.");
    const pending = render({ ...previous, loading: true });
    expect(pending).not.toContain("Synthetic source");
    expect(pending).not.toContain("Matching records");
  });

  it.each([
    ["KU", "نەتوانرا تۆمارەکانی نرخی دراو بار بکرێن.", "هەوڵدانەوە"],
    ["AR", "تعذّر تحميل سجلات أسعار الصرف.", "إعادة المحاولة"],
  ] as const)("renders localized %s read failure and retry", (language, failure, retry) => {
    locale.current = language;
    const result = render({ readError: "Unable to load exchange-rate records.", onRetry: vi.fn() });
    expect(result).toContain(failure);
    expect(result).toContain(retry);
    expect(result).not.toContain("Unable to load exchange-rate records.");
  });

  it("renders loading, empty, and error states", () => {
    expect(render({ loading: true })).toContain("Loading exchange-rate records");
    expect(render()).toContain("No exchange-rate records found.");
    expect(render({ error: "Unable to load." })).toContain('role="alert"');
  });
});
