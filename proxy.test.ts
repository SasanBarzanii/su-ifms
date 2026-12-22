import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

const { getClaims } = vi.hoisted(() => ({ getClaims: vi.fn() }));
vi.mock("@supabase/ssr", () => ({
  createServerClient: () => ({ auth: { getClaims } }),
}));
vi.mock("@/src/lib/supabase-config", () => ({
  getPublicSupabaseConfig: () => ({
    url: "https://example.invalid",
    publishableKey: "synthetic-public-key",
  }),
}));

import { proxy } from "./proxy";

describe("proxy authentication behavior", () => {
  beforeEach(() => {
    getClaims.mockReset();
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://example.invalid");
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", "synthetic-public-key");
  });

  it("returns JSON 401 for unauthenticated API requests", async () => {
    getClaims.mockResolvedValue({ data: { claims: null }, error: null });
    const response = await proxy(new NextRequest("http://localhost:3000/api/accounting/periods"));
    expect(response.status).toBe(401);
    expect(response.headers.get("content-type")).toContain("application/json");
    expect(await response.json()).toEqual({ error: "Authentication required." });
  });

  it("keeps authenticated API responses out of shared caches", async () => {
    getClaims.mockResolvedValue({ data: { claims: { sub: "synthetic-user" } }, error: null });
    const response = await proxy(new NextRequest("http://localhost:3000/api/financial-reports/register"));
    expect(response.headers.get("Cache-Control")).toContain("private, no-store");
    expect(response.headers.get("X-Content-Type-Options")).toBe("nosniff");
  });

  it("redirects unauthenticated pages to login", async () => {
    getClaims.mockResolvedValue({ data: { claims: null }, error: null });
    const response = await proxy(new NextRequest("http://localhost:3000/chart-of-accounts"));
    expect(response.status).toBe(307);
    expect(response.headers.get("location")).toContain("/login");
  });

  it("denies API requests when session claims are expired or invalid", async () => {
    getClaims.mockResolvedValue({ data: { claims: null }, error: { name: "AuthApiError", message: "Invalid JWT" } });
    const response = await proxy(new NextRequest("http://localhost:3000/api/accounting/journal-entries"));
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: "Authentication required." });
  });

  it("redirects pages when a session response contains malformed claims", async () => {
    getClaims.mockResolvedValue({ data: { claims: {} }, error: null });
    const response = await proxy(new NextRequest("http://localhost:3000/accounting/periods"));
    expect(response.status).toBe(307);
    expect(response.headers.get("location")).toContain("/login");
  });

  it("allows the minimal liveness endpoint without session configuration", async () => {
    const response = await proxy(new NextRequest("http://localhost:3000/api/health/live"));
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "ok" });
    expect(getClaims).not.toHaveBeenCalled();
  });
});
