const sectionPermissions = {
  users: ["users.view", "users.manage"],
  roles: ["roles.view", "roles.manage"],
  audit: ["audit.view"],
  policies: ["policy_settings.view", "policy_settings.manage", "policy_settings.approve"],
} as const;

const sectionOrder = ["users", "roles", "audit", "policies"] as const;
export type SettingsSection = (typeof sectionOrder)[number];
export const settingsLandingPermissions = sectionOrder.flatMap((section) => [...sectionPermissions[section]]);

export function settingsSectionAccess(permissions: readonly string[]) {
  return {
    sections: sectionOrder.filter((section) => sectionPermissions[section].some((permission) => permissions.includes(permission))),
    canManageUsers: permissions.includes("users.manage") && permissions.includes("roles.manage"),
    canManageRoles: permissions.includes("roles.manage"),
    canManagePolicies: permissions.includes("policy_settings.manage"),
  };
}
