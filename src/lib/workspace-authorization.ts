// A failed lookup must never be interpreted as an authenticated user with no roles.
export type WorkspaceIdentity = {
  permissions: string[];
  userId?: string;
  fullName: string | null;
  roles: string[] | null;
};
export type PermissionLoad =
  | { status: "loading" | "unavailable" | "unauthenticated" }
  | { status: "ready"; identity: WorkspaceIdentity };

const isStringArray = (value: unknown): value is string[] =>
  Array.isArray(value) && value.every((entry) => typeof entry === "string" && entry.trim() !== "");

export async function fetchWorkspaceAuthorization(signal?: AbortSignal): Promise<PermissionLoad> {
  try {
    const response = await fetch("/api/me", { cache: "no-store", signal });
    if (response.status === 401) return { status: "unauthenticated" };
    if (!response.ok) return { status: "unavailable" };

    const payload: unknown = await response.json();
    if (!payload || typeof payload !== "object" || Array.isArray(payload) ||
        !("permissions" in payload) || !isStringArray(payload.permissions)) {
      return { status: "unavailable" };
    }
    return {
      status: "ready",
      identity: {
        permissions: payload.permissions,
        ...("userId" in payload&&typeof payload.userId==="string"&&/^[a-f0-9-]{36}$/i.test(payload.userId)?{userId:payload.userId}:{}),
        fullName: "fullName" in payload && typeof payload.fullName === "string" ? payload.fullName : null,
        roles: "roles" in payload && isStringArray(payload.roles) ? payload.roles : null,
      },
    };
  } catch {
    return { status: "unavailable" };
  }
}
