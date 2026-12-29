import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  AccountingPeriodRegister,
  EMPTY_PERIOD_AUDIT_HISTORY,
  INITIAL_PERIOD_LIST_STATE,
  closeAccountingPeriodRequest,
  lockAccountingPeriodRequest,
  periodAuditHistoryReducer,
  periodListReducer,
} from "./accounting-periods-panel";

type RegisterProps = ComponentProps<typeof AccountingPeriodRegister>;

const defaultProps: RegisterProps = {
  periods: [],
  loading: false,
  error: "",
  canCreate: false,
  canClose: false,
  canReopen: false,
  lockingPeriodId: null,
  reopeningPeriodId: null,
  canViewAuditHistory: false,
  creating: false,
  closingPeriodId: null,
  createError: "",
  createSuccess: "",
  closeError: "",
  closeSuccess: "",
  lockError: "",
  lockSuccess: "",
  auditHistoryPeriodId: null,
  auditHistory: [],
  auditHistoryAvailable: null,
  auditHistoryLoading: false,
  auditHistoryError: "",
  draft: {
    period_name: "",
    financial_year: "",
    period_type: "",
    start_date: "",
    end_date: "",
  },
  onCreate: () => {},
  onClosePeriod: () => {},
  onLockPeriod: () => {},
  onReopenPeriod: () => {},
  onDraftChange: () => {},
  onToggleAuditHistory: () => {},
};

function renderRegister(overrides: Partial<RegisterProps> = {}) {
  return renderToStaticMarkup(
    createElement(AccountingPeriodRegister, {
      ...defaultProps,
      ...overrides,
    })
  );
}

function loadedAuditHistory(periodId: string) {
  const selected = periodAuditHistoryReducer(
    EMPTY_PERIOD_AUDIT_HISTORY,
    { type: "select", periodId }
  );

  return periodAuditHistoryReducer(selected, {
    type: "loaded",
    periodId,
    available: true,
    records: [
      {
        action: "INSERT",
        description: `${periodId} period created`,
        created_at: "2026-12-05T12:00:00Z",
      },
    ],
  });
}

function loadedPeriodList(
  periods: RegisterProps["periods"],
  requestVersion = 1
) {
  const started = periodListReducer(INITIAL_PERIOD_LIST_STATE, {
    type: "request-started",
    requestVersion,
  });

  return periodListReducer(started, {
    type: "request-succeeded",
    requestVersion,
    periods,
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("Accounting period list request freshness", () => {
  const openPeriodA = {
    id: "period-a",
    period_name: "Period A",
    financial_year: 2026,
    start_date: "2026-03-01",
    end_date: "2026-03-31",
    status: "open" as const,
  };
  const closedPeriodA = { ...openPeriodA, status: "closed" as const };
  const lockedPeriodA = { ...openPeriodA, status: "locked" as const };

  it("does not let a stale Open response overwrite a completed close", () => {
    const listWithOpenPeriod = loadedPeriodList([openPeriodA]);
    const pendingList = periodListReducer(listWithOpenPeriod, {
      type: "request-started",
      requestVersion: 2,
    });
    const afterClose = periodListReducer(pendingList, {
      type: "period-transition-succeeded",
      requestVersion: 3,
      periodId: "period-a",
      status: "closed",
    });

    expect(
      periodListReducer(afterClose, {
        type: "request-succeeded",
        requestVersion: 2,
        periods: [openPeriodA],
      })
    ).toBe(afterClose);
    expect(afterClose.periods).toEqual([closedPeriodA]);
  });

  it("does not let a stale Closed response overwrite a completed lock", () => {
    const listWithClosedPeriod = loadedPeriodList([closedPeriodA]);
    const pendingList = periodListReducer(listWithClosedPeriod, {
      type: "request-started",
      requestVersion: 2,
    });
    const afterLock = periodListReducer(pendingList, {
      type: "period-transition-succeeded",
      requestVersion: 3,
      periodId: "period-a",
      status: "locked",
    });

    expect(
      periodListReducer(afterLock, {
        type: "request-succeeded",
        requestVersion: 2,
        periods: [closedPeriodA],
      })
    ).toBe(afterLock);
    expect(afterLock.periods).toEqual([lockedPeriodA]);
  });

  it("does not let a pre-creation response remove a newly created period", () => {
    const initialRequest = periodListReducer(INITIAL_PERIOD_LIST_STATE, {
      type: "request-started",
      requestVersion: 1,
    });
    const creationRefresh = periodListReducer(initialRequest, {
      type: "request-started",
      requestVersion: 2,
    });
    const createdPeriod = {
      ...openPeriodA,
      id: "period-created",
      period_name: "Created period",
    };
    const afterStaleResponse = periodListReducer(creationRefresh, {
      type: "request-succeeded",
      requestVersion: 1,
      periods: [],
    });
    const afterCurrentResponse = periodListReducer(afterStaleResponse, {
      type: "request-succeeded",
      requestVersion: 2,
      periods: [createdPeriod],
    });

    expect(afterStaleResponse).toBe(creationRefresh);
    expect(afterCurrentResponse.periods).toEqual([createdPeriod]);
  });

  it("applies the newest list response and ignores older success and failure", () => {
    const firstRequest = periodListReducer(INITIAL_PERIOD_LIST_STATE, {
      type: "request-started",
      requestVersion: 1,
    });
    const secondRequest = periodListReducer(firstRequest, {
      type: "request-started",
      requestVersion: 2,
    });
    const newestPeriods = [{ ...openPeriodA, period_name: "Newest result" }];
    const afterNewestResponse = periodListReducer(secondRequest, {
      type: "request-succeeded",
      requestVersion: 2,
      periods: newestPeriods,
    });

    expect(
      periodListReducer(afterNewestResponse, {
        type: "request-succeeded",
        requestVersion: 1,
        periods: [openPeriodA],
      })
    ).toBe(afterNewestResponse);
    expect(
      periodListReducer(afterNewestResponse, {
        type: "request-failed",
        requestVersion: 1,
        error: "stale failure",
      })
    ).toBe(afterNewestResponse);
    expect(afterNewestResponse.periods).toEqual(newestPeriods);
    expect(afterNewestResponse.loading).toBe(false);
    expect(afterNewestResponse.error).toBe("");
  });

  it("clears old filter pagination during a replacement request and after a failed read", () => {
    const initial = loadedPeriodList([openPeriodA]);
    const loaded = periodListReducer(initial, { type: "request-succeeded", requestVersion: 1, periods: [openPeriodA], pagination: { page: 1, page_size: 50, total: 101, has_more: true } });
    const pending = periodListReducer(loaded, { type: "request-started", requestVersion: 2 });
    expect(pending.pagination).toBeUndefined();
    const failure = periodListReducer(pending, { type: "request-failed", requestVersion: 2, error: "Unavailable" });
    expect(failure.pagination).toBeUndefined();
    const retry = periodListReducer(failure, { type: "request-started", requestVersion: 3 });
    const refreshed = periodListReducer(retry, { type: "request-succeeded", requestVersion: 3, periods: [], pagination: { page: 1, page_size: 50, total: 0, has_more: false } });
    expect(refreshed.pagination?.total).toBe(0);
  });

  it("keeps loading and error state unchanged for stale failures", () => {
    const firstRequest = periodListReducer(INITIAL_PERIOD_LIST_STATE, {
      type: "request-started",
      requestVersion: 1,
    });
    const currentRequest = periodListReducer(firstRequest, {
      type: "request-started",
      requestVersion: 2,
    });

    expect(
      periodListReducer(currentRequest, {
        type: "request-failed",
        requestVersion: 1,
        error: "stale failure",
      })
    ).toBe(currentRequest);
    expect(currentRequest.loading).toBe(true);

    const currentFailure = periodListReducer(currentRequest, {
      type: "request-failed",
      requestVersion: 2,
      error: "current failure",
    });

    expect(currentFailure.loading).toBe(false);
    expect(currentFailure.error).toBe("current failure");
  });
});

describe("Accounting period audit-history lifecycle updates", () => {
  it("retains earlier history while adding another page and preserves it on retry failure",()=>{
    const first=loadedAuditHistory("period-a");
    const pending=periodAuditHistoryReducer(first,{type:"more",periodId:"period-a"});
    const more=periodAuditHistoryReducer(pending,{type:"loaded",periodId:"period-a",available:true,records:[{action:"UPDATE",description:"older",created_at:"2026-12-01T00:00:00Z"}],append:true,cursor:null});
    expect(more.records.map(x=>x.description)).toEqual(["period-a period created","older"]);
    expect(periodAuditHistoryReducer(more,{type:"failed",periodId:"period-a",error:"retry",preserve:true}).records).toEqual(more.records);
  });
  it("preserves period B history when a pending close of A succeeds", () => {
    const historyWhileCloseIsPending = loadedAuditHistory("period-a");
    const historyForB = periodAuditHistoryReducer(
      historyWhileCloseIsPending,
      { type: "select", periodId: "period-b" }
    );
    const loadedHistoryForB = periodAuditHistoryReducer(historyForB, {
      type: "loaded",
      periodId: "period-b",
      available: true,
      records: [
        {
          action: "INSERT",
          description: "period-b period created",
          created_at: "2026-12-05T12:00:00Z",
        },
      ],
    });

    const result = periodAuditHistoryReducer(loadedHistoryForB, {
      type: "period-closed",
      periodId: "period-a",
    });

    expect(result).toBe(loadedHistoryForB);
    expect(result.periodId).toBe("period-b");
    expect(result.records[0].description).toBe("period-b period created");
    expect(historyWhileCloseIsPending.periodId).toBe("period-a");
  });

  it("preserves period B history when a pending lock of A succeeds", () => {
    const historyWhileLockIsPending = loadedAuditHistory("period-a");
    const historyForB = periodAuditHistoryReducer(
      historyWhileLockIsPending,
      { type: "select", periodId: "period-b" }
    );
    const loadedHistoryForB = periodAuditHistoryReducer(historyForB, {
      type: "loaded",
      periodId: "period-b",
      available: true,
      records: [
        {
          action: "INSERT",
          description: "period-b period created",
          created_at: "2026-12-05T12:00:00Z",
        },
      ],
    });

    const result = periodAuditHistoryReducer(loadedHistoryForB, {
      type: "period-locked",
      periodId: "period-a",
    });

    expect(result).toBe(loadedHistoryForB);
    expect(result.periodId).toBe("period-b");
    expect(result.records[0].description).toBe("period-b period created");
    expect(historyWhileLockIsPending.periodId).toBe("period-a");
  });

  it.each([
    ["close", "period-closed"],
    ["lock", "period-locked"],
  ] as const)("clears selected A history after a successful %s", (_, type) => {
    const selectedHistory = loadedAuditHistory("period-a");

    expect(
      periodAuditHistoryReducer(selectedHistory, {
        type,
        periodId: "period-a",
      })
    ).toEqual(EMPTY_PERIOD_AUDIT_HISTORY);
  });

});

describe("Accounting Period register display", () => {
  it("renders the empty state when no periods are available", () => {
    const markup = renderRegister();

    expect(markup).toContain("No accounting periods are available.");
  });

  it("renders the verified period statuses in the register", () => {
    const markup = renderRegister({
      periods: [
        {
          id: "open",
          period_name: "Open period",
          financial_year: 2026,
          start_date: "2026-03-01",
          end_date: "2026-03-31",
          status: "open",
        },
        {
          id: "closed",
          period_name: "Closed period",
          financial_year: 2026,
          start_date: "2026-02-01",
          end_date: "2026-02-28",
          status: "closed",
        },
        {
          id: "locked",
          period_name: "Locked period",
          financial_year: 2026,
          start_date: "2026-01-01",
          end_date: "2026-01-31",
          status: "locked",
        },
      ],
    });

    expect(markup).toContain("Open period");
    expect(markup).toContain("Closed period");
    expect(markup).toContain("Locked period");
    expect(markup).toContain("open");
    expect(markup).toContain("closed");
    expect(markup).toContain("locked");
  });

  it("shows creation controls only to users with accounting.create", () => {
    const viewOnlyMarkup = renderRegister();
    const createMarkup = renderRegister({ canCreate: true });

    expect(viewOnlyMarkup).not.toContain("Create Accounting Period");
    expect(createMarkup).toContain("Create Accounting Period");
    expect(createMarkup).toContain("monthly");
    expect(createMarkup).toContain("quarterly");
    expect(createMarkup).toContain("annual");
    expect(createMarkup).not.toContain("closed_by");
    expect(createMarkup).not.toContain("created_by");
  });

  it("shows closing controls only for open periods to users with accounting.close_period", () => {
    const periods = [
      {
        id: "open",
        period_name: "Open period",
        financial_year: 2026,
        start_date: "2026-03-01",
        end_date: "2026-03-31",
        status: "open" as const,
      },
      {
        id: "closed",
        period_name: "Closed period",
        financial_year: 2026,
        start_date: "2026-02-01",
        end_date: "2026-02-28",
        status: "closed" as const,
      },
    ];

    const viewOnlyMarkup = renderRegister({ periods });
    const closeMarkup = renderRegister({ periods, canClose: true });

    expect(viewOnlyMarkup).not.toContain("Close period");
    expect(closeMarkup).toContain("Close period");
    expect(closeMarkup.match(/Close period/g)).toHaveLength(1);
  });

  it("shows reopen controls independently of audit-history permission", () => {
    const periods = [
      {
        id: "closed",
        period_name: "Closed period",
        financial_year: 2026,
        start_date: "2026-02-01",
        end_date: "2026-02-28",
        status: "closed" as const,
      },
      {
        id: "locked",
        period_name: "Locked period",
        financial_year: 2026,
        start_date: "2026-01-01",
        end_date: "2026-01-31",
        status: "locked" as const,
      },
    ];

    const withoutAuditPermission = renderRegister({ periods, canReopen: true });
    const withAuditPermission = renderRegister({
      periods,
      canReopen: true,
      canViewAuditHistory: true,
    });

    expect(withoutAuditPermission.match(/Reopen period/g)).toHaveLength(2);
    expect(withAuditPermission.match(/Reopen period/g)).toHaveLength(2);
    expect(withAuditPermission.match(/View history/g)).toHaveLength(2);
  });

  it("shows reopening progress and disables competing period actions", () => {
    const markup = renderRegister({
      canClose: true,
      canReopen: true,
      reopeningPeriodId: "period-1",
      periods: [
        {
          id: "period-1",
          period_name: "Locked period",
          financial_year: 2026,
          start_date: "2026-01-01",
          end_date: "2026-01-31",
          status: "locked",
        },
      ],
    });

    expect(markup).toContain("Reopening...");
    expect(markup).toContain("disabled");
  });

  it("shows locking controls only for closed periods to users with accounting.close_period", () => {
    const periods = [
      {
        id: "open",
        period_name: "Open period",
        financial_year: 2026,
        start_date: "2026-03-01",
        end_date: "2026-03-31",
        status: "open" as const,
      },
      {
        id: "closed",
        period_name: "Closed period",
        financial_year: 2026,
        start_date: "2026-02-01",
        end_date: "2026-02-28",
        status: "closed" as const,
      },
      {
        id: "locked",
        period_name: "Locked period",
        financial_year: 2026,
        start_date: "2026-01-01",
        end_date: "2026-01-31",
        status: "locked" as const,
      },
    ];

    const viewOnlyMarkup = renderRegister({ periods });
    const lockMarkup = renderRegister({ periods, canClose: true });

    expect(viewOnlyMarkup).not.toContain("Lock period");
    expect(lockMarkup).toContain("Lock period");
    expect(lockMarkup.match(/Lock period/g)).toHaveLength(1);
    expect(lockMarkup).toContain("Close period");
  });

  it("keeps close and lock failures visible alongside selected audit history", () => {
    const markup = renderRegister({
      canViewAuditHistory: true,
      closeError: "Unable to close accounting period.",
      lockError: "Unable to lock accounting period.",
      periods: [
        {
          id: "period-a",
          period_name: "Open period",
          financial_year: 2026,
          start_date: "2026-03-01",
          end_date: "2026-03-31",
          status: "open",
        },
      ],
      auditHistoryPeriodId: "period-a",
      auditHistory: [
        {
          action: "INSERT",
          description: "Period created",
          created_at: "2026-03-01T12:00:00Z",
        },
      ],
    });

    expect(markup).toContain("Unable to close accounting period.");
    expect(markup).toContain("Unable to lock accounting period.");
    expect(markup).toContain("Period created");
  });

  it("sends the close request with an explicitly empty body", async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        success: true,
        message: "Accounting period closed.",
      }),
    });
    vi.stubGlobal("fetch", fetchMock);

    await closeAccountingPeriodRequest("period-id");

    expect(fetchMock).toHaveBeenCalledWith(
      "/api/accounting/periods/period-id/close",
      { method: "POST", body: null }
    );
  });

  it("sends the lock request with an explicitly empty body", async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        success: true,
        message: "Accounting period locked.",
      }),
    });
    vi.stubGlobal("fetch", fetchMock);

    await lockAccountingPeriodRequest("period-id");

    expect(fetchMock).toHaveBeenCalledWith(
      "/api/accounting/periods/period-id/lock",
      { method: "POST", body: null }
    );
  });

  it.each([
    ["close", closeAccountingPeriodRequest, "Unable to close accounting period."],
    ["lock", lockAccountingPeriodRequest, "Unable to lock accounting period."],
  ] as const)("surfaces %s request failures to its handler", async (_, request, error) => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: false,
      json: async () => ({ error }),
    });
    vi.stubGlobal("fetch", fetchMock);

    await expect(request("period-id")).rejects.toThrow(error);
  });

  it("does not expose audit records without audit.view", () => {
    const markup = renderRegister({
      periods: [
        {
          id: "period-1",
          period_name: "December 2026",
          financial_year: 2026,
          start_date: "2026-12-01",
          end_date: "2026-12-31",
          status: "open",
        },
      ],
      auditHistoryPeriodId: "period-1",
      auditHistory: [
        {
          action: "INSERT",
          description: "Period created",
          created_at: "2026-12-05T12:00:00Z",
        },
      ],
    });

    expect(markup).toContain("Audit history permission required");
    expect(markup).not.toContain("View history");
    expect(markup).not.toContain("Period created");
  });

  it("shows only the approved audit-history fields", () => {
    const markup = renderRegister({
      canViewAuditHistory: true,
      periods: [
        {
          id: "period-1",
          period_name: "December 2026",
          financial_year: 2026,
          start_date: "2026-12-01",
          end_date: "2026-12-31",
          status: "open",
        },
      ],
      auditHistoryPeriodId: "period-1",
      auditHistory: [
        {
          action: "INSERT",
          description: "Period created",
          created_at: "2026-12-05T12:00:00Z",
        },
      ],
    });

    expect(markup).toContain("Period created");
    expect(markup).toContain("2026-12-05T12:00:00Z");
    expect(markup).not.toContain("User ID");
    expect(markup).not.toContain("Previous Values");
    expect(markup).not.toContain("New Values");
  });

  it("shows the empty state for an expanded period with no audit records", () => {
    const markup = renderRegister({
      canViewAuditHistory: true,
      periods: [
        {
          id: "period-1",
          period_name: "December 2026",
          financial_year: 2026,
          start_date: "2026-12-01",
          end_date: "2026-12-31",
          status: "open",
        },
      ],
      auditHistoryPeriodId: "period-1",
      auditHistoryAvailable: true,
    });

    expect(markup).toContain(
      "No audit history is available for this period."
    );
  });
});

describe("Accounting Periods translation", () => {
  it("renders complete Sorani controls, states and messages without translating the saved name", () => {
    const markup = renderRegister({
      language: "KU", canCreate: true, canClose: true, canReopen: true,
      periods: [{ id: "p", period_name: "Synthetic fiscal year", financial_year: 2026, start_date: "2026-10-01", end_date: "2026-10-31", status: "closed" }],
      closeError: "The period cannot be closed in its current state or while pending journals remain.",
    });
    expect(markup).toContain('lang="ckb" dir="rtl"');
    expect(markup).toContain("دروستکردنی ماوەی ژمێریاری");
    expect(markup).toContain("قفڵکردنی ماوە");
    expect(markup).toContain("ساڵی دارایی");
    expect(markup).toContain("تۆماری ژمێریاری چاوەڕوان");
    expect(markup).toContain("Synthetic fiscal year");
    expect(markup).not.toContain("pending journals");
  });

  it("renders Arabic errors and loading states even for unknown upstream error text", () => {
    const markup = renderRegister({ language: "AR", canCreate: true, loading: true, createError: "unrecognized upstream string" });
    expect(markup).toContain('lang="ar" dir="rtl"');
    expect(markup).toContain("تعذّر إنشاء الفترة المحاسبية.");
    expect(markup).toContain("جارٍ تحميل الفترات المحاسبية");
    expect(markup).not.toContain("upstream");
  });
});

describe("Accounting period register pagination", () => {
  it.each([{ loading: true }, { error: "Unavailable" }])("hides stale page controls during a pending or failed replacement", (state) => {
    const markup = renderRegister({ ...state, onPage: () => {}, pagination: { page: 2, page_size: 50, total: 101, has_more: true } });
    expect(markup).not.toContain("Matching records");
    expect(markup).not.toContain("101");
  });

  it("provides a text filter for historical fiscal identifiers without changing period creation", () => {
    const markup = renderRegister({ canCreate: true, onFilter: () => {} });
    expect(markup).toMatch(/<input(?=[^>]*name="financial_year")(?=[^>]*type="text")[^>]*>/);
    expect(markup).toContain('type="number"');
  });


  it("exposes page navigation beyond 1000 records, total and filters in every language", () => {
    for (const language of ["EN","KU","AR"]) {
      const html = renderRegister({
        language,
        onFilter: () => {},
        onPage: () => {},
        pagination: {page:20,page_size:50,total:1001,has_more:true}
      });
      expect(html).toContain("1001");
      expect(html).toContain('name="financial_year"');
      expect(html).toContain('name="status"');
      expect(html).toContain('name="q"');
      expect(html).not.toContain('disabled="">'+(language==="KU"?"دواتر":language==="AR"?"التالي":"Next"));
    }
  });
});
