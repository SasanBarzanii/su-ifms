import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { BudgetManagementRegister } from "./budget-management-panel";

type Props = ComponentProps<typeof BudgetManagementRegister>;
const line: Props["lines"][number] = {
  id: "line-1", financial_year: 2027, account_id: "account-1",
  account_code: "6100", account_name: "Supplies", planned_amount: "123456.78",
};
const defaults: Props = {
  lines: [], loading: false, error: "", canView: true, canEdit: false,
  onRefresh: vi.fn(), onEdit: vi.fn(),
};
function render(overrides: Partial<Props> = {}) {
  return renderToStaticMarkup(createElement(BudgetManagementRegister, { ...defaults, ...overrides }));
}

describe("Budget Management register", () => {
  it("renders exact planned amounts and discloses limits", () => {
    const markup = render({ lines: [line] });
    expect(markup).toContain("Annual Budget Allocations");
    expect(markup).toContain("6100 · Supplies");
    expect(markup).toContain("123456.78");
    expect(markup).toContain("Currency is not yet recorded");
    expect(markup).toContain("does not represent actual expenditure");
  });

  it("shows amount editing only to budget editors", () => {
    expect(render({ lines: [line] })).not.toContain("Edit amount");
    expect(render({ lines: [line], canEdit: true })).toContain("Edit amount");
  });

  it("hides records without budget.view and handles loading and empty states", () => {
    expect(render({ lines: [line], canView: false })).not.toContain("123456.78");
    expect(render({ loading: true })).toContain("Loading budget allocations");
    expect(render()).toContain("No annual budget allocations have been recorded");
  });

  it("renders sanitized error state", () => {
    expect(render({ error: "Unable to load budget allocations." })).toContain('role="alert"');
  });
});
