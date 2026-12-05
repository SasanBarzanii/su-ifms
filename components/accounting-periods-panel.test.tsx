import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  AccountingPeriodRegister,
  closeAccountingPeriodRequest,
  lockAccountingPeriodRequest,
} from "./accounting-periods-panel";

type RegisterProps = ComponentProps<typeof AccountingPeriodRegister>;

const defaultProps: RegisterProps = {
  periods: [],
  loading: false,
  error: "",
  canCreate: false,
  canClose: false,
  lockingPeriodId: null,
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

afterEach(() => {
  vi.unstubAllGlobals();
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
