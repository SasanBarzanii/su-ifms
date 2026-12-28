import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

const { getClaims, captureCookies } = vi.hoisted(() => ({ getClaims: vi.fn(), captureCookies: vi.fn() }));
vi.mock("@supabase/ssr", () => ({
  createServerClient: (_url: string, _key: string, options: {cookies: unknown}) => { captureCookies(options.cookies); return { auth: { getClaims } }; },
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

  it("does not confuse a connection failure with an invalid API session", async () => {
    getClaims.mockResolvedValue({ data: { claims: null }, error: { name: "AuthRetryableFetchError", status: 0 } });
    const response = await proxy(new NextRequest("http://localhost:3000/api/me"));
    expect(response.status).toBe(503);
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    expect(await response.json()).not.toHaveProperty("permissions");
  });

  it("handles an exception during API authentication without granting access", async () => {
    getClaims.mockRejectedValue(new TypeError("offline"));
    const response = await proxy(new NextRequest("http://localhost:3000/api/me"));
    expect(response.status).toBe(503);
  });

  it("redirects unauthenticated pages to login", async () => {
    getClaims.mockResolvedValue({ data: { claims: null }, error: null });
    const response = await proxy(new NextRequest("http://localhost:3000/chart-of-accounts"));
    expect(response.status).toBe(307);
    expect(response.headers.get("location")).toContain("/login");
  });

  it.each(["/api/me","/"] as const)("preserves session-cookie removal in auth denial for %s",async(path)=>{
    getClaims.mockImplementation(async()=>{
      captureCookies.mock.lastCall![0].setAll([{name:"synthetic-session",value:"",options:{path:"/",maxAge:0}}]);
      return {data:{claims:null},error:null};
    });
    const result=await proxy(new NextRequest("http://localhost:3000"+path));
    expect(result.status).toBe(path==="/"?307:401);
    expect(result.cookies.get("synthetic-session")?.value).toBe("");
    expect(result.headers.get("set-cookie")).toContain("Max-Age=0");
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
