import { describe, expect, it } from "vitest";
import { validatePurchaseOrderInsert, validateSupplierInsert } from "./procurement-validation";

const SUPPLIER_ID = "11111111-1111-4111-8111-111111111111";

describe("validateSupplierInsert", () => {
  it("trims required and optional fields and defaults active status at the database", () => {
    expect(validateSupplierInsert({
      supplier_code: " SUP-1 ", supplier_name: " Supplier One ", contact_person: " Contact ",
      email: " person@example.com ", phone: " 123 ", address: " Address ", tax_id: " TAX ",
    })).toEqual({ data: {
      supplier_code: "SUP-1", supplier_name: "Supplier One", contact_person: "Contact",
      email: "person@example.com", phone: "123", address: "Address", tax_id: "TAX",
    } });
  });

  it("allows omitted nullable contact fields", () => {
    expect(validateSupplierInsert({ supplier_code: "S", supplier_name: "Supplier" }).data)
      .toMatchObject({ contact_person: null, email: null, phone: null, address: null, tax_id: null });
  });

  it.each([
    ["empty body", {}],
    ["blank code", { supplier_code: "  ", supplier_name: "Supplier" }],
    ["blank name", { supplier_code: "S", supplier_name: "  " }],
    ["overlong code", { supplier_code: "x".repeat(51), supplier_name: "Supplier" }],
    ["overlong name", { supplier_code: "S", supplier_name: "x".repeat(201) }],
    ["overlong contact", { supplier_code: "S", supplier_name: "Supplier", contact_person: "x".repeat(151) }],
    ["invalid email", { supplier_code: "S", supplier_name: "Supplier", email: "not-an-email" }],
    ["overlong address", { supplier_code: "S", supplier_name: "Supplier", address: "x".repeat(2001) }],
    ["unsupported inactive flag", { supplier_code: "S", supplier_name: "Supplier", is_active: false }],
    ["system field", { supplier_code: "S", supplier_name: "Supplier", created_by: SUPPLIER_ID }],
  ])("rejects %s", (_label, body) => {
    expect(validateSupplierInsert(body).data).toBeUndefined();
  });
});

describe("validatePurchaseOrderInsert", () => {
  it("accepts supported fields, trims text, and normalizes supplier UUID", () => {
    expect(validatePurchaseOrderInsert({
      po_number: " PO-1 ", supplier_id: SUPPLIER_ID.toUpperCase(),
      order_date: "2026-12-07", description: " Supplies ", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods",
    })).toEqual({ data: {
      po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods", description: "Supplies",
      currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods",
    } });
  });

  it("accepts a valid currency code for server-side institutional policy enforcement", () => {
    expect(validatePurchaseOrderInsert({
      po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "EUR", procurement_method: "open_tender", purchasing_category: "goods",
    }).data?.currency_code).toBe("EUR");
    expect(validatePurchaseOrderInsert({
      po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "EURO", procurement_method: "open_tender", purchasing_category: "goods",
    }).data).toBeUndefined();
  });

  it.each([
    ["status", { po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods", status: "approved" }],
    ["created_by", { po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods", created_by: SUPPLIER_ID }],
    ["invalid supplier", { po_number: "PO-1", supplier_id: "nope", order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods" }],
    ["invalid date", { po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-02-30", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods" }],
    ["missing number", { supplier_id: SUPPLIER_ID, order_date: "2026-12-07" }],
    ["overlong number", { po_number: "x".repeat(51), supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods" }],
    ["overlong description", { po_number: "PO-1", supplier_id: SUPPLIER_ID, order_date: "2026-12-07", currency_code: "IQD", procurement_method: "open_tender", purchasing_category: "goods", description: "x".repeat(2001) }],
  ])("rejects %s", (_label, body) => {
    expect(validatePurchaseOrderInsert(body).data).toBeUndefined();
  });
});
