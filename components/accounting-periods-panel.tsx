"use client";

import { useEffect, useState } from "react";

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
};

export function AccountingPeriodRegister({
  periods,
  loading,
  error,
}: AccountingPeriodRegisterProps) {
  return (
    <div className="space-y-6">
      <div>
        <h3 className="font-bold text-[#10294b]">Accounting Period Register</h3>
        <p className="mt-1 text-xs text-slate-500">
          Read-only view of accounting periods and their statuses.
        </p>
      </div>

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

export default function AccountingPeriodsPanel() {
  const [periods, setPeriods] = useState<AccountingPeriod[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    const timeoutId = window.setTimeout(() => {
      async function loadPeriods() {
        try {
          const response = await fetch("/api/accounting/periods", {
            cache: "no-store",
          });
          const data = await response.json();

          if (!response.ok) {
            throw new Error(data.error || "Unable to load accounting periods.");
          }

          setPeriods(data.periods ?? []);
        } catch (err) {
          console.error("Accounting periods loading error:", err);
          setError(
            err instanceof Error
              ? err.message
              : "Unable to load accounting periods."
          );
        } finally {
          setLoading(false);
        }
      }

      void loadPeriods();
    }, 0);

    return () => window.clearTimeout(timeoutId);
  }, []);

  return (
    <AccountingPeriodRegister
      periods={periods}
      loading={loading}
      error={error}
    />
  );
}
