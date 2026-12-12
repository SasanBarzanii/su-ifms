import { describe, expect, it } from "vitest";
import { validatePublicSupabaseConfig } from "@/src/lib/supabase-config";

describe("validatePublicSupabaseConfig", () => {
  it("accepts local HTTP configuration outside production", () => {
    expect(
      validatePublicSupabaseConfig("http://127.0.0.1:54321", "publishable", {
        allowInsecureLoopback: true,
      }).url
    ).toBe("http://127.0.0.1:54321");
  });

  it("requires HTTPS for non-loopback URLs", () => {
    expect(() => validatePublicSupabaseConfig("http://db.example", "public")).toThrow(
      /HTTPS/
    );
  });

  it("rejects privileged service-role JWTs without echoing their value", () => {
    const jwt = `x.${btoa(JSON.stringify({ role: "service_role" }))}.x`;
    expect(() => validatePublicSupabaseConfig("https://db.example", jwt)).toThrow(
      /privileged key/
    );
  });

  it("rejects credentials and query data in configured URLs", () => {
    expect(() =>
      validatePublicSupabaseConfig("https://user:pass@db.example/?token=value", "public")
    ).toThrow(/unsupported URL/);
  });
});
