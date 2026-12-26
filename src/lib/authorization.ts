
import { createClient } from "@/src/lib/supabase-server";
import { isAuthServiceUnavailable } from "@/src/lib/auth-service-availability";

export type UserAuthorization = {
  userId: string;
  email: string | undefined;
  fullName: string;
  roles: string[];
  permissions: string[];
};

export async function getUserAuthorization(): Promise<UserAuthorization | null> {
  const supabase = await createClient();

  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();

  if (isAuthServiceUnavailable(userError)) {
    throw new Error("User authorization service unavailable.");
  }
  if (userError || !user) {
    return null;
  }

  const { data: profile, error: profileError } = await supabase
    .from("profiles")
    .select("full_name")
    .eq("user_id", user.id)
    .maybeSingle();

  if (profileError) throw new Error("Unable to load user profile.");

  const { data: assignments, error: roleError } = await supabase
    .from("user_roles")
    .select(`
      roles (
        name,
        role_permissions (
          permissions (
            module,
            action
          )
        )
      )
    `)
    .eq("user_id", user.id);

  if (roleError || !Array.isArray(assignments)) {
    throw new Error("Unable to load user permissions.");
  }

  const roles: string[] = [];
  const permissions = new Set<string>();

  for (const assignment of assignments) {
    type RoleRelation = {
      name: string;
      role_permissions?: Array<{
        permissions?: {
          module: string;
          action: string;
        } | null;
      }>;
    };

    const roleData = assignment.roles as unknown;
    const role = (
      Array.isArray(roleData) ? roleData[0] : roleData
    ) as RoleRelation | null;

    if (!role) continue;

    roles.push(role.name);

    for (const mapping of role.role_permissions ?? []) {
      const permission = mapping.permissions;

      if (permission) {
        permissions.add(
          `${permission.module}.${permission.action}`
        );
      }
    }
  }

  return {
    userId: user.id,
    email: user.email,
    fullName: profile?.full_name ?? user.email ?? "User",
    roles,
    permissions: Array.from(permissions),
  };
}

export async function userHasPermission(
  module: string,
  action: string
): Promise<boolean> {
  const authorization = await getUserAuthorization();

  if (!authorization) return false;

  return authorization.permissions.includes(`${module}.${action}`);
}
export async function requirePermission(
  module: string,
  action: string
): Promise<boolean> {
  return await userHasPermission(module, action);
}