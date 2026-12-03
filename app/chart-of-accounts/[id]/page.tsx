
"use client";

import { Suspense, useEffect, useState } from "react";
import Link from "next/link";
import { useParams } from "next/navigation";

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
  created_by: string | null;
  created_at: string;
  updated_at: string;
};

type RelatedAccount = {
  id: string;
  account_code: string;
  account_name: string;
  account_type: string;
  normal_balance?: string;
  is_postable?: boolean;
  is_active?: boolean;
};

type AuditRecord = {
  id: string;
  user_id: string | null;
  action: string;
  description: string | null;
  old_values: Record<string, unknown> | null;
  new_values: Record<string, unknown> | null;
  created_at: string;
};

type DetailsResponse = {
  success: boolean;
  account: Account;
  parent: RelatedAccount | null;
  children: RelatedAccount[];
  audit_history: AuditRecord[] | null;
  audit_history_available: boolean;
  error?: string;
};

function formatDate(value: string) {
  if (!value) return "—";

  const date = new Date(value);

  return Number.isNaN(date.getTime())
    ? "—"
    : date.toLocaleString();
}

function DetailItem({
  label,
  value,
}: {
  label: string;
  value: string;
}) {
  return (
    <div className="rounded-lg border border-slate-200 bg-white p-4">
      <p className="text-xs font-medium uppercase tracking-wide text-slate-500">
        {label}
      </p>
      <p className="mt-2 break-words text-sm font-semibold text-slate-800">
        {value || "—"}
      </p>
    </div>
  );
}

export default function AccountDetailsPage() {
  return (
    <Suspense
      fallback={
        <main className="flex min-h-screen items-center justify-center bg-slate-50">
          <p className="text-sm font-medium text-slate-600">
            Loading account details...
          </p>
        </main>
      }
    >
      <AccountDetailsContent />
    </Suspense>
  );
}

function AccountDetailsContent() {
  const params = useParams<{ id: string }>();
  const id = params.id;

  const [data, setData] = useState<DetailsResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    async function loadDetails() {
      try {
        setLoading(true);
        setError("");

        const response = await fetch(
          `/api/chart-of-accounts/${id}`,
          { cache: "no-store" }
        );

        const result = await response.json();

        if (!response.ok) {
          throw new Error(
            result.error || "Unable to load account details."
          );
        }

        setData(result);
      } catch (err) {
        setError(
          err instanceof Error
            ? err.message
            : "Something went wrong."
        );
      } finally {
        setLoading(false);
      }
    }

    if (id) {
      loadDetails();
    }
  }, [id]);

  if (loading) {
    return (
      <main className="min-h-screen bg-slate-50 p-6">
        <div className="mx-auto max-w-6xl rounded-xl border border-slate-200 bg-white p-8 text-center">
          <p className="text-sm text-slate-500">
            Loading account details...
          </p>
        </div>
      </main>
    );
  }

  if (error || !data) {
    return (
      <main className="min-h-screen bg-slate-50 p-6">
        <div className="mx-auto max-w-6xl">
          <Link
            href="/chart-of-accounts"
            className="text-sm font-semibold text-blue-700 hover:underline"
          >
            ← Back to Chart of Accounts
          </Link>

          <div className="mt-6 rounded-xl border border-red-200 bg-red-50 p-6">
            <h2 className="font-semibold text-red-800">
              Unable to display account
            </h2>
            <p className="mt-2 text-sm text-red-700">
              {error || "Account information was not found."}
            </p>
          </div>
        </div>
      </main>
    );
  }

  const account = data.account;

  return (
    <main className="min-h-screen bg-slate-50 px-4 py-6 sm:px-6">
      <div className="mx-auto max-w-6xl space-y-6">
        <header className="rounded-xl bg-slate-900 p-6 text-white shadow-sm">
          <p className="text-xs font-semibold uppercase tracking-widest text-blue-200">
            Soran University
          </p>

          <h1 className="mt-2 text-2xl font-bold">
            Account Details
          </h1>

          <p className="mt-1 text-sm text-slate-300">
            Chart of Accounts
          </p>
        </header>

        <Link
          href="/chart-of-accounts"
          className="inline-flex text-sm font-semibold text-blue-700 hover:underline"
        >
          ← Back to Chart of Accounts
        </Link>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-sm font-medium text-slate-500">
                {account.account_code}
              </p>

              <h2 className="mt-1 text-2xl font-bold text-slate-900">
                {account.account_name}
              </h2>

              <p className="mt-2 text-sm capitalize text-slate-500">
                {account.account_type} account
              </p>
            </div>

            <span
              className={`rounded-full px-3 py-1 text-xs font-semibold ${
                account.is_active
                  ? "bg-green-100 text-green-800"
                  : "bg-red-100 text-red-800"
              }`}
            >
              {account.is_active ? "Active" : "Inactive"}
            </span>
          </div>
        </section>

        <section className="space-y-4">
          <h2 className="text-lg font-bold text-slate-900">
            Account Information
          </h2>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
            <DetailItem
              label="Account Code"
              value={account.account_code}
            />

            <DetailItem
              label="Account Name"
              value={account.account_name}
            />

            <DetailItem
              label="Account Type"
              value={account.account_type}
            />

            <DetailItem
              label="Normal Balance"
              value={account.normal_balance}
            />

            <DetailItem
              label="Posting Status"
              value={
                account.is_postable
                  ? "Postable"
                  : "Non-postable"
              }
            />

            <DetailItem
              label="Account Status"
              value={account.is_active ? "Active" : "Inactive"}
            />

            <DetailItem
              label="Kurdish Name"
              value={account.account_name_ku || "—"}
            />

            <DetailItem
              label="Arabic Name"
              value={account.account_name_ar || "—"}
            />

            <DetailItem
              label="Created By (User ID)"
              value={account.created_by || "—"}
            />

            <DetailItem
              label="Created At"
              value={formatDate(account.created_at)}
            />

            <DetailItem
              label="Last Updated"
              value={formatDate(account.updated_at)}
            />
          </div>

          <div className="rounded-lg border border-slate-200 bg-white p-4">
            <p className="text-xs font-medium uppercase tracking-wide text-slate-500">
              Description
            </p>
            <p className="mt-2 whitespace-pre-wrap text-sm text-slate-800">
              {account.description || "No description provided."}
            </p>
          </div>
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold text-slate-900">
            Parent Account
          </h2>

          {data.parent ? (
            <Link
              href={`/chart-of-accounts/${data.parent.id}`}
              className="mt-4 block rounded-lg border border-slate-200 p-4 hover:border-blue-400 hover:bg-blue-50"
            >
              <p className="font-semibold text-blue-700">
                {data.parent.account_code}
              </p>
              <p className="mt-1 text-sm text-slate-800">
                {data.parent.account_name}
              </p>
              <p className="mt-1 text-xs capitalize text-slate-500">
                {data.parent.account_type}
              </p>
            </Link>
          ) : (
            <p className="mt-3 text-sm text-slate-500">
              This is a top-level account. It has no parent account.
            </p>
          )}
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="text-lg font-bold text-slate-900">
              Child Accounts
            </h2>
            <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-600">
              {data.children.length} accounts
            </span>
          </div>

          {data.children.length > 0 ? (
            <div className="mt-4 space-y-3">
              {data.children.map((child) => (
                <Link
                  key={child.id}
                  href={`/chart-of-accounts/${child.id}`}
                  className="block rounded-lg border border-slate-200 p-4 hover:border-blue-400 hover:bg-blue-50"
                >
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <div>
                      <p className="font-semibold text-blue-700">
                        {child.account_code}
                      </p>
                      <p className="mt-1 text-sm text-slate-800">
                        {child.account_name}
                      </p>
                      <p className="mt-1 text-xs capitalize text-slate-500">
                        {child.account_type} · {child.normal_balance}
                      </p>
                    </div>

                    <div className="flex flex-wrap gap-2">
                      <span className="rounded-full bg-slate-100 px-2 py-1 text-xs text-slate-600">
                        {child.is_postable ? "Postable" : "Non-postable"}
                      </span>
                      <span
                        className={`rounded-full px-2 py-1 text-xs ${
                          child.is_active
                            ? "bg-green-100 text-green-800"
                            : "bg-red-100 text-red-800"
                        }`}
                      >
                        {child.is_active ? "Active" : "Inactive"}
                      </span>
                    </div>
                  </div>
                </Link>
              ))}
            </div>
          ) : (
            <p className="mt-3 text-sm text-slate-500">
              This account has no child accounts.
            </p>
          )}
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold text-slate-900">
            Audit History
          </h2>

          {!data.audit_history_available ? (
            <p className="mt-3 rounded-lg bg-amber-50 p-4 text-sm text-amber-800">
              You do not have permission to view audit history.
            </p>
          ) : data.audit_history && data.audit_history.length > 0 ? (
            <div className="mt-4 space-y-4">
              {data.audit_history.map((record) => (
                <div
                  key={record.id}
                  className="rounded-lg border border-slate-200 p-4"
                >
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <span className="rounded-full bg-blue-100 px-3 py-1 text-xs font-bold uppercase text-blue-800">
                      {record.action}
                    </span>

                    <span className="text-xs text-slate-500">
                      {formatDate(record.created_at)}
                    </span>
                  </div>

                  <p className="mt-3 text-sm text-slate-800">
                    {record.description || "No description available."}
                  </p>

                  <p className="mt-2 break-all text-xs text-slate-500">
                    User ID: {record.user_id || "—"}
                  </p>

                  {record.old_values && (
                    <details className="mt-3 rounded-lg bg-slate-50 p-3">
                      <summary className="cursor-pointer text-sm font-semibold text-slate-700">
                        Previous Values
                      </summary>
                      <pre className="mt-3 overflow-x-auto whitespace-pre-wrap break-words text-xs text-slate-600">
                        {JSON.stringify(record.old_values, null, 2)}
                      </pre>
                    </details>
                  )}

                  {record.new_values && (
                    <details className="mt-2 rounded-lg bg-slate-50 p-3">
                      <summary className="cursor-pointer text-sm font-semibold text-slate-700">
                        New Values
                      </summary>
                      <pre className="mt-3 overflow-x-auto whitespace-pre-wrap break-words text-xs text-slate-600">
                        {JSON.stringify(record.new_values, null, 2)}
                      </pre>
                    </details>
                  )}
                </div>
              ))}
            </div>
          ) : (
            <p className="mt-3 text-sm text-slate-500">
              No audit history is available for this account.
            </p>
          )}
        </section>

        <footer className="py-4 text-center text-xs text-slate-400">
          SU-IFMS · Soran University Development Preview
        </footer>
      </div>
    </main>
  );
}
