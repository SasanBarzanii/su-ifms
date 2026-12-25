import { describe, expect, it } from "vitest";
import { formatSanitizedFindings, isEnvironmentFile, scanSecretPatterns } from "./secret-scan-lib.mjs";

describe("secret-pattern scanner", () => {
  it.each([
    ["modern Supabase secret", ["sb", "secret", "synthetic-value-for-test-only"].join("_")],
    ["private key", ["-----BEGIN RSA ", "PRIVATE KEY-----"].join("")],
    ["JWT-shaped service role", ["eyJhbGciOiJIUzI1NiJ9", "eyJyb2xlIjoic2VydmljZV9yb2xlIn0", "synthetic-signature"].join(".")],
    ["credential assignment", ["SUPABASE_SERVICE_", "ROLE_KEY=synthetic_secret_value_12345"].join("")],
  ])("detects %s patterns without returning matched contents", (_label, fixture) => {
    const matches = scanSecretPatterns(`before\n${fixture}\nafter`);
    const output = formatSanitizedFindings(matches.map((match) => ({ file: "synthetic.txt", ...match })));
    expect(matches).toHaveLength(1);
    expect(output.join("\n")).not.toContain(fixture);
    expect(output.join("\n")).toContain("synthetic.txt:2:");
  });

  it("does not flag documented placeholders", () => {
    expect(scanSecretPatterns(["SUPABASE_SERVICE_ROLE_KEY=replace-", "with-example-placeholder"].join(""))).toEqual([]);
  });

  it.each([".env", ".env.local", ".env.production", "secrets/.env.test"])(
    "classifies %s as secret-bearing and skips it",
    (file) => expect(isEnvironmentFile(file)).toBe(true),
  );
});
