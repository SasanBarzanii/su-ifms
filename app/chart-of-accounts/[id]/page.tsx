
"use client";

import { accountingAccountName, accountingBalance, accountingType, useAccountingUi } from "@/components/accounting-ui-language";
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
  child_count: number;
  child_page: number;
  child_page_size: number;
  child_has_more: boolean;
  audit_history: AuditRecord[] | null;
  audit_history_available: boolean;
  error?: string;
};

function formatDate(value: string, lang: string) {
  if (!value) return "—";

  const date = new Date(value);

  return Number.isNaN(date.getTime())
    ? "—"
    : date.toLocaleString(lang);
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
  const { t, dir, lang } = useAccountingUi();
  const { id } = useParams<{ id: string }>();
  return (
    <Suspense
      fallback={
        <main dir={dir} lang={lang} className="flex min-h-screen items-center justify-center bg-slate-50">
          <p className="text-sm font-medium text-slate-600">
            {t("Loading account details...")}
          </p>
        </main>
      }
    >
      <AccountDetailsContent key={id} id={id} />
    </Suspense>
  );
}

function AccountDetailsContent({ id }: { id: string }) {
  const { t, dir, lang, language } = useAccountingUi();
  const [childPage, setChildPage] = useState(1);
  const [data, setData] = useState<DetailsResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    const controller = new AbortController();
    async function loadDetails() {
      try {
        setLoading(true);
        setError("");

        const response = await fetch(
          `/api/chart-of-accounts/${id}?child_page=${childPage}`,
          { cache: "no-store", signal: controller.signal }
        );

        const result = await response.json();

        if (!response.ok) {
          throw new Error(
            result.error || "Unable to load account details."
          );
        }

        if (!controller.signal.aborted) setData(result);
      } catch (err) {
        if (controller.signal.aborted) return;
        setData(null);
        setError(
          err instanceof Error
            ? err.message
            : "Something went wrong."
        );
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    }

    if (id) {
      loadDetails();
    }
    return () => controller.abort();
  }, [id, childPage]);

  if (loading || (data && data.child_page !== childPage)) {
    return (
      <main dir={dir} lang={lang} className="min-h-screen bg-slate-50 p-6">
        <div className="mx-auto max-w-6xl rounded-xl border border-slate-200 bg-white p-8 text-center">
          <p className="text-sm text-slate-500">
            {t("Loading account details...")}
          </p>
        </div>
      </main>
    );
  }

  if (error || !data) {
    return (
      <main dir={dir} lang={lang} className="min-h-screen bg-slate-50 p-6">
        <div className="mx-auto max-w-6xl">
          <Link
            href="/chart-of-accounts"
            className="text-sm font-semibold text-blue-700 hover:underline"
          >
            {t("← Back to Chart of Accounts")}
          </Link>

          <div className="mt-6 rounded-xl border border-red-200 bg-red-50 p-6">
            <h2 className="font-semibold text-red-800">
              {t("Unable to display account")}
            </h2>
            <p className="mt-2 text-sm text-red-700">
              {t(error || "Account information was not found.")}
            </p>
          </div>
        </div>
      </main>
    );
  }

  const account = data.account;

  return (
    <main dir={dir} lang={lang} className="min-h-screen bg-slate-50 px-4 py-6 sm:px-6">
      <div className="mx-auto max-w-6xl space-y-6">
        <header className="rounded-xl bg-slate-900 p-6 text-white shadow-sm">
          <p className="text-xs font-semibold uppercase tracking-widest text-blue-200">
            {t("Soran University")}
          </p>

          <h1 className="mt-2 text-2xl font-bold">
            {t("Account Details")}
          </h1>

          <p className="mt-1 text-sm text-slate-300">
            {t("Chart of Accounts")}
          </p>
        </header>

        <Link
          href="/chart-of-accounts"
          className="inline-flex text-sm font-semibold text-blue-700 hover:underline"
        >
          {t("← Back to Chart of Accounts")}
        </Link>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-sm font-medium text-slate-500">
                {account.account_code}
              </p>

              <h2 className="mt-1 text-2xl font-bold text-slate-900">
                {accountingAccountName(account, language)}
              </h2>

              <p className="mt-2 text-sm capitalize text-slate-500">
                {t(accountingType(account.account_type))} · {t("Account")}
              </p>
            </div>

            <span
              className={`rounded-full px-3 py-1 text-xs font-semibold ${
                account.is_active
                  ? "bg-green-100 text-green-800"
                  : "bg-red-100 text-red-800"
              }`}
            >
              {t(account.is_active ? "Active" : "Inactive")}
            </span>
          </div>
        </section>

        <section className="space-y-4">
          <h2 className="text-lg font-bold text-slate-900">
            {t("Account Information")}
          </h2>

          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
            <DetailItem
              label={t("Account Code")}
              value={account.account_code}
            />

            <DetailItem
              label={t("Account Name")}
              value={accountingAccountName(account, language)}
            />

            <DetailItem
              label={t("Account Type")}
              value={t(accountingType(account.account_type))}
            />

            <DetailItem
              label={t("Normal Balance")}
              value={t(accountingBalance(account.normal_balance))}
            />

            <DetailItem
              label={t("Posting Status")}
              value={
                account.is_postable
                  ? t("Postable")
                  : t("Non-postable")
              }
            />

            <DetailItem
              label={t("Account Status")}
              value={t(account.is_active ? "Active" : "Inactive")}
            />

            <DetailItem
              label={t("Kurdish Name")}
              value={account.account_name_ku || "—"}
            />

            <DetailItem
              label={t("Arabic Name")}
              value={account.account_name_ar || "—"}
            />

            <DetailItem
              label={t("Created By (User ID)")}
              value={account.created_by || "—"}
            />

            <DetailItem
              label={t("Created At")}
              value={formatDate(account.created_at, lang)}
            />

            <DetailItem
              label={t("Last Updated")}
              value={formatDate(account.updated_at, lang)}
            />
          </div>

          <div className="rounded-lg border border-slate-200 bg-white p-4">
            <p className="text-xs font-medium uppercase tracking-wide text-slate-500">
              {t("Description")}
            </p>
            <p className="mt-2 whitespace-pre-wrap text-sm text-slate-800">
              {account.description || "No description provided."}
            </p>
          </div>
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold text-slate-900">
            {t("Parent Account")}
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
                {accountingAccountName(data.parent, language)}
              </p>
              <p className="mt-1 text-xs capitalize text-slate-500">
                {t(accountingType(data.parent.account_type))}
              </p>
            </Link>
          ) : (
            <p className="mt-3 text-sm text-slate-500">
              {t("This is a top-level account. It has no parent account.")}
            </p>
          )}
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="text-lg font-bold text-slate-900">
              {t("Child Accounts")}
            </h2>
            <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-600">
              {data.child_count} {t("accounts")}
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
                        {accountingAccountName(child, language)}
                      </p>
                      <p className="mt-1 text-xs capitalize text-slate-500">
                        {t(accountingType(child.account_type))} · {t(accountingBalance(child.normal_balance))}
                      </p>
                    </div>

                    <div className="flex flex-wrap gap-2">
                      <span className="rounded-full bg-slate-100 px-2 py-1 text-xs text-slate-600">
                        {child.is_postable ? t("Postable") : t("Non-postable")}
                      </span>
                      <span
                        className={`rounded-full px-2 py-1 text-xs ${
                          child.is_active
                            ? "bg-green-100 text-green-800"
                            : "bg-red-100 text-red-800"
                        }`}
                      >
                        {child.is_active ? t("Active") : t("Inactive")}
                      </span>
                    </div>
                  </div>
                </Link>
              ))}
            </div>
          ) : (
            <p className="mt-3 text-sm text-slate-500">
              {t(data.child_count === 0 ? "This account has no child accounts." : "No accounts found")}
            </p>
          )}
          {(data.child_page > 1 || data.child_has_more) && (
            <nav className="mt-4 flex items-center justify-between gap-2" aria-label={t("Child Accounts")}>
              <button className="rounded border px-3 py-2 text-sm disabled:opacity-40" type="button" disabled={data.child_page <= 1} onClick={() => setChildPage(page => page - 1)}>{t("Previous")}</button>
              <span className="text-sm">{t("Page")} {data.child_page} {t("of")} {Math.max(1, Math.ceil(data.child_count / data.child_page_size))}</span>
              <button className="rounded border px-3 py-2 text-sm disabled:opacity-40" type="button" disabled={!data.child_has_more} onClick={() => setChildPage(page => page + 1)}>{t("Next")}</button>
            </nav>
          )}
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 className="text-lg font-bold text-slate-900">
            {t("Audit History")}
          </h2>

          {!data.audit_history_available ? (
            <p className="mt-3 rounded-lg bg-amber-50 p-4 text-sm text-amber-800">
              {t("You do not have permission to view audit history.")}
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
                      {formatDate(record.created_at, lang)}
                    </span>
                  </div>

                  <p className="mt-3 text-sm text-slate-800">
                    {record.description || "No description available."}
                  </p>

                  <p className="mt-2 break-all text-xs text-slate-500">
                    {t("User ID:")} {record.user_id || "—"}
                  </p>

                  {record.old_values && (
                    <details className="mt-3 rounded-lg bg-slate-50 p-3">
                      <summary className="cursor-pointer text-sm font-semibold text-slate-700">
                        {t("Previous Values")}
                      </summary>
                      <pre className="mt-3 overflow-x-auto whitespace-pre-wrap break-words text-xs text-slate-600">
                        {JSON.stringify(record.old_values, null, 2)}
                      </pre>
                    </details>
                  )}

                  {record.new_values && (
                    <details className="mt-2 rounded-lg bg-slate-50 p-3">
                      <summary className="cursor-pointer text-sm font-semibold text-slate-700">
                        {t("New Values")}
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
              {t("No audit history is available for this account.")}
            </p>
          )}
        </section>

        <footer className="py-4 text-center text-xs text-slate-400">
          {t("SU-IFMS · Soran University Development Preview")}
        </footer>
      </div>
    </main>
  );
}
