import { afterEach, describe, expect, it, vi } from "vitest";
import { fetchWorkspaceAuthorization } from "./workspace-authorization";
import { isAuthServiceUnavailable } from "./auth-service-availability";

function respond(payload: unknown, status = 200) {
  vi.stubGlobal("fetch", vi.fn().mockResolvedValue(Response.json(payload, { status })));
}
afterEach(() => vi.unstubAllGlobals());

describe("workspace permission lookup", () => {
  it("recognizes an authoritative empty set, but only from a successful, well-formed lookup", async () => {
    respond({ permissions: [], fullName: "Synthetic reader", roles: [] });
    await expect(fetchWorkspaceAuthorization()).resolves.toEqual({
      status: "ready",
      identity: { permissions: [], fullName: "Synthetic reader", roles: [] },
    });
  });

  it("preserves the authenticated actor for a scoped AI module",async()=>{
    const userId="abcdefab-3000-4000-8000-000000000001";
    respond({permissions:["ai_sib.use"],userId});
    await expect(fetchWorkspaceAuthorization()).resolves.toMatchObject({status:"ready",identity:{userId}});
  });
  it.each([403, 429, 500, 503])("fails closed instead of claiming no permissions on HTTP %s", async (status) => {
    respond({ permissions: ["users.manage", "accounting.create"] }, status);
    await expect(fetchWorkspaceAuthorization()).resolves.toEqual({ status: "unavailable" });
  });

  it("distinguishes an unauthenticated session from missing grants", async () => {
    respond({ permissions: ["users.manage"] }, 401);
    await expect(fetchWorkspaceAuthorization()).resolves.toEqual({ status: "unauthenticated" });
  });

  it.each([null, {}, { permissions: null }, { permissions: "users.manage" }, { permissions: ["users.manage", null] }])(
    "does not trust an invalid successful response: %j", async (payload) => {
      respond(payload);
      await expect(fetchWorkspaceAuthorization()).resolves.toEqual({ status: "unavailable" });
    },
  );

  it("allows recovery after a transient failure without retaining unverified permissions", async () => {
    const fetchMock = vi.fn().mockRejectedValueOnce(new TypeError("offline"))
      .mockResolvedValueOnce(Response.json({ permissions: ["policy_settings.view"], roles: ["Synthetic policy reader"], fullName: "User" }));
    vi.stubGlobal("fetch", fetchMock);
    await expect(fetchWorkspaceAuthorization()).resolves.toEqual({ status: "unavailable" });
    const controller = new AbortController();
    await expect(fetchWorkspaceAuthorization(controller.signal)).resolves.toEqual({
      status: "ready", identity: { permissions: ["policy_settings.view"], roles: ["Synthetic policy reader"], fullName: "User" },
    });
    expect(fetchMock).toHaveBeenLastCalledWith("/api/me", { cache: "no-store", signal: controller.signal });
  });
});

describe("authentication upstream failure classification", () => {
  it.each([
    { name: "AuthRetryableFetchError", status: 0 },
    { name: "AuthApiError", status: 503 },
    { name: "AuthApiError", status: 429 },
    { name: "AuthUnknownError" },
  ])("recognizes unverifiable connection failure %j", error => {
    expect(isAuthServiceUnavailable(error)).toBe(true);
  });
  it.each([null, { name: "AuthSessionMissingError", status: 400 }, { name: "AuthInvalidJwtError", status: 400 }, { name: "AuthApiError", status: 401 }])(
    "does not misclassify missing or invalid authentication: %j", error => {
      expect(isAuthServiceUnavailable(error)).toBe(false);
    },
  );
});
