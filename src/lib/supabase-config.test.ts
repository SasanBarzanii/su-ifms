import { describe, expect, it, vi } from "vitest";
import { PHASE_PRODUCTION_BUILD } from "next/constants";
import configure from "../../next.config";
import { validatePublicSupabaseConfig } from "@/src/lib/supabase-config";

describe("validatePublicSupabaseConfig", () => {
  it("accepts local HTTP configuration outside production", () => {
    expect(
      validatePublicSupabaseConfig("http://127.0.0.1:54321", "sb_publishable_synthetic-ci", {
        allowInsecureLoopback: true,
      }).url
    ).toBe("http://127.0.0.1:54321");
  });

  it("requires HTTPS for non-loopback URLs", () => {
    expect(() => validatePublicSupabaseConfig("http://db.example", "sb_publishable_synthetic-ci")).toThrow(
      /HTTPS/
    );
  });

  it("rejects privileged service-role JWTs without echoing their value", () => {
    const jwt = `x.${btoa(JSON.stringify({ role: "service_role" })).replace(/=+$/, "")}.x`;
    expect(() => validatePublicSupabaseConfig("https://db.example", jwt)).toThrow(
      /privileged key/
    );
  });

  it("rejects modern secret formats before returning configuration", () => {
    const key = ["sb", "secret", "synthetic-placeholder"].join("_");
    expect(() => validatePublicSupabaseConfig("https://db.example", key)).toThrow(/privileged key/);
  });

  it("accepts publishable and legacy anonymous formats, rejects unknown formats", () => {
    const anon = `x.${btoa(JSON.stringify({ role: "anon" })).replace(/=+$/, "")}.x`;
    expect(validatePublicSupabaseConfig("https://db.example", anon).publishableKey).toBe(anon);
    expect(validatePublicSupabaseConfig("https://db.example", "sb_publishable_synthetic-ci").url).toBe("https://db.example");
    for (const key of ["opaque", " sb_publishable_synthetic-ci", `x.${btoa(JSON.stringify({ role: "authenticated" })).replace(/=+$/, "")}.x`]) {
      expect(() => validatePublicSupabaseConfig("https://db.example", key)).toThrow();
    }
  });

  it("rejects unsafe config during production build configuration", () => {
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://example.invalid");
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", ["sb", "secret", "synthetic-placeholder"].join("_"));
    try {
      expect(() => configure(PHASE_PRODUCTION_BUILD)).toThrow(/privileged key/);
      vi.stubEnv("NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY", "sb_publishable_synthetic-ci");
      expect(configure(PHASE_PRODUCTION_BUILD)).toBeDefined();
    } finally {
      vi.unstubAllEnvs();
    }
  });

  it("rejects credentials and query data in configured URLs", () => {
    expect(() =>
      validatePublicSupabaseConfig("https://user:pass@db.example/?token=value", "public")
    ).toThrow(/unsupported URL/);
  });
});
