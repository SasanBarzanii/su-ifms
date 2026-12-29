import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ComponentProps } from "react";
import type { ExchangeRatesRegister } from "./exchange-rates-panel";

const { hooks } = vi.hoisted(() => ({
  hooks: { index: 0, values: [] as unknown[], cleanups: [] as (() => void)[] },
}));

// Drive the real client panel's handlers and committed effects without a DOM dependency.
vi.mock("react", async importOriginal => {
  const actual = await importOriginal<typeof import("react")>();
  return {
    ...actual,
    useState: (initial?: unknown) => {
      const index = hooks.index++;
      if (!(index in hooks.values)) hooks.values[index] = typeof initial === "function" ? initial() : initial;
      return [hooks.values[index], (next: unknown) => {
        hooks.values[index] = typeof next === "function" ? next(hooks.values[index]) : next;
      }];
    },
    useRef: (initial: unknown) => {
      const index = hooks.index++;
      if (!(index in hooks.values)) hooks.values[index] = { current: initial };
      return hooks.values[index];
    },
    useCallback: (callback: unknown) => callback,
    useEffect: (effect: () => (() => void), deps: unknown[]) => {
      const index = hooks.index++;
      const previous = hooks.values[index] as unknown[] | undefined;
      if (!previous || deps.some((dependency, i) => !Object.is(dependency, previous[i]))) {
        hooks.cleanups[index]?.();
        hooks.values[index] = deps;
        hooks.cleanups[index] = effect();
      }
    },
  };
});

import ExchangeRatesPanel from "./exchange-rates-panel";

function panel() {
  hooks.index = 0;
  return ExchangeRatesPanel({ canManage: true }).props as ComponentProps<typeof ExchangeRatesRegister>;
}

function page(id: string, page = 1, more = true) {
  return Response.json({
    success: true,
    currencies: [{ currency_code: "USD", currency_name: "US Dollar" }],
    exchange_rates: [{ id }],
    pagination: { page, page_size: 50, total: more ? 100 : 1, has_more: more },
  });
}

function deferred() {
  let resolve!: (response: Response) => void;
  let reject!: (error: Error) => void;
  const promise = new Promise<Response>((success, failure) => { resolve = success; reject = failure; });
  return { promise, resolve, reject };
}

let fetchMock: ReturnType<typeof vi.fn>;
async function tick() { await vi.advanceTimersByTimeAsync(250); }
async function settle() { for (let i = 0; i < 12; i++) await Promise.resolve(); }

beforeEach(() => {
  hooks.index = 0;
  hooks.values = [];
  hooks.cleanups = [];
  vi.useFakeTimers();
  vi.stubGlobal("window", { setTimeout, clearTimeout });
  fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
});
afterEach(() => {
  hooks.cleanups.forEach(cleanup => cleanup());
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

describe("Exchange Rates read context", () => {
  it("serializes rate writes, preserves uncertain evidence, and requires a successful read before retry",async()=>{
    fetchMock.mockResolvedValueOnce(page("initial"));panel();await tick();
    const pending=deferred();fetchMock.mockReturnValueOnce(pending.promise);
    const actualFormData=globalThis.FormData;
    const reset=vi.fn();
    vi.stubGlobal("FormData",class { entries(){const data=new actualFormData();data.set("currency_code","USD");return data.entries();} });
    const event={preventDefault:vi.fn(),currentTarget:{reset}} as unknown as import("react").FormEvent<HTMLFormElement>;
    const first=panel().onCreate(event);
    expect(panel().creating).toBe(true);
    await panel().onCreate(event);
    expect(fetchMock.mock.calls).toHaveLength(2);
    pending.reject(new TypeError("Synthetic lost response"));await first;
    expect(panel().writeUncertain).toBe(true);expect(reset).not.toHaveBeenCalled();
    await panel().onCreate(event);expect(fetchMock.mock.calls).toHaveLength(2);
    fetchMock.mockResolvedValueOnce(page("reconciled"));
    panel().onRefreshAfterWrite!();panel();await tick();
    expect(panel().writeUncertain).toBe(false);expect(panel().rates[0].id).toBe("reconciled");
    fetchMock.mockResolvedValueOnce(Response.json({success:true}));
    await panel().onCreate(event);expect(reset).toHaveBeenCalledOnce();
    expect(panel().createNotice).toBe("Exchange-rate source recorded.");
  });

  it("clears rows and pager synchronously on edit and retains no unrelated rows on failed search", async () => {
    fetchMock.mockResolvedValueOnce(page("old"));
    panel();
    await tick();
    const prior = panel();
    expect(prior.rates[0].id).toBe("old");
    expect(prior.pagination?.total).toBe(100);
    prior.onFilter!("new search", "USD", "", "");
    expect(panel()).toMatchObject({ rates: [], pagination: undefined, loading: true });
    prior.onPage!(2); // stale page callback is fenced even before the debounce expires.
    fetchMock.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    await tick();
    const failed = panel();
    expect(failed).toMatchObject({ rates: [], pagination: undefined, loading: false, readError: "Unable to load exchange-rate records." });
    expect(String(fetchMock.mock.calls[1][0])).toContain("q=new+search&currency=USD");
    expect(String(fetchMock.mock.calls[1][0])).toContain("page=1");
    fetchMock.mockResolvedValueOnce(page("recovered", 1, false));
    failed.onRetry!();
    panel();
    await tick();
    expect(panel().rates[0].id).toBe("recovered");
    expect(panel().readError).toBe("");
    expect(fetchMock.mock.calls[2][0]).toBe(fetchMock.mock.calls[1][0]);
  });

  it("discards a response arriving within the new debounce even when the new filter fails", async () => {
    const old = deferred();
    fetchMock.mockReturnValueOnce(old.promise);
    panel();
    await tick();
    panel().onFilter!("latest", "all", "", "");
    old.resolve(page("obsolete"));
    await settle();
    expect(panel()).toMatchObject({ rates: [], pagination: undefined, loading: true });
    fetchMock.mockResolvedValueOnce(Response.json({ error: "Invalid registry filters." }, { status: 400 }));
    await tick();
    expect(panel()).toMatchObject({ rates: [], pagination: undefined, loading: false, readError: "Invalid registry filters." });
  });

  it("ignores out-of-order successes and errors, including a return to the same query", async () => {
    fetchMock.mockResolvedValueOnce(page("initial"));
    panel();
    await tick();
    const older = deferred();
    fetchMock.mockReturnValueOnce(older.promise);
    panel().onFilter!("A", "all", "", "");
    panel();
    await tick();
    const middle = deferred();
    fetchMock.mockReturnValueOnce(middle.promise);
    panel().onFilter!("B", "all", "", "");
    panel();
    await tick();
    fetchMock.mockResolvedValueOnce(page("latest"));
    panel().onFilter!("A", "all", "", "");
    panel();
    await tick();
    older.resolve(page("old-A"));
    middle.reject(new Error("old-B failure"));
    await settle();
    expect(panel().rates[0].id).toBe("latest");
    expect(panel().readError).toBe("");
    expect(panel().loading).toBe(false);
  });

  it("clears rows and paging on page changes, retries the failed page and resets to page one on filter change", async () => {
    fetchMock.mockResolvedValueOnce(page("first"));
    panel();
    await tick();
    const first = panel();
    first.onPage!(2);
    expect(panel()).toMatchObject({ rates: [], pagination: undefined, loading: true });
    fetchMock.mockResolvedValueOnce(Response.json({ error: "Unable to retrieve exchange-rate records." }, { status: 500 }));
    await tick();
    expect(panel()).toMatchObject({ rates: [], pagination: undefined, loading: false, readError: "Unable to load exchange-rate records." });
    fetchMock.mockResolvedValueOnce(page("second", 2, false));
    panel().onRetry!();
    panel();
    await tick();
    expect(panel().pagination?.page).toBe(2);
    expect(panel().rates[0].id).toBe("second");
    expect(String(fetchMock.mock.calls[2][0])).toContain("page=2");
    fetchMock.mockResolvedValueOnce(page("filtered", 1, false));
    panel().onFilter!("filtered", "all", "2026-12-01", "2026-12-23");
    panel();
    await tick();
    expect(panel().rates[0].id).toBe("filtered");
    expect(String(fetchMock.mock.calls[3][0])).toContain("page=1");
  });
});
