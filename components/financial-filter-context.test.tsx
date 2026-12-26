import { isValidElement, type ReactElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const { hooks } = vi.hoisted(() => ({ hooks: { values: [] as unknown[], index: 0 } }));
// Drive the real panels' event handlers and state updates without a DOM dependency.
vi.mock("react", async (importOriginal) => {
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
  };
});

import SourceJournalsPanel from "./source-journals-panel";
import TuitionReportsPanel from "./tuition-reports-panel";

type Props = Record<string, unknown> & {
  children?: ReactNode;
  onChange?: (event: { target: {value: string} }) => void;
  onClick?: () => unknown;
  onSubmit?: (event: { preventDefault: () => void }) => void;
};

function elements(node: ReactNode, tag: string): ReactElement<Props>[] {
  if (Array.isArray(node)) return node.flatMap((n) => elements(n, tag));
  if (!isValidElement<Props>(node)) return [];
  return [...(node.type === tag ? [node] : []), ...elements(node.props.children, tag)];
}
function button(node: ReactNode, title: string) {
  return elements(node, "button").find((element) => element.props.children === title);
}
function input(node: ReactNode, index: number, value: string) {
  elements(node, "input")[index].props.onChange!({ target: { value } });
}
function select(node: ReactNode, value: string) {
  elements(node, "select")[0].props.onChange!({ target: { value } });
}
function submit(node: ReactNode) {
  elements(node, "form")[0].props.onSubmit!({ preventDefault() {} });
}
async function settle() {
  // fetch and JSON/text response parsing use multiple promise continuations.
  for (let n = 0; n < 12; n++) await Promise.resolve();
}
function delayedResponse() {
  let resolve!: (response: Response) => void;
  const promise = new Promise<Response>((done) => { resolve = done; });
  return { promise, resolve };
}

const permissions = ["accounting.create", "tuition.view", "student_finance.view", "expenses.view"];
const source = (language = "EN", grants = permissions) => {
  hooks.index = 0;
  return SourceJournalsPanel({ language, permissions: grants });
};
const report = (language = "EN", canExport = true) => {
  hooks.index = 0;
  return TuitionReportsPanel({ language, canView: true, canExport });
};
const event = (id: string) => ({
  event_id: id, event_date: "2026-01-08", reference: id, source_amount: "123.45", source_currency: "IQD",
  journal_amount: null, journal_currency: null, journal_id: null, journal_number: null, journal_date: null,
  reversal_id: null, reversal_status: null, mapping_version: null, status: "unlinked",
});
const sourceResponse = (id: string) => Response.json({ rows: [event(id)], has_more: true });
const reportResponse = (id: string) => Response.json({
  rows: [{ student_number: id }], report_number: 15, page: 1, count: 101, totals: { assessed: id },
});
let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
  hooks.values = [];
  hooks.index = 0;
  fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
});
afterEach(() => vi.unstubAllGlobals());

describe("financial source journal selection", () => {
  function start() {
    select(source(), "tuition_receipt");
    input(source(), 0, "2026-01-01");
    input(source(), 1, "2026-01-31");
  }

  it("clears previous event results, draft action and pagination immediately on kind or date edits", async () => {
    start();
    fetchMock.mockResolvedValueOnce(sourceResponse("old-event"));
    submit(source());
    await settle();
    const staleDraft = button(source(), "Generate draft")!;
    const staleNext = button(source(), "Next")!;
    expect(staleDraft).toBeDefined();
    select(source(), "expense_payment");
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(button(source(), "Next")).toBeUndefined();
    await staleDraft.props.onClick!();
    await staleNext.props.onClick!();
    expect(fetchMock).toHaveBeenCalledTimes(1);
    fetchMock.mockResolvedValueOnce(sourceResponse("new-event"));
    submit(source());
    await settle();
    input(source(), 0, "2026-01-02");
    expect(button(source(), "Generate draft")).toBeUndefined();
  });

  it("discards a delayed response even when the user has gone back to the old filter", async () => {
    start();
    const delayed = delayedResponse();
    fetchMock.mockReturnValueOnce(delayed.promise);
    submit(source());
    select(source(), "expense_payment");
    select(source(), "tuition_receipt");
    delayed.resolve(sourceResponse("stale-event"));
    await settle();
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(elements(source(), "tbody")).toHaveLength(0);
  });

  it("submits the newly loaded kind and event, locks selection during the draft, then reloads that scope", async () => {
    start();
    fetchMock.mockResolvedValueOnce(sourceResponse("old-event"));
    submit(source());
    await settle();
    select(source(), "expense_payment");
    fetchMock.mockResolvedValueOnce(sourceResponse("new-event"));
    submit(source());
    await settle();
    const pending = delayedResponse();
    fetchMock.mockReturnValueOnce(pending.promise).mockResolvedValueOnce(sourceResponse("new-event"));
    button(source(), "Generate draft")!.props.onClick!();
    expect(elements(source(), "select")[0].props.disabled).toBe(true);
    expect(fetchMock.mock.calls[2][1]).toMatchObject({
      method: "POST",
      body: JSON.stringify({ kind: "expense_payment", event_id: "new-event", journal_date: null }),
    });
    pending.resolve(Response.json({ journal_id: "new-journal" }));
    await settle();
    expect(fetchMock.mock.calls[3][0]).toContain("kind=expense_payment");
  });

  it("invalidates same-filter rows and old actions before a refresh and never restores them on failure", async () => {
    start();
    fetchMock.mockResolvedValueOnce(sourceResponse("old-event"));
    submit(source());
    await settle();
    const staleDraft = button(source(), "Generate draft")!;
    const staleNext = button(source(), "Next")!;
    const pending = delayedResponse();
    fetchMock.mockReturnValueOnce(pending.promise);
    submit(source());
    expect(elements(source(), "tbody")).toHaveLength(0);
    expect(button(source(), "Generate draft")).toBeUndefined();
    pending.resolve(Response.json({ error: "source_failure" }, { status: 500 }));
    await settle();
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(button(source(), "Next")).toBeUndefined();
    expect(elements(source(), "p").some((p) => p.props.role === "alert")).toBe(true);
    staleDraft.props.onClick!();
    staleNext.props.onClick!();
    expect(fetchMock).toHaveBeenCalledTimes(2);
    fetchMock.mockResolvedValueOnce(sourceResponse("fresh-event"));
    submit(source());
    await settle();
    expect(button(source(), "Generate draft")).toBeDefined();
    staleDraft.props.onClick!();
    staleNext.props.onClick!();
    expect(fetchMock).toHaveBeenCalledTimes(3);
  });

  it("withholds previously eligible draft actions when post succeeds but its subsequent refresh fails", async () => {
    start();
    fetchMock.mockResolvedValueOnce(sourceResponse("original-event"));
    submit(source());
    await settle();
    const staleDraft = button(source(), "Generate draft")!;
    const pending = delayedResponse();
    fetchMock.mockResolvedValueOnce(Response.json({ journal_id: "created-journal" })).mockReturnValueOnce(pending.promise);
    staleDraft.props.onClick!();
    expect(button(source(), "Generate draft")).toBeUndefined();
    await settle();
    pending.resolve(Response.json({ error: "source_failure" }, { status: 503 }));
    await settle();
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(elements(source(), "tbody")).toHaveLength(0);
    expect(elements(source(), "p").find((p) => p.props.role === "alert")?.props.children).toContain("The draft was created");
    for (const language of ["KU", "AR"]) {
      expect(source(language)?.props.dir).toBe("rtl");
      expect(elements(source(language), "p").find((p) => p.props.role === "alert")?.props.children).not.toContain("The draft was created");
    }
    staleDraft.props.onClick!();
    expect(fetchMock).toHaveBeenCalledTimes(3);
    fetchMock.mockResolvedValueOnce(Response.json({ rows: [{ ...event("original-event"), status: "draft", journal_id: "created-journal" }], has_more: false }));
    submit(source());
    await settle();
    expect(elements(source(), "tbody")).toHaveLength(1);
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(fetchMock).toHaveBeenCalledTimes(4);
  });

  it("clears old results when a page request fails or a write has an ambiguous network outcome", async () => {
    start();
    fetchMock.mockResolvedValueOnce(sourceResponse("event-one"));
    submit(source());
    await settle();
    fetchMock.mockRejectedValueOnce(new Error("offline"));
    button(source(), "Next")!.props.onClick!();
    await settle();
    expect(button(source(), "Generate draft")).toBeUndefined();
    fetchMock.mockResolvedValueOnce(sourceResponse("event-one"));
    submit(source());
    await settle();
    fetchMock.mockRejectedValueOnce(new Error("lost response"));
    button(source(), "Generate draft")!.props.onClick!();
    await settle();
    expect(button(source(), "Generate draft")).toBeUndefined();
    expect(elements(source(), "tbody")).toHaveLength(0);
  });

  it.each(["KU", "AR"])("localizes reload guidance and the panel direction in %s", (language) => {
    start();
    expect(source(language)?.props.dir).toBe("rtl");
    const notice = elements(source(language), "p").find((element) => element.props.role === "status");
    expect(notice?.props.children).not.toBe("Find events for the selected filters before generating a draft.");
    expect(notice?.props.children).toEqual(expect.any(String));
  });
});

describe("tuition financial report selection", () => {
  const loadYear = async (year: string) => {
    input(report(), 0, year);
    fetchMock.mockResolvedValueOnce(reportResponse(year));
    button(report(), "Generate report")!.props.onClick!();
    await settle();
  };

  it("hides prior-year PDF and pagination immediately, including a stale print handler", async () => {
    await loadYear("2025-2026");
    const print = button(report(), "Print / Save PDF")!;
    const next = button(report(), "Next")!;
    const open = vi.fn();
    vi.stubGlobal("window", { open });
    input(report(), 0, "2026-2027");
    expect(button(report(), "Print / Save PDF")).toBeUndefined();
    expect(button(report(), "Next")).toBeUndefined();
    expect(elements(report(), "tbody")).toHaveLength(0);
    await print.props.onClick!();
    await next.props.onClick!();
    expect(open).not.toHaveBeenCalled();
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("does not publish a delayed page or view response after a year edit", async () => {
    await loadYear("2025-2026");
    const pending = delayedResponse();
    fetchMock.mockReturnValueOnce(pending.promise);
    button(report(), "Next")!.props.onClick!();
    input(report(), 0, "2026-2027");
    pending.resolve(reportResponse("old-page"));
    await settle();
    expect(button(report(), "Print / Save PDF")).toBeUndefined();
    expect(elements(report(), "tbody")).toHaveLength(0);
    await loadYear("2026-2027");
    expect(button(report(), "Print / Save PDF")).toBeDefined();
    expect(fetchMock.mock.calls.at(-1)![0]).toContain("year=2026-2027");
  });

  it.each(["http", "network", "page"])("invalidates same-scope totals, print and paging during and after a failed %s refresh", async (failure) => {
    await loadYear("2025-2026");
    const old = report();
    const print = button(old, "Print / Save PDF")!;
    const next = button(old, "Next")!;
    const oldGenerate = button(old, "Generate report")!;
    expect(elements(old,"tbody")).toHaveLength(1);
    expect(elements(old,"p").some((p)=>p.props.children==="2025-2026")).toBe(true);
    const open = vi.fn();
    vi.stubGlobal("window", {open});
    // Keep the new refresh pending, including a deferred transport failure.
    let resolve!: (value: Response)=>void;
    let reject!: (reason: Error)=>void;
    const pending = new Promise<Response>((ok,fail)=>{resolve=ok;reject=fail;});
    fetchMock.mockReturnValueOnce(pending);
    (failure==="page"?next:oldGenerate).props.onClick!();
    expect(elements(report(),"tbody")).toHaveLength(0);
    expect(elements(report(),"p").some((p)=>p.props.children==="2025-2026")).toBe(false);
    expect(button(report(),"Print / Save PDF")).toBeUndefined();
    await print.props.onClick!();
    expect(open).not.toHaveBeenCalled();
    if(failure==="network")reject(new Error("network unavailable"));
    else resolve(Response.json({error:"report_query_failed"},{status:503}));
    await settle();
    const failed = report();
    expect(elements(failed,"tbody")).toHaveLength(0);
    expect(elements(failed,"p").some((p)=>p.props.children==="2025-2026")).toBe(false);
    expect(elements(failed,"p").some((p)=>p.props.role==="alert")).toBe(true);
    expect(elements(failed,"p").some((p)=>p.props.role==="status")).toBe(true);
    expect(button(failed,"Print / Save PDF")).toBeUndefined();
    expect(button(failed,"Next")).toBeUndefined();
    // Captured handlers for the invalid report must not become usable again,
    // either after failure or after a successful retry of exactly those filters.
    await print.props.onClick!();await next.props.onClick!();await oldGenerate.props.onClick!();
    expect(open).not.toHaveBeenCalled();
    expect(fetchMock).toHaveBeenCalledTimes(2);
    fetchMock.mockResolvedValueOnce(reportResponse("fresh-result"));
    button(failed,"Generate report")!.props.onClick!();
    await settle();
    const fresh = report();
    expect(button(fresh,"Print / Save PDF")).toBeDefined();
    expect(elements(fresh,"p").some((p)=>p.props.children==="fresh-result")).toBe(true);
    await print.props.onClick!();await next.props.onClick!();await oldGenerate.props.onClick!();
    expect(open).not.toHaveBeenCalled();
    expect(fetchMock).toHaveBeenCalledTimes(3);
  });

  it.each(["KU","AR"])("shows localized refresh failure without stale report contents in %s",async language=>{
    input(report(language),0,"2025-2026");
    fetchMock.mockResolvedValueOnce(reportResponse("initial-result"));
    elements(report(language),"button")[0].props.onClick!();
    await settle();
    const translated=report(language);
    expect(elements(translated,"tbody")).toHaveLength(1);
    expect(elements(translated,"p").some(p=>p.props.children==="initial-result")).toBe(true);
    const generate=elements(translated,"button")[0];
    fetchMock.mockRejectedValueOnce(new Error("network unavailable"));
    generate.props.onClick!();
    await settle();
    const failed=report(language);
    expect(failed.props.dir).toBe("rtl");
    expect(elements(failed,"tbody")).toHaveLength(0);
    expect(elements(failed,"button")).toHaveLength(1);
    const alert=elements(failed,"p").find(p=>p.props.role==="alert");
    expect(alert?.props.children).toEqual(expect.any(String));
    expect(alert?.props.children).not.toBe("network unavailable");
    expect(elements(failed,"p").find(p=>p.props.role==="status")?.props.children).not.toBe("Generate the report for the selected filters before printing.");
  });

  it("prints precisely the newly generated report and keeps filters locked until the PDF arrives", async () => {
    await loadYear("2025-2026");
    await loadYear("2026-2027");
    const popup = { document: { open: vi.fn(), write: vi.fn(), close: vi.fn() }, close: vi.fn(), setTimeout: vi.fn(), opener: {} };
    vi.stubGlobal("window", { open: vi.fn().mockReturnValue(popup) });
    const pending = delayedResponse();
    fetchMock.mockReturnValueOnce(pending.promise);
    button(report(), "Print / Save PDF")!.props.onClick!();
    expect(elements(report(), "input")[0].props.disabled).toBe(true);
    expect(fetchMock.mock.calls[2][0]).toContain("year=2026-2027");
    expect(fetchMock.mock.calls[2][0]).toContain("format=pdf");
    pending.resolve(new Response("<p>Correct report</p>"));
    await settle();
    expect(popup.document.write).toHaveBeenCalledWith("<p>Correct report</p>");
    expect(elements(report(), "input")[0].props.disabled).toBe(false);
  });

  it.each(["KU","AR"])("shows localized reload guidance with RTL for %s and no permission bypass", async (language) => {
    await loadYear("2025-2026");
    select(report(), "17");
    const rendered = report(language);
    expect(rendered.props.dir).toBe("rtl");
    const notice=elements(rendered,"p").find((element)=>element.props.role==="status");
    expect(notice?.props.children).toEqual(expect.any(String));
    expect(notice?.props.children).not.toBe("Generate the report for the selected filters before printing.");
    expect(elements(report(language,false),"p").find((element)=>element.props.role==="status")).toBeUndefined();
  });
});
