import { describe, expect, it } from "vitest";
import {
  filterExchangeRateRegisterRows,
  filterPurchaseOrderRegisterRows,
  filterSupplierRegisterRows,
} from "./procurement-register";

describe("factual procurement register filters", () => {
  it("searches suppliers by persisted code/name and filters stored active state", () => {
    const rows = [
      { id: "1", supplier_code: "S-1", supplier_name: "Northwind", is_active: true },
      { id: "2", supplier_code: "S-2", supplier_name: "Contoso", is_active: false },
    ];
    expect(filterSupplierRegisterRows(rows, "north", "all").map((row) => row.id)).toEqual(["1"]);
    expect(filterSupplierRegisterRows(rows, "", "inactive").map((row) => row.id)).toEqual(["2"]);
  });

  it("filters POs by persisted values and inclusive ISO date bounds", () => {
    const rows = [
      { id: "1", po_number: "PO-1", supplier_id: "s1", order_date: "2026-12-01", currency_code: "USD", procurement_method: "open_tender", purchasing_category: "goods", status: "draft", description: "Office supplies" },
      { id: "2", po_number: "PO-2", supplier_id: "s2", order_date: "2026-12-31", currency_code: "IQD", procurement_method: null, purchasing_category: null, status: "submitted", description: null },
    ];
    const labels = new Map([["s1", "S1 · Northwind"], ["s2", "S2 · Contoso"]]);
    expect(filterPurchaseOrderRegisterRows(rows, labels, {
      search: "northwind", status: "draft", dateFrom: "2026-12-01", dateTo: "2026-12-01",
    }).map((row) => row.id)).toEqual(["1"]);
    expect(filterPurchaseOrderRegisterRows(rows, labels, {
      search: "", status: "approved", dateFrom: "", dateTo: "",
    })).toEqual([]);
  });

  it("filters rate-source records without selecting or converting a rate", () => {
    const rows = [
      { id: "1", currency_code: "USD", rate_to_iqd: "1500.125", rate_type: "reference", source: "Source A", effective_date: "2026-12-01", created_by: "user-1", created_at: "2026-12-01T00:00:00Z" },
      { id: "2", currency_code: "EUR", rate_to_iqd: "1600.25", rate_type: "reference", source: "Source B", effective_date: "2026-12-15", created_by: "user-2", created_at: "2026-12-15T00:00:00Z" },
    ];
    expect(filterExchangeRateRegisterRows(rows, {
      search: "source a", currency: "USD", effectiveFrom: "2026-12-01", effectiveTo: "2026-12-01",
    }).map((row) => row.id)).toEqual(["1"]);
  });
});
