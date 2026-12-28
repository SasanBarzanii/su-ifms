import { describe, expect, it } from "vitest";
import { currentRegisterSnapshot } from "./workforce-register-freshness";

describe("workforce register read freshness", () => {
  const first = { key: "2026:unit-A" };
  const second = { key: "2026:unit-B" };
  const returnToFirst = { key: "2026:unit-A" };
  const snapshot = { context: first, rows: ["old"] };
  const identify = (row: typeof snapshot) => row.context;

  it("allows only the requested successfully read generation", () => {
    expect(currentRegisterSnapshot(snapshot, first, identify)).toBe(snapshot);
    expect(currentRegisterSnapshot(snapshot, second, identify)).toBeUndefined();
  });

  it("never reuses an older result on changing filters and switching back", () => {
    expect(currentRegisterSnapshot(snapshot, returnToFirst, identify)).toBeUndefined();
    const reloaded = { context: returnToFirst, rows: ["new"] };
    expect(currentRegisterSnapshot(reloaded, returnToFirst, identify)).toBe(reloaded);
  });

  it("never exposes stale data after a failed same-context reload", () => {
    expect(currentRegisterSnapshot(snapshot, first, identify, first)).toBeUndefined();
    expect(currentRegisterSnapshot(snapshot, first, identify, second)).toBe(snapshot);
  });

  it("never treats the initial pending state or a failed request as loaded", () => {
    expect(currentRegisterSnapshot(undefined, first, identify)).toBeUndefined();
    expect(currentRegisterSnapshot(undefined, first, identify, first)).toBeUndefined();
  });

  it("requires the exact string generation for a finance write or export", () => {
    const old = { generation: "unit:period:1", amount: "100.00" };
    const key = (row: typeof old) => row.generation;
    expect(currentRegisterSnapshot(old, "unit:period:2", key)).toBeUndefined();
    expect(currentRegisterSnapshot(old, "unit:period:1", key, "unit:period:1")).toBeUndefined();
    expect(currentRegisterSnapshot(old, "unit:period:1", key)).toBe(old);
  });
});
