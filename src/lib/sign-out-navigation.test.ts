import { describe, expect, it, vi } from "vitest";
import { signOutAndReplace } from "./sign-out-navigation";

describe("sign-out navigation", () => {
  it("waits for sign-out before replacing the current document", async () => {
    let finish!: (value: { error: null }) => void;
    const signOut = vi.fn(() => new Promise<{ error: null }>((resolve) => { finish = resolve; }));
    const replace = vi.fn();
    const result = signOutAndReplace(signOut, replace);
    expect(signOut).toHaveBeenCalledOnce();
    expect(replace).not.toHaveBeenCalled();
    finish({ error: null });
    await expect(result).resolves.toBe(true);
    expect(replace).toHaveBeenCalledExactlyOnceWith("/login");
  });

  it("does not navigate on a provider error, so retry stays available", async () => {
    const replace = vi.fn();
    const signOut = vi.fn()
      .mockResolvedValueOnce({ error: new Error("temporary error") })
      .mockResolvedValueOnce({ error: null });
    await expect(signOutAndReplace(signOut, replace)).resolves.toBe(false);
    expect(replace).not.toHaveBeenCalled();
    await expect(signOutAndReplace(signOut, replace)).resolves.toBe(true);
    expect(replace).toHaveBeenCalledExactlyOnceWith("/login");
  });

  it("does not navigate when the provider rejects", async () => {
    const replace = vi.fn();
    await expect(signOutAndReplace(
      async () => { throw new Error("offline"); },
      replace,
    )).rejects.toThrow("offline");
    expect(replace).not.toHaveBeenCalled();
  });
});
