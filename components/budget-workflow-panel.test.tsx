import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
const { state } = vi.hoisted(() => ({ state: { values: [] as unknown[], index: 0 } }));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return { ...actual, useState: (initial: unknown) => [state.index < state.values.length ? state.values[state.index++] : initial, vi.fn()], useEffect: () => {} };
});
import BudgetWorkflowPanel from "./budget-workflow-panel";
const registry = {
  actor: "maker", allocations: [], currency_options: ["USD"], units: [],
  requests: [{ id: "request", action: "allocate", effective_date: "2026-12-01", reference: "TEST", approval_action: "approve", decision: null, created_by: "other", policy_version: 1, account_code: "100", amount: "10", currency: "IQD" }], events: [],
};
function render(year: string, activeYear: string, date = "2026-12-01", policy?: Record<string, unknown>, currency = "", language = "EN") {
  state.index = 0;
  state.values = [year, activeYear, 1, registry, [], date, policy, "", currency, "allocate", false, ""];
  return renderToStaticMarkup(createElement(BudgetWorkflowPanel, { language, permissions: ["budget.view", "budget.edit", "budget.approve"] }));
}
describe("Budget transaction UI effective context", () => {
  it("shows the loaded year and suppresses creation and decisions while another year is typed", () => {
    const stale = render("2027", "2026");
    expect(stale).toContain("Loaded fiscal year: <bdi>2026</bdi>");
    expect(stale).toContain("Load the selected fiscal year before making changes.");
    expect(stale).not.toContain("Submit request");
    expect(stale).not.toContain("Decision reference");
  });
  it("shows only options returned for the selected transaction date, not today's options", () => {
    const result = render("2026", "2026", "2026-12-01", {
      effective_date: "2026-12-01", currency_options: ["IQD"], allocation_scope: "account", policy_version: 1,
    }, "IQD");
    expect(result).toContain('value="IQD" selected=""');
    expect(result).not.toContain('value="USD"');
    expect(result).toContain("Policy version: 1");
    expect(result).toContain("Submit request");
    expect(result).toContain("Decision reference");
  });
  it("ignores a delayed policy response for another date and disables submission", () => {
    const result = render("2026", "2026", "2026-12-02", {
      effective_date: "2026-12-01", currency_options: ["IQD"], allocation_scope: "account", policy_version: 1,
    }, "IQD");
    expect(result).not.toContain('value="IQD"');
    expect(result).toContain("Loading effective policy");
    expect(result).toMatch(/<button[^>]*disabled=""[^>]*>Submit request<\/button>/);
  });
  it("localizes the stale-year warning and preserves RTL", () => {
    for (const language of ["KU", "AR"]) {
      const result = render("2027", "2026", "", undefined, "", language);
      expect(result).toContain('dir="rtl"');
      expect(result).not.toContain("Load the selected fiscal year");
      expect(result).not.toContain("Submit request");
      expect(result).toContain("<bdi>2026</bdi>");
    }
  });
});
