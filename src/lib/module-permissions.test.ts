import { describe, expect, it } from "vitest";
import { canAccessModule, modulePermissions } from "./module-permissions";

describe("AI-S.I.B module permission",()=>{
  it("requires a separate explicit grant",()=>{
    expect(canAccessModule("AI-S.I.B",["accounting.view"])).toBe(false);
    expect(canAccessModule("AI-S.I.B",["ai_sib.use"])).toBe(true);
  });
});
describe("Accounting Periods module permission", () => {
  it("requires accounting.view", () => {
    expect(modulePermissions["Accounting Periods"]).toEqual([
      "accounting.view",
    ]);
    expect(canAccessModule("Accounting Periods", ["accounting.view"])).toBe(
      true
    );
    expect(canAccessModule("Accounting Periods", ["accounting.create"])).toBe(
      false
    );
  });
});

describe("Procurement and Expenses module permissions", () => {
  it("permits order viewers and scoped requisition viewers to open Procurement", () => {
    expect(modulePermissions["Procurement"]).toEqual(["procurement.view", "purchase_requisitions.view_own", "purchase_requisitions.review"]);
    expect(canAccessModule("Procurement", ["purchase_requisitions.view_own"])).toBe(true);
    expect(canAccessModule("Procurement", ["purchase_requisitions.review"])).toBe(true);
    expect(canAccessModule("Procurement", ["purchase_requisitions.create"])).toBe(false);
    expect(canAccessModule("Procurement", ["procurement.view"])).toBe(true);
    expect(canAccessModule("Procurement", ["procurement.create"])).toBe(false);
  });

  it("requires expenses.view for Expenses & Suppliers", () => {
    expect(modulePermissions["Expenses & Suppliers"]).toEqual(["expenses.view"]);
    expect(canAccessModule("Expenses & Suppliers", ["expenses.view"])).toBe(true);
    expect(canAccessModule("Expenses & Suppliers", ["expenses.create"])).toBe(false);
  });
});


describe("Settings & Users module permissions", () => {
  it("is available to users authorized for at least one settings section", () => {
    expect(canAccessModule("Settings & Users", ["users.view"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["roles.view"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["roles.manage"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["policy_settings.view"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["policy_settings.manage"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["policy_settings.approve"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["audit.view"])).toBe(true);
    expect(canAccessModule("Settings & Users", ["accounting.view"])).toBe(false);
    expect(canAccessModule("Settings & Users", ["settings.manage"])).toBe(false);
  });
});


describe("Student Grants & Financial Assistance module permissions", () => {
  it("requires both student finance and grant viewing permissions", () => {
    const name = "Student Grants & Financial Assistance";
    expect(modulePermissions[name]).toEqual(["student_finance.view", "student_grants.view"]);
    expect(canAccessModule(name, ["student_grants.view"])).toBe(false);
    expect(canAccessModule(name, ["student_finance.view"])).toBe(false);
    expect(canAccessModule(name, ["student_finance.view", "student_grants.view"])).toBe(true);
  });
});
