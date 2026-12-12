import { afterEach, describe, expect, it, vi } from "vitest";
import { writeOperationalLog } from "@/src/lib/operational-log";

describe("writeOperationalLog", () => {
  afterEach(() => vi.restoreAllMocks());

  it("emits a structured allowlist and omits unapproved fields", () => {
    const spy = vi.spyOn(console, "error").mockImplementation(() => undefined);
    writeOperationalLog("error", "request_error", {
      code: "request_failed",
      method: "POST",
      route: "/api/example",
      requestId: "12345678-1234-1234-1234-123456789abc",
      // @ts-expect-error untrusted fields are intentionally outside the contract
      accessToken: "must-not-appear",
    });
    expect(spy).toHaveBeenCalledOnce();
    const message = String(spy.mock.calls[0][0]);
    expect(message).toContain('"category":"operational"');
    expect(message).not.toContain("must-not-appear");
    expect(message).not.toContain("accessToken");
  });
});
