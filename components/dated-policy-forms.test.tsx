import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import HrLeaveBalancesPanel from "./hr-leave-balances-panel";
import ExpensesPanel from "./expenses-panel";

const { fixture, policyByDate } = vi.hoisted(() => ({
  fixture: { values: [] as unknown[], setters: [] as ReturnType<typeof vi.fn>[], index: 0 },
  policyByDate: vi.fn(),
}));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return {
    ...actual,
    // Arrange only the parent form state; child pickers use their ordinary
    // empty server-render state, so no network or DOM package is required.
    useState: (initial: unknown) => {
      const index = fixture.index++;
      const value = index < fixture.values.length ? fixture.values[index] : typeof initial === "function" ? initial() : initial;
      return [value, fixture.setters[index] ??= vi.fn()];
    },
    useEffect: () => {},
  };
});
vi.mock("@/src/lib/use-dated-policy-options", () => ({ useDatedPolicyOptions: policyByDate }));

const dates = { adjustment: "2026-01-10", accrual: "2026-02-10", carry: "2026-03-10", expiry: "2026-04-10", expense: "2026-05-10", payment: "2026-06-10" };
const leave = (date: string) => ({ leave_type: "leave_" + date, measurement_unit: "unit_" + date });
const leavePolicy = (date: string) => ({ types: [{ value: "leave_" + date }], units: [{ value: "unit_" + date }] });
const expensePolicy = (date: string) => ({
  categories: [{ value: "cat_" + date }], currencies: [{ value: "IQD" }],
  payment_methods: [{ value: "method_" + date }],
  require_supporting_document: date === dates.expense,
});
function arrange(values: unknown[], loadingDate?: string) {
  fixture.values = values; fixture.index = 0; fixture.setters = [];
  policyByDate.mockReset().mockImplementation((endpoint: string, date: string, enabled: boolean) => ({
    options: enabled && date !== loadingDate ? (endpoint.includes("/hr/") ? leavePolicy(date) : expensePolicy(date)) : null,
    loading: enabled && date === loadingDate,
    unavailable: false,
    invalidate: vi.fn(),
  }));
}
function hr(language: "EN" | "KU" | "AR", loadingDate?: string) {
  arrange([
    [], [], [], [], [], [], "",
    { ...leave(dates.adjustment), employee_id: "", adjustment_type: "manual_credit", units: "1", effective_date: dates.adjustment, reason: "synthetic" },
    { ...leave(dates.accrual), period_start: dates.accrual, period_end: dates.accrual, notes: "" },
    { ...leave(dates.carry), period_start: dates.carry, period_end: dates.carry, notes: "" },
    { ...leave(dates.expiry), as_of_date: dates.expiry, notes: "" },
    false,
    { balances: 1, adjustments: 1, accrualBatches: 1, carryForwardBatches: 1, expiryBatches: 1 }, {}, {}, "",
  ], loadingDate);
  return renderToStaticMarkup(<HrLeaveBalancesPanel language={language} permissions={[
    "hr.manage_leave_balances", "hr.manage_leave_accruals", "hr.manage_leave_carry_forward", "hr.manage_leave_expiry"
  ]} />);
}
function expenses(language: "EN" | "KU" | "AR", loadingDate?: string) {
  arrange([
    undefined, { q: "", status: "all", page: "1" }, "", {},
    [], {}, "", false, false, "", "", "", "direct", null,
    { id: "synthetic", currency: "IQD", amount: "1.00", date: dates.payment, method: "method_" + dates.payment, reference: "ref" },
    { reference_number: "ref", category: "cat_" + dates.expense, description: "synthetic", expense_date: dates.expense,
      due_date: "", amount: "1.00", currency_code: "IQD", supplier_id: "", supplier_invoice_number: "", supporting_reference: "ref",
      purchase_order_id: "", budget_allocation_id: "" },
  ], loadingDate);
  return renderToStaticMarkup(<ExpensesPanel language={language} canCreate canPay canSubmit={false} canApprove={false}
    canReject={false} canCancel={false} canViewSuppliers={false} canViewAudit={false} />);
}
const formList = (html: string): string[] => html.match(/<form[^>]*>[\s\S]*?<\/form>/g) ?? [];
const saveDisabled = (html: string) => /<button disabled=""[^>]*>[^<]*<\/button>/.test(html);

describe("Effective-date context of transaction forms", () => {
  it.each(["EN", "KU", "AR"] as const)("keeps all four leave forms scoped to their own dates in %s", language => {
    const html = hr(language);
    const forms = formList(html);
    expect(forms).toHaveLength(4);
    const expected = [dates.adjustment, dates.expiry, dates.carry, dates.accrual];
    expect(policyByDate.mock.calls.map(call => call[1])).toEqual([dates.adjustment, dates.accrual, dates.carry, dates.expiry]);
    expected.forEach((date, index) => {
      expect(forms[index]).toContain('value="leave_' + date + '" selected=""');
      expect(forms[index]).toContain('value="unit_' + date + '" selected=""');
      for (const other of expected.filter(d => d !== date)) expect(forms[index]).not.toContain('value="leave_' + other + '"');
    });
    expect(html).toContain(language === "EN" ? 'dir="ltr"' : 'dir="rtl"');
  });

  it("disables only the loading leave form and removes its old selected options", () => {
    const forms = formList(hr("EN", dates.accrual));
    expect(forms[3]).toContain("Loading approved leave options for this date");
    expect(forms[3]).not.toContain('value="leave_' + dates.accrual + '"');
    expect(saveDisabled(forms[3])).toBe(true);
    expect(forms[0]).toContain('value="leave_' + dates.adjustment + '" selected=""');
    expect(saveDisabled(forms[0])).toBe(false);
  });

  it.each(["EN", "KU", "AR"] as const)("keeps the expense draft category, evidence rule and payment method date-specific in %s", language => {
    const html = expenses(language);
    const [draft, payment] = formList(html);
    expect(policyByDate.mock.calls.map(call => call[1])).toEqual([dates.expense, dates.payment]);
    expect(draft).toContain('value="cat_' + dates.expense + '" selected=""');
    expect(draft).not.toContain('value="cat_' + dates.payment + '"');
    expect(draft).toMatch(/<input[^>]*maxLength="200"[^>]*required=""/i);
    expect(payment).toContain('value="method_' + dates.payment + '" selected=""');
    expect(payment).not.toContain('value="method_' + dates.expense + '"');
    expect(html).toContain(language === "EN" ? 'dir="ltr"' : 'dir="rtl"');
  });

  it("does not expose stale payment methods or disable the unrelated draft while payment policy is loading", () => {
    const [draft, payment] = formList(expenses("EN", dates.payment));
    expect(draft).toContain('value="cat_' + dates.expense + '" selected=""');
    expect(saveDisabled(draft)).toBe(false);
    expect(payment).toContain("Loading approved policy options");
    expect(payment).not.toContain('value="method_' + dates.payment + '"');
    expect(saveDisabled(payment)).toBe(true);
  });
});
