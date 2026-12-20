import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { ProcurementRegister } from "./procurement-panel";

type Props = ComponentProps<typeof ProcurementRegister>;
const supplier = { id: "supplier-1", supplier_code: "SUP-1", supplier_name: "Northwind", is_active: true };
const order = { id: "po-1", po_number: "PO-1", supplier_id: "supplier-1", order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods", status: "draft", description: null };
const defaults: Props = {
  suppliers: [], purchaseOrders: [], loading: false, error: "", success: "", submitting: null, canCreate: false,
  onCreateSupplier: vi.fn(), onCreatePurchaseOrder: vi.fn(), policyOptions: {}, policyLoading: false, policyDate: "2026-12-20", onPolicyDateChange: vi.fn(),
};
function render(overrides: Partial<Props> = {}) {
  return renderToStaticMarkup(createElement(ProcurementRegister, { ...defaults, ...overrides }));
}

describe("Procurement register", () => {
  it("shows register rows with supplier names and order status", () => {
    const storedApprovedValue = { ...order, id: "po-2", po_number: "PO-2", status: "approved" };
    const markup = render({ suppliers: [supplier], purchaseOrders: [order, storedApprovedValue] });
    expect(markup).toContain("Northwind");
    expect(markup).toContain("PO-1");
    expect(markup).toContain("draft · not approved");
    expect(markup).toContain("stored value: approved");
    expect(markup).toContain("Stored status");
    expect(markup).toContain('aria-label="Search suppliers"');
    expect(markup).toContain('aria-label="Filter purchase orders by status"');
    expect(markup).toContain("Status counts in these rows");
  });

  it("hides creation forms for view-only users", () => {
    const markup = render({ suppliers: [supplier] });
    expect(markup).not.toContain("Add supplier");
    expect(markup).not.toContain("Create draft purchase order");
  });

  it("shows creation forms for procurement creators without status input", () => {
    const markup = render({ canCreate: true, suppliers: [supplier], policyOptions: { procurement_methods: [{ value: "open_tender" }], purchasing_categories: [{ value: "goods" }], currencies: [{ value: "IQD", label: "Iraqi Dinar" }] } });
    expect(markup).toContain("Add supplier");
    expect(markup).toContain("Create draft purchase order");
    expect(markup).toContain("open_tender");
    expect(markup).toContain("goods");
    expect(markup).toContain("New purchase orders are created as draft.");
    expect(markup).not.toContain('name="status"');
    expect(markup).toContain("Select a configured currency");
    expect(markup).toContain('name="currency_code"');
    expect(markup).toContain('maxLength="2000"');
  });

  it("shows creation progress, disables duplicate submission, and announces success", () => {
    const markup = render({ canCreate: true, suppliers: [supplier], submitting: "purchase-order", success: "Supplier created successfully." });
    expect(markup).toContain("Creating purchase order...");
    expect(markup).toContain("disabled");
    expect(markup).toContain('role="status"');
    expect(markup).toContain("Supplier created successfully.");
  });

  it("renders loading, empty, and error states", () => {
    expect(render({ loading: true })).toContain("Loading suppliers");
    expect(render()).toContain("No suppliers found.");
    expect(render({ error: "Unable to load procurement records." })).toContain('role="alert"');
  });
});
