import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import ExecutiveDashboardPanel from "./executive-dashboard-panel";

const all = [
  "dashboard.view", "accounting.view", "accounting.approve", "budget.view", "reports.view",
  "reports.view_budget", "reports.view_accounting", "expenses.view", "expenses.approve", "expenses.approve_high",
];

describe("Executive Dashboard labels and navigation", () => {
  it("places the permitted overview above the retained ledger and offers module drill-downs", () => {
    const screen = renderToStaticMarkup(<ExecutiveDashboardPanel language="EN" permissions={all} onNavigate={vi.fn()} />);
    expect(screen.indexOf("Executive overview")).toBeLessThan(screen.indexOf("Posted financial activity"));
    for (const item of ["Budget vs actual spending", "Outstanding obligations", "Awaiting review",
      "Open Budgets &amp; Assets", "Open Financial Reports", "Open Journal Entries", "Open Expenses &amp; Suppliers", "Open General Ledger"]) {
      expect(screen).toContain(item);
    }
    expect(screen).toContain('lang="en" dir="ltr"');
    expect(screen).toContain('role="status"');
  });

  it.each([
    ["KU", 'lang="ckb" dir="rtl"', "بودجە و خەرجیی ڕاستەقینە", "پابەندییە ماوەکان", "چاوەڕوانی پێداچوونەوە", "پیشاندانی جوڵە"],
    ["AR", 'lang="ar" dir="rtl"', "الموازنة مقابل الإنفاق الفعلي", "الالتزامات القائمة", "بانتظار المراجعة", "عرض الحركة"],
  ])("renders %s labels and local direction together", (language, dir, budget, obligations, approvals, ledger) => {
    const markup = renderToStaticMarkup(<ExecutiveDashboardPanel language={language} permissions={all} />);
    for (const title of [dir, budget, obligations, approvals, ledger]) expect(markup).toContain(title);
    expect(markup).not.toContain("Executive overview");
    expect(markup).not.toContain("Show activity");
  });

  it("keeps unrelated cards and their controls out of the DOM", () => {
    const markup = renderToStaticMarkup(<ExecutiveDashboardPanel language="EN" permissions={["dashboard.view", "accounting.view"]} onNavigate={vi.fn()} />);
    expect(markup).not.toContain("Budget vs actual spending");
    expect(markup).not.toContain("Outstanding obligations");
    expect(markup).not.toContain("Awaiting review");
    expect(markup).toContain("Posted financial activity");
  });
});
