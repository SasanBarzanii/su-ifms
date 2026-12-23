import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import AttendanceCalculationPreviewPanel from "./attendance-calculation-preview-panel";
import AttendanceHolidayCalendarsPanel from "./attendance-holiday-calendars-panel";
import ExpensesPanel from "./expenses-panel";
import FixedAssetsPanel from "./fixed-assets-panel";
import { ProcurementRegister } from "./procurement-panel";
import { opsError, opsPolicyLabel, opsStatus } from "@/src/lib/operations-copy";
import { payrollDynamicCopy } from "@/src/lib/payroll-ui-copy";

describe.each([
  {
    language: "KU", tag: "ckb",
    assetTitle: "تۆماری موڵکە جێگیرەکان", expenseTitle: "تۆماری خەرجییەکان",
    supplierTitle: "زیادکردنی دابینکەر", draft: "ڕەشنووس",
    configured: "زانیاریی دابینکردن", attendance: "پێشبینینی هەژمارکردنی ئامادەبوون",
  },
  {
    language: "AR", tag: "ar",
    assetTitle: "سجل الأصول الثابتة", expenseTitle: "سجل المصروفات",
    supplierTitle: "إضافة مورد", draft: "مسودة",
    configured: "بيانات التوريد", attendance: "معاينة احتساب الحضور",
  },
] as const)("$tag operations UI", ({ language, tag, assetTitle, expenseTitle, supplierTitle, draft, configured, attendance }) => {
  it("renders localized Procurement forms, readable statuses and saved policy labels with the original submitted codes", () => {
    const markup = renderToStaticMarkup(<ProcurementRegister language={language} suppliers={[
      { id: "s1", supplier_code: "SUP-01", supplier_name: "Actual supplier name", is_active: true },
    ]} purchaseOrders={[
      { id: "order1", po_number: "PO-03", supplier_id: "s1", order_date: "2026-12-01", currency_code: "IQD",
        procurement_method: "supply", purchasing_category: null, status: "draft", description: null },
    ]} loading={false} error="A supplier with this code already exists." success="" canCreate submitting={null}
      policyOptions={{ procurement_methods: [{ value: "supply", label_en: "Procurement details", label_ku: "زانیاریی دابینکردن", label_ar: "بيانات التوريد" }] }}
      policyDate="2026-12-01" policyLoading={false} onCreateSupplier={vi.fn()} onCreatePurchaseOrder={vi.fn()} onPolicyDateChange={vi.fn()} />);
    expect(markup).toContain('dir="rtl"');
    expect(markup).toContain('lang="' + tag + '"');
    expect(markup).toContain(supplierTitle);
    expect(markup).toContain(draft);
    expect(markup).toContain(configured);
    expect(markup).toContain('value="supply"');
    expect(markup).toContain("Actual supplier name");
    expect(markup).toContain("PO-03");
    expect(markup).not.toContain("A supplier with this code already exists.");
    expect(markup).not.toContain("Add supplier");
  });

  it("renders translated Expense and Fixed Assets screens including the permission-denied path", () => {
    const costs = renderToStaticMarkup(<ExpensesPanel language={language} canCreate canSubmit canApprove={false}
      canReject={false} canCancel={false} canPay={false} canViewSuppliers={false} canViewAudit={false} />);
    const assets = (canView: boolean) => renderToStaticMarkup(<FixedAssetsPanel language={language}
      canView={canView} canCreate canEdit={false} canDispose={false} canViewAudit={false} />);
    expect(costs).toContain('dir="rtl"');
    expect(costs).toContain(expenseTitle);
    expect(costs).not.toContain("Create expenditure record");
    expect(costs).not.toContain("Loading expense records");
    expect(assets(true)).toContain(assetTitle);
    expect(assets(true)).not.toContain("Depreciation start date");
    expect(assets(false)).toContain('dir="rtl"');
    expect(assets(false)).not.toContain("assets.view");
    expect(assets(false)).not.toContain('type="submit"');
  });

  it("renders the Attendance help and holiday-calendar permissions without English fallback", () => {
    const preview = renderToStaticMarkup(<AttendanceCalculationPreviewPanel language={language}
      permissions={["hr.view", "attendance.view", "attendance.calculate"]} />);
    expect(preview).toContain('dir="rtl"');
    expect(preview).toContain(attendance);
    expect(preview).not.toContain("Calculations use approved schedules");
    const calendar = renderToStaticMarkup(<AttendanceHolidayCalendarsPanel language={language} permissions={[]} />);
    expect(calendar).not.toContain("You do not have permission");
  });

  it("does not translate unknown saved status values and preserves authored labels without inventing a translation", () => {
    expect(opsStatus(language, "CUSTOM-STATUS")).toBe("CUSTOM-STATUS");
    expect(opsPolicyLabel(language, { value: "rate_code", label: "Institution-owned label" })).toBe("Institution-owned label");
    expect(opsError(language, "Internal upstream failure", "Unable to complete action.")).not.toContain("Internal upstream failure");
    const payrollMessage = payrollDynamicCopy(language, "payroll_finance_open_period");
    expect(payrollMessage).toMatch(/\p{Script=Arabic}/u);
    expect(payrollMessage).not.toBe(payrollDynamicCopy(language, "unknown-failure"));
  });
});
