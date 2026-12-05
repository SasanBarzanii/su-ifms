import { describe, expect, it } from "vitest";
import { canAccessModule, modulePermissions } from "./module-permissions";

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
