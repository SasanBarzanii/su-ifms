import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { AccountingPeriodRegister } from "./accounting-periods-panel";

type RegisterProps = ComponentProps<typeof AccountingPeriodRegister>;

const defaultProps: RegisterProps = {
  periods: [],
  loading: false,
  error: "",
  canCreate: false,
  creating: false,
  createError: "",
  createSuccess: "",
  draft: {
    period_name: "",
    financial_year: "",
    period_type: "",
    start_date: "",
    end_date: "",
  },
  onCreate: () => {},
  onDraftChange: () => {},
};

function renderRegister(overrides: Partial<RegisterProps> = {}) {
  return renderToStaticMarkup(
    createElement(AccountingPeriodRegister, {
      ...defaultProps,
      ...overrides,
    })
  );
}

describe("Accounting Period register display", () => {
  it("renders the empty state when no periods are available", () => {
    const markup = renderRegister();

    expect(markup).toContain("No accounting periods are available.");
  });

  it("renders the verified period statuses in the register", () => {
    const markup = renderRegister({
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
    });

    expect(markup).toContain("Open period");
    expect(markup).toContain("Closed period");
    expect(markup).toContain("Locked period");
    expect(markup).toContain("open");
    expect(markup).toContain("closed");
    expect(markup).toContain("locked");
  });

  it("shows creation controls only to users with accounting.create", () => {
    const viewOnlyMarkup = renderRegister();
    const createMarkup = renderRegister({ canCreate: true });

    expect(viewOnlyMarkup).not.toContain("Create Accounting Period");
    expect(createMarkup).toContain("Create Accounting Period");
    expect(createMarkup).toContain("monthly");
    expect(createMarkup).toContain("quarterly");
    expect(createMarkup).toContain("annual");
    expect(createMarkup).not.toContain("closed_by");
    expect(createMarkup).not.toContain("created_by");
  });
});
