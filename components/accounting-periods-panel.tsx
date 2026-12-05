"use client";

import {
  useEffect,
  useState,
  type ChangeEvent,
  type FormEvent,
} from "react";

type AccountingPeriod = {
  id: string;
  period_name: string;
  financial_year: number;
  start_date: string;
  end_date: string;
  status: "open" | "closed" | "locked";
};

type AccountingPeriodRegisterProps = {
  periods: AccountingPeriod[];
  loading: boolean;
  error: string;
  canCreate: boolean;
  creating: boolean;
  createError: string;
  createSuccess: string;
  draft: PeriodDraft;
  onCreate: (event: FormEvent<HTMLFormElement>) => void;
  onDraftChange: (field: keyof PeriodDraft, value: string) => void;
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

async function fetchAccountingPeriods(): Promise<AccountingPeriod[]> {
  const response = await fetch("/api/accounting/periods", {
    cache: "no-store",
  });
  const data = await response.json();

  if (!response.ok) {
    throw new Error(data.error || "Unable to load accounting periods.");
  }

  return data.periods ?? [];
}

export function AccountingPeriodRegister({
  periods,
  loading,
  error,
  canCreate,
  creating,
  createError,
  createSuccess,
  draft,
  onCreate,
  onDraftChange,
}: AccountingPeriodRegisterProps) {
  function updateDraft(
    field: keyof PeriodDraft,
    event: ChangeEvent<HTMLInputElement | HTMLSelectElement>
  ) {
    onDraftChange(field, event.target.value);
  }

  return (
    <div className="space-y-6">
      <div>
        <h3 className="font-bold text-[#10294b]">Accounting Period Register</h3>
        <p className="mt-1 text-xs text-slate-500">
          View accounting periods and their statuses.
        </p>
      </div>

      {canCreate && (
        <form
          onSubmit={onCreate}
          className="space-y-4 rounded-xl border border-slate-200 bg-white p-5 shadow-sm"
        >
          <h4 className="font-bold text-[#10294b]">Create Accounting Period</h4>
          <div className="grid gap-4 md:grid-cols-2">
            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                Period Name *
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
                Financial Year *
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
                Period Type *
              </span>
              <select
                required
                value={draft.period_type}
                onChange={(event) => updateDraft("period_type", event)}
                className="w-full rounded-lg border border-slate-300 bg-white p-3"
              >
                <option value="">Select a period type</option>
                <option value="monthly">Monthly</option>
                <option value="quarterly">Quarterly</option>
                <option value="annual">Annual</option>
              </select>
            </label>

            <label className="block">
              <span className="mb-2 block text-sm font-semibold">
                Start Date *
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
                End Date *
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
              {createError}
            </p>
          )}
          {createSuccess && (
            <p role="status" className="text-sm text-green-700">
              {createSuccess}
            </p>
          )}
          <button
            type="submit"
            disabled={creating}
            className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66] disabled:opacity-50"
          >
            {creating ? "Creating..." : "Create Period"}
          </button>
        </form>
      )}

      {loading ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center">
          Loading accounting periods...
        </div>
      ) : error ? (
        <div
          role="alert"
          className="rounded-xl border border-red-200 bg-red-50 p-5 text-sm text-red-800"
        >
          {error}
        </div>
      ) : periods.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-12 text-center text-sm text-slate-500">
          No accounting periods are available.
        </div>
      ) : (
        <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
          <table className="w-full min-w-[700px] text-left text-sm">
            <thead className="bg-slate-100 text-xs text-slate-500">
              <tr>
                <th className="p-3">Period</th>
                <th className="p-3">Financial Year</th>
                <th className="p-3">Start Date</th>
                <th className="p-3">End Date</th>
                <th className="p-3">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {periods.map((period) => (
                <tr key={period.id}>
                  <td className="p-3 font-medium text-[#10294b]">
                    {period.period_name}
                  </td>
                  <td className="p-3">{period.financial_year}</td>
                  <td className="p-3">{period.start_date}</td>
                  <td className="p-3">{period.end_date}</td>
                  <td className="p-3 capitalize">{period.status}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

export default function AccountingPeriodsPanel({
  canCreate,
}: {
  canCreate: boolean;
}) {
  const [periods, setPeriods] = useState<AccountingPeriod[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState("");
  const [createSuccess, setCreateSuccess] = useState("");
  const [draft, setDraft] = useState<PeriodDraft>(EMPTY_PERIOD_DRAFT);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => {
      void fetchAccountingPeriods()
        .then(setPeriods)
        .catch((err: unknown) => {
          console.error("Accounting periods loading error:", err);
          setError(
            err instanceof Error
              ? err.message
              : "Unable to load accounting periods."
          );
        })
        .finally(() => setLoading(false));
    }, 0);

    return () => window.clearTimeout(timeoutId);
  }, []);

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

      try {
        setPeriods(await fetchAccountingPeriods());
        setError("");
      } catch (refreshError) {
        console.error("Accounting periods refresh error:", refreshError);
        setError(
          refreshError instanceof Error
            ? refreshError.message
            : "Unable to load accounting periods."
        );
      }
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

  return (
    <AccountingPeriodRegister
      periods={periods}
      loading={loading}
      error={error}
      canCreate={canCreate}
      creating={creating}
      createError={createError}
      createSuccess={createSuccess}
      draft={draft}
      onCreate={createPeriod}
      onDraftChange={updateDraft}
    />
  );
}
