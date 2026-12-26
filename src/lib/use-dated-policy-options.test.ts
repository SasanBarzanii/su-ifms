import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { normalizeExpensePolicyOptions } from "./expense-policy-options";
import { useDatedPolicyOptions } from "./use-dated-policy-options";

/*
 * Deterministic hook lifecycle harness, following React's state persistence
 * and effect cleanup/dependency ordering. The real fetch promises are resolved
 * out of order (including ignoring AbortSignal), not replaced by fixture state.
 */
const harness = vi.hoisted(() => {
  const state: unknown[] = [];
  const effects: { dependencies: readonly unknown[]; cleanup?: () => void }[] = [];
  const queue: (() => void)[] = [];
  let stateIndex = 0, effectIndex = 0;
  return {
    start() { stateIndex = 0; effectIndex = 0; },
    commit() { queue.splice(0).forEach(run => run()); },
    reset() { effects.forEach(e => e.cleanup?.()); effects.length = 0; state.length = 0; queue.length = 0; },
    useState(initial: unknown) {
      const index = stateIndex++;
      if (!(index in state)) state[index] = typeof initial === "function" ? initial() : initial;
      return [state[index], (next: unknown) => { state[index] = typeof next === "function" ? next(state[index]) : next; }];
    },
    useEffect(run: () => void | (() => void), dependencies: readonly unknown[]) {
      const index = effectIndex++;
      const old = effects[index];
      if (old && dependencies.length === old.dependencies.length && dependencies.every((d, i) => Object.is(d, old.dependencies[i]))) return;
      queue.push(() => {
        old?.cleanup?.();
        effects[index] = { dependencies, cleanup: run() || undefined };
      });
    },
  };
});
vi.mock("react", () => ({ useState: harness.useState, useEffect: harness.useEffect }));

type Call = {
  date: string; signal: AbortSignal;
  resolve: (response: { ok: boolean; json: () => Promise<unknown> }) => void;
};
let calls: Call[];
const JAN = "2026-01-02", FEB = "2026-02-02", MAR = "2026-03-02";
const endpoint = "/api/expenses/policy-options";
const latest = () => calls.at(-1)!;
const resolveOptions = (call: Call, method: string) =>
  call.resolve({ ok: true, json: async () => ({ policyOptions: { payment_methods: [{ value: method }] } }) });
const drain = async () => { for (let i = 0; i < 8; i++) await Promise.resolve(); };
function Harness({ date, enabled, otherDate }: { date: string; enabled: boolean; otherDate?: string }) {
  const first = useDatedPolicyOptions(endpoint, date, enabled, normalizeExpensePolicyOptions);
  const second = useDatedPolicyOptions(endpoint, otherDate ?? "", !!otherDate, normalizeExpensePolicyOptions);
  return otherDate ? [first, second] : [first];
}
function render(date: string, enabled = true, otherDate?: string) {
  harness.start();
  const result = Harness({ date, enabled, otherDate });
  harness.commit();
  return result;
}

beforeEach(() => {
  calls = [];
  vi.stubGlobal("fetch", vi.fn((url: string, init: { signal: AbortSignal }) => new Promise(resolve => {
    calls.push({ date: new URL(url, "https://example.invalid").searchParams.get("date")!, signal: init.signal, resolve });
  })));
});
afterEach(() => { harness.reset(); vi.unstubAllGlobals(); });

describe("Effective-date policy lookups", () => {
  it("keeps two transaction forms independent with reversed completion order", async () => {
    const [draft, payment] = render(JAN, true, FEB);
    expect(draft.loading && payment.loading).toBe(true);
    expect(calls.map(c => c.date)).toEqual([JAN, FEB]);
    resolveOptions(calls[1], "feb_method"); await drain();
    let [d, p] = render(JAN, true, FEB);
    expect(d.options).toBeNull();
    expect(p.options?.payment_methods).toEqual([{ value: "feb_method" }]);
    resolveOptions(calls[0], "jan_method"); await drain();
    [d, p] = render(JAN, true, FEB);
    expect(d.options?.payment_methods).toEqual([{ value: "jan_method" }]);
    expect(p.options?.payment_methods).toEqual([{ value: "feb_method" }]);
  });

  it("blocks old responses when the user returns to a previously selected date", async () => {
    const [first] = render(JAN);
    const earlyJan = latest();
    first.invalidate();
    const [second] = render(FEB);
    const feb = latest();
    expect(earlyJan.signal.aborted).toBe(true);
    second.invalidate();
    render(JAN);
    const newestJan = latest();
    expect(feb.signal.aborted).toBe(true);
    resolveOptions(earlyJan, "unsafe_old_jan");
    resolveOptions(feb, "unsafe_feb");
    await drain();
    const [loading] = render(JAN);
    expect(loading.loading).toBe(true);
    expect(loading.options).toBeNull();
    resolveOptions(newestJan, "correct_new_jan"); await drain();
    expect(render(JAN)[0].options?.payment_methods).toEqual([{ value: "correct_new_jan" }]);
  });

  it("immediately blocks stale options on date change and on HTTP/shape failure", async () => {
    render(JAN);
    resolveOptions(latest(), "jan_method"); await drain();
    expect(render(JAN)[0].options).not.toBeNull();
    expect(render(FEB)[0].options).toBeNull();
    latest().resolve({ ok: false, json: async () => ({ error: "unavailable" }) });
    await drain();
    expect(render(FEB)[0]).toMatchObject({ options: null, unavailable: true, loading: false });
    render(MAR);
    latest().resolve({ ok: true, json: async () => ({ policyOptions: { payment_methods: "invalid" } }) });
    await drain();
    expect(render(MAR)[0]).toMatchObject({ options: null, unavailable: true, loading: false });
    const count = calls.length;
    expect(render("2026-02-31")[0]).toMatchObject({ options: null, unavailable: true, loading: false });
    expect(calls).toHaveLength(count);
  });

  it("does not reuse payment options from a closed form for a new payment on the same date", async () => {
    render(JAN);
    resolveOptions(latest(), "old_method"); await drain();
    const [closed] = render("", false);
    expect(closed.options).toBeNull();
    closed.invalidate();
    const [newPayment] = render(JAN);
    expect(newPayment.options).toBeNull();
    expect(newPayment.loading).toBe(true);
    expect(calls).toHaveLength(2);
    resolveOptions(latest(), "latest_method"); await drain();
    expect(render(JAN)[0].options?.payment_methods).toEqual([{ value: "latest_method" }]);
  });
});
