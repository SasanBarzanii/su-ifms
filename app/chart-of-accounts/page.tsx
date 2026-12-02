
"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";

type Account = {
  id: string;
  account_code: string;
  account_name: string;
  account_name_ku: string | null;
  account_name_ar: string | null;
  account_type: string;
  normal_balance: string;
  parent_id: string | null;
  description: string | null;
  is_postable: boolean;
  is_active: boolean;
  created_at: string;
  updated_at: string;
};

const accountTypes = [
  "asset",
  "liability",
  "equity",
  "revenue",
  "expense",
];

export default function ChartOfAccountsPage() {
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [search, setSearch] = useState("");
  const [type, setType] = useState("");
  const [status, setStatus] = useState("active");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const loadAccounts = useCallback(async () => {
    setLoading(true);
    setError("");

    try {
      const params = new URLSearchParams();

      if (search.trim()) params.set("q", search.trim());
      if (type) params.set("type", type);
      if (status) params.set("status", status);

      const response = await fetch(
        `/api/chart-of-accounts?${params.toString()}`,
        { cache: "no-store" }
      );

      const data = await response.json();

      if (!response.ok) {
        throw new Error(data.error || "Unable to load accounts.");
      }

      setAccounts(data.accounts ?? []);
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : "Unable to load the Chart of Accounts."
      );
    } finally {
      setLoading(false);
    }
  }, [search, type, status]);

  useEffect(() => {
    loadAccounts();
  }, [loadAccounts]);

  const activeCount = accounts.filter((a) => a.is_active).length;
  const inactiveCount = accounts.filter((a) => !a.is_active).length;
  const postableCount = accounts.filter(
    (a) => a.is_postable && a.is_active
  ).length;

  function parentName(parentId: string | null) {
    if (!parentId) return "Top-level account";

    const parent = accounts.find((account) => account.id === parentId);

    return parent
      ? `${parent.account_code} — ${parent.account_name}`
      : "Parent account";
  }

  return (
    <main className="min-h-screen bg-slate-100 text-slate-800">
      <header className="bg-[#10294b] px-5 py-6 text-white md:px-8">
        <div className="mx-auto max-w-7xl">
          <Link
            href="/"
            className="text-sm text-blue-200 hover:text-white"
          >
            ← Back to Dashboard
          </Link>

          <p className="mt-5 text-xs tracking-widest text-blue-200">
            SORAN UNIVERSITY · SU-IFMS
          </p>

          <h1 className="mt-2 text-2xl font-bold md:text-3xl">
            Chart of Accounts
          </h1>

          <p className="mt-2 text-sm text-blue-100">
            Manage the institution's approved financial account structure.
          </p>
        </div>
      </header>

      <div className="mx-auto max-w-7xl space-y-6 p-5 md:p-8">
        <section className="grid gap-4 sm:grid-cols-3">
          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">Active Accounts</p>
            <p className="mt-2 text-3xl font-bold text-[#10294b]">
              {activeCount}
            </p>
          </div>

          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">Inactive Accounts</p>
            <p className="mt-2 text-3xl font-bold text-slate-600">
              {inactiveCount}
            </p>
          </div>

          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">Postable Accounts</p>
            <p className="mt-2 text-3xl font-bold text-emerald-700">
              {postableCount}
            </p>
          </div>
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm md:p-7">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 className="text-lg font-bold text-[#10294b]">
                Account Register
              </h2>
              <p className="mt-1 text-sm text-slate-500">
                Search and review registered accounts.
              </p>
            </div>

            <button
              type="button"
              onClick={loadAccounts}
              disabled={loading}
              className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold hover:bg-slate-50 disabled:opacity-50"
            >
              Refresh
            </button>
          </div>

          <div className="mt-6 grid gap-4 md:grid-cols-3">
            <input
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search code or account name..."
              className="w-full rounded-lg border border-slate-300 p-3"
            />

            <select
              value={type}
              onChange={(e) => setType(e.target.value)}
              className="w-full rounded-lg border border-slate-300 bg-white p-3"
            >
              <option value="">All account types</option>
              {accountTypes.map((item) => (
                <option key={item} value={item}>
                  {item.charAt(0).toUpperCase() + item.slice(1)}
                </option>
              ))}
            </select>

            <select
              value={status}
              onChange={(e) => setStatus(e.target.value)}
              className="w-full rounded-lg border border-slate-300 bg-white p-3"
            >
              <option value="">All statuses</option>
              <option value="active">Active</option>
              <option value="inactive">Inactive</option>
            </select>
          </div>

          {error && (
            <div className="mt-5 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-700">
              {error}
            </div>
          )}

          <div className="mt-6 overflow-x-auto">
            <table className="w-full min-w-[850px] text-left text-sm">
              <thead>
                <tr className="border-b border-slate-200 bg-slate-50 text-slate-600">
                  <th className="px-4 py-3">Account Code</th>
                  <th className="px-4 py-3">Account Name</th>
                  <th className="px-4 py-3">Type</th>
                  <th className="px-4 py-3">Normal Balance</th>
                  <th className="px-4 py-3">Parent Account</th>
                  <th className="px-4 py-3">Posting</th>
                  <th className="px-4 py-3">Status</th>
                </tr>
              </thead>

              <tbody>
                {loading ? (
                  <tr>
                    <td colSpan={7} className="px-4 py-12 text-center text-slate-500">
                      Loading accounts...
                    </td>
                  </tr>
                ) : accounts.length === 0 ? (
                  <tr>
                    <td colSpan={7} className="px-4 py-12 text-center">
                      <p className="font-semibold text-slate-700">
                        No accounts found
                      </p>
                      <p className="mt-2 text-sm text-slate-500">
                        No accounts match these filters. The approved Chart of
                        Accounts can be registered when available.
                      </p>
                    </td>
                  </tr>
                ) : (
                  accounts.map((account) => (
                    <tr
                      key={account.id}
                      className="border-b border-slate-100 hover:bg-slate-50"
                    >
                      <td className="px-4 py-4 font-semibold text-[#10294b]">
                        {account.account_code}
                      </td>

                      <td className="px-4 py-4">
                        <div className="font-medium">
                          {account.account_name}
                        </div>
                        {account.account_name_ku && (
                          <div className="mt-1 text-xs text-slate-500" dir="rtl">
                            {account.account_name_ku}
                          </div>
                        )}
                      </td>

                      <td className="px-4 py-4 capitalize">
                        {account.account_type}
                      </td>

                      <td className="px-4 py-4 capitalize">
                        {account.normal_balance}
                      </td>

                      <td className="px-4 py-4 text-xs text-slate-600">
                        {parentName(account.parent_id)}
                      </td>

                      <td className="px-4 py-4">
                        {account.is_postable ? "Postable" : "Non-postable"}
                      </td>

                      <td className="px-4 py-4">
                        <span
                          className={`rounded-full px-3 py-1 text-xs font-semibold ${
                            account.is_active
                              ? "bg-emerald-50 text-emerald-700"
                              : "bg-slate-100 text-slate-600"
                          }`}
                        >
                          {account.is_active ? "Active" : "Inactive"}
                        </span>
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>

          <p className="mt-4 text-xs text-slate-400">
            SU-IFMS · Soran University · Development Preview
          </p>
        </section>
      </div>
    </main>
  );
}
