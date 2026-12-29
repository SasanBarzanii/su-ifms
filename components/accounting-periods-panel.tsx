"use client";

import {
  Fragment,
  useCallback,
  useEffect,
  useReducer,
  useRef,
  useState,
  type ChangeEvent,
  type FormEvent,
} from "react";
import { accountingPeriodMessage, accountingPeriodText, type AccountingPeriodText } from "@/src/lib/accounting-period-copy";
import { auditActionLabel, auditDescriptionLabel } from "@/src/lib/audit-display";
import { workspaceYear, workspaceDate, workspaceTimestamp } from "@/src/lib/workspace-format";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import type { RegistryMeta } from "@/src/lib/operational-registry";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";

type AccountingPeriod = {
  id: string;
  period_name: string;
  financial_year: number | string;
  start_date: string;
  end_date: string;
  status: "open" | "closed" | "locked";
};

export type PeriodListState = {
  periods: AccountingPeriod[];
  loading: boolean;
  error: string;
  requestVersion: number;
  pagination?: RegistryMeta;
};

type PeriodListAction =
  | { type: "request-started"; requestVersion: number }
  | {
      type: "request-succeeded";
      requestVersion: number;
      periods: AccountingPeriod[];
      pagination?: RegistryMeta;
    }
  | {
      type: "request-failed";
      requestVersion: number;
      error: string;
    }
  | {
      type: "period-transition-succeeded";
      requestVersion: number;
      periodId: string;
      status: "open" | "closed" | "locked";
    };

export const INITIAL_PERIOD_LIST_STATE: PeriodListState = {
  periods: [],
  loading: true,
  error: "",
  requestVersion: 0,
};

export function periodListReducer(
  state: PeriodListState,
  action: PeriodListAction
): PeriodListState {
  switch (action.type) {
    case "request-started":
      return action.requestVersion > state.requestVersion
        ? { ...state, pagination: undefined, requestVersion: action.requestVersion, loading: true, error: "" }
        : state;
    case "request-succeeded":
      return action.requestVersion === state.requestVersion
        ? {
            ...state,
            periods: action.periods,
            pagination: action.pagination,
            loading: false,
            error: "",
          }
        : state;
    case "request-failed":
      return action.requestVersion === state.requestVersion
        ? { ...state, pagination: undefined, loading: false, error: action.error }
        : state;
    case "period-transition-succeeded":
      return action.requestVersion > state.requestVersion
        ? {
            ...state,
            requestVersion: action.requestVersion,
            loading: false,
            periods: state.periods.map((period) =>
              period.id === action.periodId
                ? { ...period, status: action.status }
                : period
            ),
          }
        : state;
  }
}

type AuditHistoryRecord = {
  action: string;
  description: string | null;
  created_at: string;
};

export type PeriodAuditHistoryState = {
  periodId: string | null;
  cursor?: {at:string;id:string}|null;
  records: AuditHistoryRecord[];
  available: boolean | null;
  loading: boolean;
  error: string;
};

type PeriodAuditHistoryAction =
  | { type: "select"; periodId: string }
  | {
      type: "loaded";
      periodId: string;
      available: boolean;
      records: AuditHistoryRecord[];
      cursor?: {at:string;id:string}|null;
      append?: boolean;
    }
  | { type: "more"; periodId:string }
  | { type: "failed"; periodId: string; error: string; preserve?: boolean }
  | { type: "period-closed"; periodId: string }
  | { type: "period-locked"; periodId: string }
  | { type: "toggle-closed"; periodId: string };

export const EMPTY_PERIOD_AUDIT_HISTORY: PeriodAuditHistoryState = {
  periodId: null,
  records: [],
  available: null,
  loading: false,
  error: "",
};

export function periodAuditHistoryReducer(
  state: PeriodAuditHistoryState,
  action: PeriodAuditHistoryAction
): PeriodAuditHistoryState {
  switch (action.type) {
    case "select":
      return {
        ...EMPTY_PERIOD_AUDIT_HISTORY,
        periodId: action.periodId,
        loading: true,
      };
    case "more":
      return state.periodId===action.periodId?{...state,loading:true,error:""}:state;
    case "loaded":
      return state.periodId === action.periodId
        ? {
            ...state,
            records: action.append&&action.available?[...state.records,...action.records]:action.records,
            ...(action.cursor!==undefined?{cursor:action.cursor}:{}),
            available: action.available,
            loading: false,
            error: "",
          }
        : state;
    case "failed":
      return state.periodId === action.periodId
        ? {
            ...state,
            records: action.preserve?state.records:[],
            available: action.preserve?state.available:null,
            loading: false,
            error: action.error,
          }
        : state;
    case "period-closed":
    case "period-locked":
    case "toggle-closed":
      return state.periodId === action.periodId
        ? EMPTY_PERIOD_AUDIT_HISTORY
        : state;
  }
}

type AccountingPeriodRegisterProps = {
  language?: string;
  periods: AccountingPeriod[];
  loading: boolean;
  error: string;
  canCreate: boolean;
  canClose: boolean;
  canReopen: boolean;
  lockingPeriodId: string | null;
  reopeningPeriodId: string | null;
  canViewAuditHistory: boolean;
  creating: boolean;
  closingPeriodId: string | null;
  createError: string;
  createSuccess: string;
  closeError: string;
  closeSuccess: string;
  lockError: string;
  lockSuccess: string;
  auditHistoryPeriodId: string | null;
  auditHistory: AuditHistoryRecord[];
  auditHistoryAvailable: boolean | null;
  auditHistoryLoading: boolean;
  auditHistoryError: string;
  draft: PeriodDraft;
  onCreate: (event: FormEvent<HTMLFormElement>) => void;
  onClosePeriod: (periodId: string) => void;
  onLockPeriod: (periodId: string) => void;
  onReopenPeriod: (periodId: string) => void;
  onDraftChange: (field: keyof PeriodDraft, value: string) => void;
  onToggleAuditHistory: (periodId: string) => void;
  auditHistoryHasMore?: boolean;
  onMoreAuditHistory?: (periodId:string)=>void;
  pagination?: RegistryMeta;
  onPage?: (page: number) => void;
  onFilter?: (query: { financial_year: string; status: string; q: string }) => void;
};

type PeriodDraft = {
  period_name: string;
  financial_year: string;
  period_type: string;
  start_date: string;
  end_date: string;
};

const EMPTY_PERIOD_DRAFT: PeriodDraft = {
  period_name: "",
  financial_year: "",
  period_type: "",
  start_date: "",
  end_date: "",
};

type PeriodQuery = { page: number; financial_year: string; status: string; q: string };

async function fetchAccountingPeriods(query: PeriodQuery): Promise<{periods: AccountingPeriod[]; pagination: RegistryMeta}> {
  const params = new URLSearchParams({ page: String(query.page) });
  if (query.financial_year) params.set("financial_year", query.financial_year);
  if (query.status) params.set("status", query.status);
  if (query.q) params.set("q", query.q);
  const response = await fetch("/api/accounting/periods?" + params, {
    cache: "no-store",
  });
  const data = await response.json();

  if (!response.ok) {
    throw new Error(data.error || "Unable to load accounting periods.");
  }

  if (!Array.isArray(data.periods) || !data.pagination || data.pagination.page !== query.page) {
    throw new Error("Unable to load accounting periods.");
  }
  return { periods: data.periods, pagination: data.pagination };
}

async function fetchAccountingPeriodAuditHistory(
  periodId: string, next?:{at:string;id:string}
): Promise<{ available: boolean; records: AuditHistoryRecord[]; cursor?:{at:string;id:string}|null }> {
  const response = await fetch(
    `/api/accounting/periods/${encodeURIComponent(periodId)}/audit-history${next?"?"+new URLSearchParams({before_at:next.at,before_id:next.id}):""}`,
    { cache: "no-store" }
  );
  const data = await response.json();

  if (!response.ok) {
    throw new Error(
      data.error || "Unable to load accounting period audit history."
    );
  }

  if (data.audit_history_available !== true) {
    return { available: false, records: [] };
  }

  return {
    available: true,
    records: Array.isArray(data.audit_history) ? data.audit_history : [],
    cursor:data.next_cursor??null,
  };
}

export async function closeAccountingPeriodRequest(periodId: string) {
  const response = await fetch(
    `/api/accounting/periods/${encodeURIComponent(periodId)}/close`,
    { method: "POST", body: null }
  );
  const data = await response.json();

  if (!response.ok) {
    throw new Error(data.error || "Unable to close accounting period.");
  }

  return data;
}

export async function lockAccountingPeriodRequest(periodId: string) {
  const response = await fetch(
    `/api/accounting/periods/${encodeURIComponent(periodId)}/lock`,
    { method: "POST", body: null }
  );
  const data = await response.json();

  if (!response.ok) {
    throw new Error(data.error || "Unable to lock accounting period.");
  }

  return data;
}

export function AccountingPeriodRegister({
  language = "EN",
  periods,
  loading,
  error,
  canCreate,
  canClose,
  canReopen,
  lockingPeriodId,
  reopeningPeriodId,
  canViewAuditHistory,
  creating,
  closingPeriodId,
  createError,
  createSuccess,
  closeError,
  closeSuccess,
  lockError,
  lockSuccess,
  auditHistoryPeriodId,
  auditHistory,
  auditHistoryAvailable,
  auditHistoryLoading,
  auditHistoryError,
  draft,
  onCreate,
  onClosePeriod,
  onLockPeriod,
  onReopenPeriod,
  onDraftChange,
  onToggleAuditHistory,
  auditHistoryHasMore,onMoreAuditHistory,pagination,onPage,onFilter,
}: AccountingPeriodRegisterProps) {
  const t = (key: AccountingPeriodText) => accountingPeriodText(key, language);
  const message = (value: string, fallback: AccountingPeriodText) => accountingPeriodMessage(value, fallback, language);
  function updateDraft(
    field: keyof PeriodDraft,
    event: ChangeEvent<HTMLInputElement | HTMLSelectElement>
  ) {
    onDraftChange(field, event.target.value);
  }

  return (
    <section {...workspaceLanguage(language)} className="space-y-6">
      <div>
        <h3 className="font-bold text-[#10294b]">{t("Accounting Period Register")}</h3>
        <p className="mt-1 text-xs text-slate-500">
          {t("View accounting periods and their statuses.")}
        </p>
      </div>

      {canCreate && (
        <form
          onSubmit={onCreate}
          className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm"
        >
          <h4 className="font-bold text-[#10294b]">{t("Create Accounting Period")}</h4>
          <div className="grid gap-4 md:grid-cols-2">
            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                {t("Period Name *")}
              </span>
              <input
                required
                value={draft.period_name}
                onChange={(event) => updateDraft("period_name", event)}
                className="w-full rounded-lg border border-slate-300 p-3"
              />
            </label>

            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                {t("Financial Year")} *
              </span>
              <input
                type="number"
                step="any"
                required
                value={draft.financial_year}
                onChange={(event) => updateDraft("financial_year", event)}
                className="w-full rounded-lg border border-slate-300 p-3"
              />
            </label>

            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                {t("Period Type *")}
              </span>
              <select
                required
                value={draft.period_type}
                onChange={(event) => updateDraft("period_type", event)}
                className="w-full rounded-lg border border-slate-300 bg-white p-3"
              >
                <option value="">{t("Select a period type")}</option>
                <option value="monthly">{t("Monthly")}</option>
                <option value="quarterly">{t("Quarterly")}</option>
                <option value="annual">{t("Annual")}</option>
              </select>
            </label>

            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                {t("Start Date")} *
              </span>
              <input
                type="date"
                required
                value={draft.start_date}
                onChange={(event) => updateDraft("start_date", event)}
                className="w-full rounded-lg border border-slate-300 p-3"
              />
            </label>

            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                {t("End Date")} *
              </span>
              <input
                type="date"
                required
                value={draft.end_date}
                onChange={(event) => updateDraft("end_date", event)}
                className="w-full rounded-lg border border-slate-300 p-3"
              />
            </label>
          </div>

          {createError && (
            <p role="alert" className="text-sm text-red-700">
              {message(createError, "Unable to create accounting period.")}
            </p>
          )}
          {createSuccess && (
            <p role="status" className="text-sm text-green-700">
              {message(createSuccess, "Accounting period created as open.")}
            </p>
          )}
          <button
            type="submit"
            disabled={creating}
            className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66] disabled:opacity-50"
          >
            {creating ? t("Creating...") : t("Create Period")}
          </button>
        </form>
      )}

      {closeError && (
        <p role="alert" className="text-sm text-red-700">
          {message(closeError, "Unable to close accounting period.")}
        </p>
      )}
      {closeSuccess && (
        <p role="status" className="text-sm text-green-700">
          {message(closeSuccess, "Accounting period closed.")}
        </p>
      )}
      {lockError && (
        <p role="alert" className="text-sm text-red-700">
          {message(lockError, "Unable to lock accounting period.")}
        </p>
      )}
      {lockSuccess && (
        <p role="status" className="text-sm text-green-700">
          {message(lockSuccess, "Accounting period locked.")}
        </p>
      )}

      {onFilter && <form className="flex flex-wrap items-end gap-3" onSubmit={event => {
        event.preventDefault();
        const fields = new FormData(event.currentTarget);
        onFilter({financial_year: String(fields.get("financial_year") ?? ""), status: String(fields.get("status") ?? ""), q: String(fields.get("q") ?? "")});
      }}>
        <label className="text-sm">{t("Financial Year")}<input name="financial_year" maxLength={20} type="text" className="mt-1 block w-full rounded border p-2" /></label>
        <label className="text-sm">{t("Status")}<select name="status" className="mt-1 block w-full rounded border p-2">
          <option value="">{t("All statuses")}</option>
          <option value="open">{t("open")}</option><option value="closed">{t("closed")}</option><option value="locked">{t("locked")}</option>
        </select></label>
        <label className="text-sm">{t("Period name search")}<input name="q" maxLength={80} className="mt-1 block w-full rounded border p-2" /></label>
        <button disabled={loading || creating || closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null} className="rounded border p-2 disabled:opacity-50">{t("Filter periods")}</button>
      </form>}
      {loading ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center">
          {t("Loading accounting periods...")}
        </div>
      ) : error ? (
        <div
          role="alert"
          className="rounded-xl border border-red-200 bg-red-50 p-5 text-sm text-red-800"
        >
          {message(error, "Unable to load accounting periods.")}
        </div>
      ) : periods.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center text-sm text-slate-500">
          {t("No accounting periods are available.")}
        </div>
      ) : (
        <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
          <table className="w-full min-w-[800px] text-start text-sm">
            <thead className="bg-slate-100 text-xs text-slate-500">
              <tr>
                <th scope="col" className="p-3">{t("Period")}</th>
                <th scope="col" className="p-3">{t("Financial Year")}</th>
                <th scope="col" className="p-3">{t("Start Date")}</th>
                <th scope="col" className="p-3">{t("End Date")}</th>
                <th scope="col" className="p-3">{t("Status")}</th>
                <th scope="col" className="p-3">{t("Audit History")}</th>
                <th scope="col" className="p-3">{t("Period Actions")}</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {periods.map((period) => {
                const isAuditHistoryOpen =
                  canViewAuditHistory && auditHistoryPeriodId === period.id;

                return (
                  <Fragment key={period.id}>
                    <tr>
                      <td className="p-3 font-medium text-[#10294b]">
                        <bdi>{period.period_name}</bdi>
                      </td>
                      <td className="p-3"><bdi>{workspaceYear(period.financial_year, language)}</bdi></td>
                      <td className="p-3"><time dateTime={period.start_date}>{workspaceDate(period.start_date, language)}</time></td>
                      <td className="p-3"><time dateTime={period.end_date}>{workspaceDate(period.end_date, language)}</time></td>
                      <td className="p-3 capitalize">{t(period.status)}</td>
                      <td className="p-3">
                        {canViewAuditHistory ? (
                          <button
                            type="button"
                            aria-expanded={isAuditHistoryOpen}
                            disabled={auditHistoryLoading}
                            onClick={() => onToggleAuditHistory(period.id)}
                            className="font-semibold text-blue-800 underline disabled:opacity-50"
                          >
                            {isAuditHistoryOpen
                              ? t("Hide history")
                              : t("View history")}
                          </button>
                        ) : (
                          <span className="text-xs text-slate-500">
                            {t("Audit history permission required")}
                          </span>
                        )}
                      </td>
                      <td className="p-3">
                        {canClose && period.status === "open" ? (
                          <button
                            type="button"
                            disabled={
                              closingPeriodId !== null ||
                              lockingPeriodId !== null ||
                              reopeningPeriodId !== null
                            }
                            onClick={() => onClosePeriod(period.id)}
                            className="font-semibold text-red-700 underline disabled:opacity-50"
                          >
                            {closingPeriodId === period.id
                              ? t("Closing...")
                              : t("Close period")}
                          </button>
                        ) : canClose && period.status === "closed" ? (
                          <button
                            type="button"
                            disabled={
                              closingPeriodId !== null ||
                              lockingPeriodId !== null ||
                              reopeningPeriodId !== null
                            }
                            onClick={() => onLockPeriod(period.id)}
                            className="font-semibold text-amber-700 underline disabled:opacity-50"
                          >
                            {lockingPeriodId === period.id
                              ? t("Locking...")
                              : t("Lock period")}
                          </button>
                        ) : null}
                        {canReopen && period.status !== "open" && (
                          <button
                            type="button"
                            disabled={closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null}
                            onClick={() => onReopenPeriod(period.id)}
                            className="ms-3 font-semibold text-blue-700 underline disabled:opacity-50"
                          >
                            {reopeningPeriodId === period.id ? t("Reopening...") : t("Reopen period")}
                          </button>
                        )}
                        {!((canClose && (period.status === "open" || period.status === "closed")) || (canReopen && period.status !== "open")) && (
                          <span className="text-xs text-slate-400">—</span>
                        )}
                      </td>
                    </tr>
                    {isAuditHistoryOpen && (
                      <tr>
                        <td colSpan={7} className="bg-slate-50 p-4">
                          {auditHistoryLoading ? (
                            <p role="status">{t("Loading audit history...")}</p>
                          ) : auditHistoryError ? (
                            <p role="alert" className="text-sm text-red-700">
                              {message(auditHistoryError, "Unable to load accounting period audit history.")}
                            </p>
                          ) : auditHistoryAvailable === false ? (
                            <p className="text-sm text-amber-800">
                              {t("You do not have permission to view audit history.")}
                            </p>
                          ) : auditHistory.length === 0 ? (
                            <p className="text-sm text-slate-500">
                              {t("No audit history is available for this period.")}
                            </p>
                          ) : (
                            <ul className="space-y-3">
                              {auditHistory.map((record, index) => (
                                <li
                                  key={`${record.created_at}-${index}`}
                                  className="rounded-lg border border-slate-200 bg-white p-3"
                                >
                                  <div className="flex flex-wrap items-center justify-between gap-2">
                                    <span className="text-xs font-bold uppercase text-blue-800">
                                      <bdi title={record.action}>{auditActionLabel(record.action, language)}</bdi>
                                    </span>
                                    <time
                                      className="text-xs text-slate-500"
                                      dateTime={record.created_at}
                                    >
                                      {workspaceTimestamp(record.created_at, language)}
                                    </time>
                                  </div>
                                  <p className="mt-2 text-sm text-slate-800">
                                    {record.description ? <bdi>{auditDescriptionLabel(record.description, language)}</bdi> : t("No description available.")}
                                  </p>
                                </li>
                              ))}
                            </ul>
                          )}
                          {auditHistoryHasMore&&!auditHistoryLoading&&<button type="button" className="mt-3 rounded border px-3 py-2 text-sm" onClick={()=>onMoreAuditHistory?.(period.id)}>{language==="KU"?"بینینی مێژووی زیاتر":language==="AR"?"تحميل المزيد من السجل":"Load more history"}</button>}
                        </td>
                      </tr>
                    )}
                  </Fragment>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
      {onPage && !loading && !error && <OperationalRegistryPager meta={pagination} onPage={onPage} loading={loading || creating || closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null} language={language}/>}
    </section>
  );
}

export default function AccountingPeriodsPanel({
  language = "EN",
  canCreate,
  canClose,
  canReopen,
  canViewAuditHistory,
}: {
  language?: string;
  canCreate: boolean;
  canClose: boolean;
  canReopen: boolean;
  canViewAuditHistory: boolean;
}) {
  const [periodList, dispatchPeriodList] = useReducer(
    periodListReducer,
    INITIAL_PERIOD_LIST_STATE
  );
  const periodListRequestVersion = useRef(0);
  const queryRef=useRef<PeriodQuery>({page: 1, financial_year: "", status: "", q: ""});
  const [creating, setCreating] = useState(false);
  const [closingPeriodId, setClosingPeriodId] = useState<string | null>(null);
  const [lockingPeriodId, setLockingPeriodId] = useState<string | null>(null);
  const [reopeningPeriodId, setReopeningPeriodId] = useState<string | null>(null);
  const [createError, setCreateError] = useState("");
  const [createSuccess, setCreateSuccess] = useState("");
  const [closeError, setCloseError] = useState("");
  const [closeSuccess, setCloseSuccess] = useState("");
  const [lockError, setLockError] = useState("");
  const [lockSuccess, setLockSuccess] = useState("");
  const [draft, setDraft] = useState<PeriodDraft>(EMPTY_PERIOD_DRAFT);
  const [auditHistory, dispatchAuditHistory] = useReducer(
    periodAuditHistoryReducer,
    EMPTY_PERIOD_AUDIT_HISTORY
  );

  const refreshPeriods = useCallback(async () => {
    const requestVersion = ++periodListRequestVersion.current;
    dispatchPeriodList({ type: "request-started", requestVersion });

    try {
      const result = await fetchAccountingPeriods(queryRef.current);
      dispatchPeriodList({
        type: "request-succeeded",
        requestVersion,
        periods: result.periods,
        pagination: result.pagination,
      });
    } catch (err) {
      console.error("Accounting periods loading error:", err);
      dispatchPeriodList({
        type: "request-failed",
        requestVersion,
        error:
          err instanceof Error
            ? err.message
            : "Unable to load accounting periods.",
      });
    }
  }, []);

  const invalidateRegister=useCallback(()=>{periodListRequestVersion.current++;},[]);
  useEffect(() => {
    const timeoutId = window.setTimeout(() => {
      void refreshPeriods();
    }, 0);

    return () => { window.clearTimeout(timeoutId); invalidateRegister(); };
  }, [refreshPeriods,invalidateRegister]);

  async function createPeriod(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setCreateError("");
    setCreateSuccess("");
    setCreating(true);

    try {
      const response = await fetch("/api/accounting/periods", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          period_name: draft.period_name,
          financial_year: Number(draft.financial_year),
          period_type: draft.period_type,
          start_date: draft.start_date,
          end_date: draft.end_date,
        }),
      });
      const data = await response.json();

      if (!response.ok) {
        throw new Error(data.error || "Unable to create accounting period.");
      }

      setCreateSuccess(data.message || "Accounting period created as open.");
      setDraft(EMPTY_PERIOD_DRAFT);
      await refreshPeriods();
    } catch (err) {
      console.error("Accounting period creation error:", err);
      setCreateError(
        err instanceof Error
          ? err.message
          : "Unable to create accounting period."
      );
    } finally {
      setCreating(false);
    }
  }

  function updateDraft(field: keyof PeriodDraft, value: string) {
    setDraft((current) => ({ ...current, [field]: value }));
  }

  async function toggleAuditHistory(periodId: string) {
    if (auditHistory.periodId === periodId) {
      dispatchAuditHistory({ type: "toggle-closed", periodId });
      return;
    }

    await loadHistory(periodId);
  }
  async function loadHistory(periodId:string,next?:{at:string;id:string}) {
    dispatchAuditHistory({ type: next?"more":"select", periodId });
    try {
      const result = await fetchAccountingPeriodAuditHistory(periodId,next);
      dispatchAuditHistory({
        type: "loaded",
        periodId,
        records: result.records,
        append: !!next,
        available: result.available,
        cursor:result.cursor??null,
      });
    } catch (err) {
      console.error("Accounting period audit history loading failed.");
      dispatchAuditHistory({
        type: "failed",
        periodId,
        preserve: !!next,
        error:
          err instanceof Error
            ? err.message
            : "Unable to load accounting period audit history.",
      });
    }
  }

  async function closePeriod(periodId: string) {
    if (closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null) return;
    setCloseError("");
    setCloseSuccess("");
    setClosingPeriodId(periodId);

    try {
      const data = await closeAccountingPeriodRequest(periodId);
      const requestVersion = ++periodListRequestVersion.current;
      dispatchPeriodList({
        type: "period-transition-succeeded",
        requestVersion,
        periodId,
        status: "closed",
      });
      setCloseSuccess(data.message || "Accounting period closed.");
      dispatchAuditHistory({ type: "period-closed", periodId });
      await refreshPeriods();
    } catch (err) {
      console.error("Accounting period close request failed.");
      setCloseError(
        err instanceof Error
          ? err.message
          : "Unable to close accounting period."
      );
    } finally {
      setClosingPeriodId(null);
    }
  }

  async function lockPeriod(periodId: string) {
    if (closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null) return;
    setLockError("");
    setLockSuccess("");
    setLockingPeriodId(periodId);

    try {
      const data = await lockAccountingPeriodRequest(periodId);
      const requestVersion = ++periodListRequestVersion.current;
      dispatchPeriodList({
        type: "period-transition-succeeded",
        requestVersion,
        periodId,
        status: "locked",
      });
      setLockSuccess(data.message || "Accounting period locked.");
      dispatchAuditHistory({ type: "period-locked", periodId });
      await refreshPeriods();
    } catch (err) {
      console.error("Accounting period lock request failed.");
      setLockError(
        err instanceof Error
          ? err.message
          : "Unable to lock accounting period."
      );
    } finally {
      setLockingPeriodId(null);
    }
  }

  async function reopenPeriod(periodId: string) {
    if (closingPeriodId !== null || lockingPeriodId !== null || reopeningPeriodId !== null) return;
    const reason = window.prompt(accountingPeriodText("Enter the reason for reopening this period:", language))?.trim();
    if (!reason) return;
    setCloseError("");
    setCloseSuccess("");
    setReopeningPeriodId(periodId);
    try {
      const response = await fetch(`/api/accounting/periods/${encodeURIComponent(periodId)}/reopen`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ reason }),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to reopen period.");
      setCloseSuccess(data.message || "Accounting period reopened.");
      await refreshPeriods();
      dispatchAuditHistory({ type: "period-closed", periodId });
    } catch (err) {
      setCloseError(err instanceof Error ? err.message : "Unable to reopen period.");
    } finally {
      setReopeningPeriodId(null);
    }
  }

  return (
    <AccountingPeriodRegister
      language={language}
      periods={periodList.periods}
      loading={periodList.loading}
      error={periodList.error}
      pagination={periodList.pagination}
      onPage={page => {queryRef.current={...queryRef.current,page};void refreshPeriods();}}
      onFilter={filter => {queryRef.current={page:1,...filter};void refreshPeriods();}}
      canCreate={canCreate}
      canClose={canClose}
      canReopen={canReopen}
      lockingPeriodId={lockingPeriodId}
      reopeningPeriodId={reopeningPeriodId}
      canViewAuditHistory={canViewAuditHistory}
      creating={creating}
      closingPeriodId={closingPeriodId}
      createError={createError}
      createSuccess={createSuccess}
      closeError={closeError}
      closeSuccess={closeSuccess}
      lockError={lockError}
      lockSuccess={lockSuccess}
      auditHistoryPeriodId={auditHistory.periodId}
      auditHistory={auditHistory.records}
      auditHistoryAvailable={auditHistory.available}
      auditHistoryLoading={auditHistory.loading}
      auditHistoryError={auditHistory.error}
      draft={draft}
      onCreate={createPeriod}
      onClosePeriod={closePeriod}
      onLockPeriod={lockPeriod}
      onReopenPeriod={reopenPeriod}
      onDraftChange={updateDraft}
      onToggleAuditHistory={toggleAuditHistory}
      auditHistoryHasMore={!!auditHistory.cursor}
      onMoreAuditHistory={id=>{if(auditHistory.cursor)void loadHistory(id,auditHistory.cursor);}}
    />
  );
}
