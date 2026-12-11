import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { PlannedBudgetRegister } from "./planned-budget-panel";

type Props = ComponentProps<typeof PlannedBudgetRegister>;
const row: Props["lines"][number] = {
  id: "line-1", financial_year: 2099, account_id: "account-1",
  account_code: "B-01", account_name: "Planned account", planned_amount: "123.45",
};
const defaults: Props = { lines: [], loading: false, error: "", canView: true, onFilter: vi.fn() };
function render(overrides: Partial<Props> = {}) {
  return renderToStaticMarkup(createElement(PlannedBudgetRegister, { ...defaults, ...overrides }));
}

describe("Planned Budget register", () => {
  it("labels rows as planned and distinguishes the other financial states", () => {
    const markup = render({ lines: [row] });
    expect(markup).toContain("Planned Budget");
    expect(markup).toContain("B-01 · Planned account");
    expect(markup).toContain("123.45");
    expect(markup).toContain("does not show availability");
    expect(markup).not.toContain("Available Budget");
  });

  it("shows a permission-aware state without exposing records", () => {
    const markup = render({ canView: false, lines: [row] });
    expect(markup).toContain("does not have budget.view permission");
    expect(markup).not.toContain("123.45");
  });

  it("shows loading, empty, error, and account-label fallback states", () => {
    expect(render({ loading: true })).toContain("Loading planned budget rows");
    expect(render()).toContain("No planned budget rows found.");
    expect(render({ error: "Unable to load planned budget rows." })).toContain('role="alert"');
    expect(render({ lines: [{ ...row, account_code: null, account_name: null }] })).toContain("Account account-1");
  });
});
