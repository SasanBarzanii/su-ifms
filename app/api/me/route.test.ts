import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const { getUser, profile, roles } = vi.hoisted(() => ({ getUser: vi.fn(), profile: vi.fn(), roles: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({
  createClient: async () => ({
    auth: { getUser },
    from: (relation: string) => ({
      select: () => ({
        eq: () => relation === "profiles" ? { maybeSingle: profile } : roles(),
      }),
    }),
  }),
}));

import { GET } from "./route";

beforeEach(() => {
  getUser.mockReset().mockResolvedValue({ data: { user: { id: "synthetic-user", email: "demo@example.invalid" } }, error: null });
  profile.mockReset().mockResolvedValue({ data: { full_name: "Synthetic User" }, error: null });
  roles.mockReset().mockResolvedValue({ data: [], error: null });
  vi.spyOn(console, "error").mockImplementation(() => {});
});
afterEach(() => vi.restoreAllMocks());

describe("/api/me distinguishes verified access from verification failures", () => {
  it("returns empty grants only for successful verified queries", async () => {
    const response = await GET();
    expect(response.status).toBe(200);
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    expect(await response.json()).toMatchObject({ userId: "synthetic-user", roles: [], permissions: [] });
  });

  it("returns verified roles without modifying their permission semantics", async () => {
    roles.mockResolvedValue({ data: [{ roles: { name: "Policy reader", role_permissions: [{ permissions: { module: "policy_settings", action: "view" } }] } }], error: null });
    const response = await GET();
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ roles: ["Policy reader"], permissions: ["policy_settings.view"] });
  });

  it("returns a retryable unavailable response when the authentication connection fails", async () => {
    getUser.mockResolvedValue({ data: { user: null }, error: { name: "AuthRetryableFetchError", status: 0 } });
    const response = await GET();
    expect(response.status).toBe(503);
    expect(await response.json()).not.toHaveProperty("permissions");
    expect(roles).not.toHaveBeenCalled();
  });

  it("continues to deny an absent or invalid authentication session", async () => {
    getUser.mockResolvedValue({ data: { user: null }, error: { name: "AuthSessionMissingError", status: 400 } });
    expect((await GET()).status).toBe(401);
    expect(roles).not.toHaveBeenCalled();
  });

  it.each(["profile", "roles", "malformed"])("does not fabricate empty grants when %s retrieval fails", async (source) => {
    if (source === "profile") profile.mockResolvedValue({ data: null, error: { code: "synthetic-error" } });
    if (source === "roles") roles.mockResolvedValue({ data: null, error: { code: "synthetic-error" } });
    if (source === "malformed") roles.mockResolvedValue({ data: null, error: null });
    const response = await GET();
    expect(response.status).toBe(503);
    expect(await response.json()).not.toHaveProperty("permissions");
  });
});
