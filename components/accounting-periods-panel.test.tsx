import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { AccountingPeriodRegister } from "./accounting-periods-panel";

describe("Accounting Period register display", () => {
  it("renders the empty state when no periods are available", () => {
    const markup = renderToStaticMarkup(
      createElement(AccountingPeriodRegister, {
        periods: [],
        loading: false,
        error: "",
      })
    );

    expect(markup).toContain("No accounting periods are available.");
  });

  it("renders the verified period statuses in the register", () => {
    const markup = renderToStaticMarkup(
      createElement(AccountingPeriodRegister, {
        periods: [
          {
            id: "open",
            period_name: "Open period",
            financial_year: 2026,
            start_date: "2026-03-01",
            end_date: "2026-03-31",
            status: "open",
          },
          {
            id: "closed",
            period_name: "Closed period",
            financial_year: 2026,
            start_date: "2026-02-01",
            end_date: "2026-02-28",
            status: "closed",
          },
          {
            id: "locked",
            period_name: "Locked period",
            financial_year: 2026,
            start_date: "2026-01-01",
            end_date: "2026-01-31",
            status: "locked",
          },
        ],
        loading: false,
        error: "",
      })
    );

    expect(markup).toContain("Open period");
    expect(markup).toContain("Closed period");
    expect(markup).toContain("Locked period");
    expect(markup).toContain("open");
    expect(markup).toContain("closed");
    expect(markup).toContain("locked");
  });
});
