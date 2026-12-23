import { describe, expect, it } from "vitest";
import { settingsSectionAccess } from "./settings-navigation";

describe("settings landing permissions", () => {
  it("shows authorized sections in the agreed order, not the permission order", () => {
    expect(settingsSectionAccess([
      "policy_settings.manage", "audit.view", "roles.manage", "users.manage",
    ])).toEqual({
      sections: ["users", "roles", "audit", "policies"],
      canManagePolicies: true,
      canManageRoles: true,
      canManageUsers: true,
    });
  });

  it.each(["policy_settings.view", "policy_settings.approve"])("opens policies without granting import for %s", (permission) => {
    expect(settingsSectionAccess([permission])).toEqual({
      sections: ["policies"],
      canManagePolicies: false,
      canManageRoles: false,
      canManageUsers: false,
    });
  });

  it("does not unlock settings with an unrelated or partial permission", () => {
    expect(settingsSectionAccess(["dashboard.view"]).sections).toEqual([]);
    expect(settingsSectionAccess(["users.manage"]).canManageUsers).toBe(false);
  });
});
