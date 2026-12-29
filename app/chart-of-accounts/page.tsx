
"use client";

import { accountingAccountName, accountingBalance, accountingType, useAccountingUi } from "@/components/accounting-ui-language";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import Link from "next/link";
import { AuthorizationStatus, useWorkspaceAuthorization } from "@/components/workspace-authorization";

type ParentAccount = {
  id: string;
  account_code: string;
  account_name: string;
  account_name_ku: string | null;
  account_name_ar: string | null;
  account_type: string;
  is_postable: boolean;
  is_active: boolean;
};

type ParentSearchResult =
  | { key: string; status: "ready"; options: ParentAccount[]; count: number; hasMore: boolean }
  | { key: string; status: "error" };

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
  parent?: ParentAccount | null;
};

type AccountForm = {
  account_code: string;
  account_name: string;
  account_name_ku: string;
  account_name_ar: string;
  account_type: string;
  normal_balance: string;
  parent_id: string;
  description: string;
  is_postable: boolean;
  is_active: boolean;
};

const accountTypes = [
  "asset",
  "liability",
  "equity",
  "revenue",
  "expense",
];

const initialForm: AccountForm = {
  account_code: "",
  account_name: "",
  account_name_ku: "",
  account_name_ar: "",
  account_type: "asset",
  normal_balance: "debit",
  parent_id: "",
  description: "",
  is_postable: true,
  is_active: true,
};

export default function ChartOfAccountsPage() {
  const { t, dir, lang, language } = useAccountingUi();
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [accountCount, setAccountCount] = useState(0);
  const [accountPage, setAccountPage] = useState(1);
  const [accountPageSize] = useState(50);
  const [summaryCounts, setSummaryCounts] = useState({ active: 0, inactive: 0, postable: 0 });
  const [hasMoreAccounts, setHasMoreAccounts] = useState(false);
  const [parentQuery, setParentQuery] = useState("");
  const [parentPage, setParentPage] = useState(1);
  const [parentRevision, setParentRevision] = useState(0);
  const [parentResult, setParentResult] = useState<ParentSearchResult | null>(null);
  const [selectedParent, setSelectedParent] = useState<ParentAccount | null>(null);
  const { authorization, retry } = useWorkspaceAuthorization();
  const permissions = authorization.status === "ready" ? authorization.identity.permissions : [];
  const permissionsLoaded = authorization.status === "ready";

  const [search, setSearch] = useState("");
  const [type, setType] = useState("");
  const [status, setStatus] = useState("");
  const [loading, setLoading] = useState(true);
  const [registerFailed,setRegisterFailed]=useState(false);
  const [saving, setSaving] = useState(false);
  const [deletingAccountId, setDeletingAccountId] = useState<string | null>(null);
  const [showForm, setShowForm] = useState(false);
  const [editingAccountId, setEditingAccountId] = useState<string | null>(null);
  const [form, setForm] = useState<AccountForm>(initialForm);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  const canView = permissions.includes("accounting.view");
  const canCreate = permissions.includes("accounting.create");
  const canEdit = permissions.includes("accounting.edit");
  const canDelete = permissions.includes("accounting.delete");

  const requestVersion = useRef(0);
  const verifiedAccounts = useRef<Account[]>([]);
  const filtersRef = useRef({search,type,status,page:accountPage});
  const loadAccounts = useCallback(async (requestedPage = filtersRef.current.page) => {
    const version=++requestVersion.current;
    const {search,type,status}=filtersRef.current;
    const fresh=()=>requestVersion.current===version;
    setLoading(true);setRegisterFailed(false);
    setError("");
    verifiedAccounts.current=[];setAccounts([]);setAccountCount(0);setHasMoreAccounts(false);
    setSummaryCounts({active:0,inactive:0,postable:0});

    try {
      const params = new URLSearchParams();

      if (search.trim()) params.set("q", search.trim());
      if (type) params.set("type", type);
      if (status) params.set("status", status);
      params.set("page", String(requestedPage));
      params.set("page_size", String(accountPageSize));

      const [listResponse, summaryResponse] = await Promise.all([
        fetch(`/api/chart-of-accounts?${params.toString()}`, { cache: "no-store" }),
        fetch("/api/chart-of-accounts?scope=summary", { cache: "no-store" }),
      ]);

      const listData = await listResponse.json();
      const summaryData = await summaryResponse.json();

      if (!listResponse.ok) {
        throw new Error(listData.error || "Unable to load accounts.");
      }

      if (!summaryResponse.ok) {
        throw new Error(
          summaryData.error || "Unable to load account summaries."
        );
      }

      if (!summaryResponse.ok) {
        throw new Error(summaryData.error || "Unable to load account totals.");
      }

      if(!fresh())return;

      verifiedAccounts.current=listData.accounts??[];setAccounts(verifiedAccounts.current);
      setAccountCount(listData.count ?? 0);
      setHasMoreAccounts(Boolean(listData.hasMore));
      setSummaryCounts(summaryData.summary ?? { active: 0, inactive: 0, postable: 0 });
    } catch (err) {
      if(!fresh())return;
      setRegisterFailed(true);setAccounts([]);setAccountCount(0);setHasMoreAccounts(false);
      setSummaryCounts({active:0,inactive:0,postable:0});
      setError(
        err instanceof Error
          ? err.message
          : "Unable to load the Chart of Accounts."
      );
    } finally {
      if(fresh())setLoading(false);
    }
  }, [accountPageSize]);

  const invalidateRegister=useCallback(()=>{requestVersion.current++;},[]);
  useEffect(() => {
    if (!permissionsLoaded) return;

    const timeoutId = window.setTimeout(() => {
      if (canView) {
        void loadAccounts();
      } else {
        setLoading(false);
      }
    }, 0);

    return () => {window.clearTimeout(timeoutId);invalidateRegister();};
  }, [permissionsLoaded, canView, loadAccounts,invalidateRegister]);

  function changeFilters(next:Partial<typeof filtersRef.current>) {
    const updated={...filtersRef.current,...next};
    filtersRef.current=updated;
    setSearch(updated.search);setType(updated.type);setStatus(updated.status);setAccountPage(updated.page);
    if(editingAccountId){setEditingAccountId(null);setShowForm(false);setForm(initialForm);}
    void loadAccounts();
  }

  const activeCount = summaryCounts.active;
  const inactiveCount = summaryCounts.inactive;
  const postableCount = summaryCounts.postable;

  const parentSearchKey = JSON.stringify([editingAccountId, form.account_type, parentQuery, parentPage, parentRevision]);
  const currentParentResult = parentResult?.key === parentSearchKey ? parentResult : null;
  const parentReady = currentParentResult?.status === "ready" ? currentParentResult : null;

  useEffect(() => {
    if (!showForm || !canView || !(editingAccountId ? canEdit : canCreate)) return;
    const controller = new AbortController();
    const timeout = window.setTimeout(async () => {
      const params = new URLSearchParams({
        scope: "parents",
        type: form.account_type,
        q: parentQuery.trim(),
        page: String(parentPage),
        page_size: "100",
      });
      if (editingAccountId) params.set("exclude_id", editingAccountId);
      try {
        const response = await fetch(`/api/chart-of-accounts?${params}`, {
          cache: "no-store",
          signal: controller.signal,
        });
        const data = await response.json();
        if (!response.ok) throw new Error("Unable to load parent accounts.");
        if (controller.signal.aborted) return;
        const options = (data.accounts ?? []) as ParentAccount[];
        setParentResult({
          key: parentSearchKey,
          status: "ready",
          options,
          count: data.count ?? 0,
          hasMore: Boolean(data.hasMore),
        });
      } catch {
        if (!controller.signal.aborted) setParentResult({ key: parentSearchKey, status: "error" });
      }
    }, 200);
    return () => {
      window.clearTimeout(timeout);
      controller.abort();
    };
  }, [showForm, canView, canCreate, canEdit, editingAccountId, form.account_type, parentQuery, parentPage, parentSearchKey]);

  const availableParents = (parentReady?.options ?? []).filter(
    (account) => account.account_type === form.account_type && account.is_active &&
      !account.is_postable && account.id !== editingAccountId
  );
  const retainedParent = form.parent_id && !availableParents.some((account) => account.id === form.parent_id);

  function resetParentSearch(parent: ParentAccount | null = null) {
    setParentQuery("");
    setParentPage(1);
    setParentRevision((current) => current + 1);
    setSelectedParent(parent);
  }

  function updateForm<K extends keyof AccountForm>(
    field: K,
    value: AccountForm[K]
  ) {
    setForm((current) => ({
      ...current,
      [field]: value,
    }));
  }

  function changeAccountType(value: string) {
    resetParentSearch();
    setForm((current) => ({
      ...current,
      account_type: value,
      normal_balance:
        value === "asset" || value === "expense" ? "debit" : "credit",
      parent_id: "",
    }));
  }

  function openCreateForm() {
    if (!canCreate) return;

    setError("");
    setSuccess("");
    setEditingAccountId(null);
    resetParentSearch();
    setForm(initialForm);
    setShowForm(true);
  }

  function openEditForm(account: Account) {
    if (!canEdit || loading || !verifiedAccounts.current.some(row=>row.id===account.id)) return;

    setError("");
    setSuccess("");
    setEditingAccountId(account.id);
    resetParentSearch(account.parent ?? null);

    setForm({
      account_code: account.account_code,
      account_name: account.account_name,
      account_name_ku: account.account_name_ku ?? "",
      account_name_ar: account.account_name_ar ?? "",
      account_type: account.account_type,
      normal_balance: account.normal_balance,
      parent_id: account.parent_id ?? "",
      description: account.description ?? "",
      is_postable: account.is_postable,
      is_active: account.is_active,
    });

    setShowForm(true);
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function closeForm() {
    if (saving) return;

    setShowForm(false);
    setEditingAccountId(null);
    setForm(initialForm);
    setError("");
  }

  async function saveAccount(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if(saving||loading||deletingAccountId||(editingAccountId&&!verifiedAccounts.current.some(row=>row.id===editingAccountId)))return;
    setError("");
    setSuccess("");

    if (editingAccountId ? !canEdit : !canCreate) {
      setError("You do not have permission to perform this action.");
      return;
    }

    if (!form.account_code.trim() || !form.account_name.trim()) {
      setError("Account code and account name are required.");
      return;
    }

    setSaving(true);

    try {
      const payload = {
        account_code: form.account_code.trim(),
        account_name: form.account_name.trim(),
        account_name_ku: form.account_name_ku.trim() || null,
        account_name_ar: form.account_name_ar.trim() || null,
        account_type: form.account_type,
        normal_balance: form.normal_balance,
        parent_id: form.parent_id || null,
        description: form.description.trim() || null,
        is_postable: form.is_postable,
        is_active: form.is_active,
      };

      const isEditing = Boolean(editingAccountId);

      const response = await fetch("/api/chart-of-accounts", {
        method: isEditing ? "PATCH" : "POST",
        headers: {
          "Content-Type": "application/json",
        },
        body: JSON.stringify(
          isEditing
            ? { id: editingAccountId, ...payload }
            : payload
        ),
      });

      const data = await response.json();

      if (!response.ok) {
        throw new Error(
          data.error ||
            (isEditing
              ? "Unable to update account."
              : "Unable to create account.")
        );
      }

      setSuccess(
        isEditing
          ? "Account updated successfully."
          : "Account created successfully."
      );

      setForm(initialForm);
      setEditingAccountId(null);
      setShowForm(false);

      filtersRef.current={...filtersRef.current,page:1};setAccountPage(1);
      await loadAccounts(1);
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : "An unexpected error occurred."
      );
    } finally {
      setSaving(false);
    }
  }

  async function deleteAccount(account: Account) {
    if (!canDelete) {
      setError("You do not have permission to delete accounts.");
      return;
    }

    if (loading || saving || deletingAccountId !== null || !verifiedAccounts.current.some(row=>row.id===account.id)) return;

    const confirmed = window.confirm(
      `${t("WARNING: You are about to delete this account:")}\n\n` +
      `${account.account_code} — ${accountingAccountName(account, language)}\n\n` +
      `${t("This action cannot be undone.")}\n\n` +
      t("Are you sure you want to continue?")
    );

    if (!confirmed) return;

    setError("");
    setSuccess("");
    setDeletingAccountId(account.id);

    try {
      const response = await fetch(
        `/api/chart-of-accounts/${account.id}`,
        {
          method: "DELETE",
        }
      );

      const data = await response.json();

      if (!response.ok) {
        throw new Error(
          data.error || "Unable to delete this account."
        );
      }

      setSuccess(
        data.message || "Account deleted successfully."
      );

      await loadAccounts();
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : "An unexpected error occurred while deleting the account."
      );
    } finally {
      setDeletingAccountId(null);
    }
  }

  function parentName(account: Account) {
    if (!account.parent_id) return t("Top-level account");
    return account.parent
      ? `${account.parent.account_code} — ${accountingAccountName(account.parent, language)}`
      : t("Parent account");
  }

  if (authorization.status !== "ready") {
    return (
      <main dir={dir} lang={lang} className="flex min-h-screen items-center justify-center bg-slate-100 p-5">
        <AuthorizationStatus status={authorization.status} language={language} retry={retry} />
      </main>
    );
  }

  if (!canView) {
    return (
      <main dir={dir} lang={lang} className="flex min-h-screen items-center justify-center bg-slate-100 p-5">
        <div className="w-full max-w-md rounded-xl border border-red-200 bg-white p-8 text-center shadow-sm">
          <h1 className="text-xl font-bold text-red-700">
            {t("Access Denied")}
          </h1>
          <p className="mt-3 text-sm text-slate-600">
            {t("You do not have permission to view the Chart of Accounts.")}
          </p>
          <Link
            href="/"
            className="mt-6 inline-block rounded-lg bg-[#10294b] px-5 py-3 text-sm font-semibold text-white"
          >
            {t("Back to Dashboard")}
          </Link>
        </div>
      </main>
    );
  }

  return (
    <main dir={dir} lang={lang} className="min-h-screen bg-slate-100 text-slate-800">
      <header className="bg-[#10294b] px-5 py-6 text-white md:px-8">
        <div className="mx-auto max-w-7xl">
          <Link
            href="/"
            className="text-sm text-blue-200 hover:text-white"
          >
            {t("← Back to Dashboard")}
          </Link>

          <p className="mt-5 text-xs tracking-widest text-blue-200">
            {t("SORAN UNIVERSITY · SU-IFMS")}
          </p>

          <h1 className="mt-2 text-2xl font-bold md:text-3xl">
            {t("Chart of Accounts")}
          </h1>

          <p className="mt-2 text-sm text-blue-100">
            {t("Manage the institution's approved financial account structure.")}
          </p>
        </div>
      </header>

      <div className="mx-auto max-w-7xl space-y-6 p-5 md:p-8">
        <section className="grid gap-4 sm:grid-cols-3">
          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">{t("Active Accounts")}</p>
            <p className="mt-2 text-3xl font-bold text-[#10294b]">
              {loading||registerFailed?"—":activeCount}
            </p>
          </div>

          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">{t("Inactive Accounts")}</p>
            <p className="mt-2 text-3xl font-bold text-slate-600">
              {loading||registerFailed?"—":inactiveCount}
            </p>
          </div>

          <div className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <p className="text-sm text-slate-500">{t("Postable Accounts")}</p>
            <p className="mt-2 text-3xl font-bold text-emerald-700">
              {loading||registerFailed?"—":postableCount}
            </p>
          </div>
        </section>

        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm md:p-7">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 className="text-lg font-bold text-[#10294b]">
                {t("Account Register")}
              </h2>
              <p className="mt-1 text-sm text-slate-500">
                {t("Search, review, edit, and manage registered accounts.")}
              </p>
            </div>

            <div className="flex flex-wrap gap-2">
              <button
                type="button"
                onClick={() => changeFilters({})}
                disabled={loading || deletingAccountId !== null}
                className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold hover:bg-slate-50 disabled:opacity-50"
              >
                {t("Refresh")}
              </button>

              {canCreate && (
                <button
                  type="button"
                  onClick={showForm ? closeForm : openCreateForm}
                  disabled={deletingAccountId !== null}
                  className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white hover:bg-[#193b66] disabled:opacity-50"
                >
                  {showForm ? t("Close Form") : t("+ Create Account")}
                </button>
              )}

              {showForm && !canCreate && canEdit && (
                <button
                  type="button"
                  onClick={closeForm}
                  disabled={saving||loading}
                  className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold hover:bg-slate-50"
                >
                  {t("Close Form")}
                </button>
              )}
            </div>
          </div>

          {showForm &&
            ((editingAccountId && canEdit) ||
              (!editingAccountId && canCreate)) && (
              <form
                onSubmit={saveAccount}
                className="mt-6 space-y-5 rounded-xl border border-blue-200 bg-blue-50/50 p-5"
              >
                <div>
                  <h3 className="text-lg font-bold text-[#10294b]">
                    {editingAccountId
                      ? t("Edit Account")
                      : t("Register New Account")}
                  </h3>
                  <p className="mt-1 text-sm text-slate-600">
                    {editingAccountId
                      ? t("Update the account details. Changes are subject to the account hierarchy rules.")
                      : t("Enter the account details from the institution's approved Chart of Accounts.")}
                  </p>
                </div>

                <div className="grid gap-4 md:grid-cols-2">
                  <label className="block">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Account Code *")}
                    </span>
                    <input
                      required
                      maxLength={50}
                      value={form.account_code}
                      onChange={(e) =>
                        updateForm("account_code", e.target.value)
                      }
                      placeholder={t("Official account code")}
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    />
                  </label>

                  <label className="block">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Account Type *")}
                    </span>
                    <select
                      required
                      value={form.account_type}
                      onChange={(e) => changeAccountType(e.target.value)}
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    >
                      {accountTypes.map((item) => (
                        <option key={item} value={item}>
                          {t(accountingType(item))}
                        </option>
                      ))}
                    </select>
                  </label>

                  <label className="block md:col-span-2">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("English Account Name *")}
                    </span>
                    <input
                      required
                      maxLength={200}
                      value={form.account_name}
                      onChange={(e) =>
                        updateForm("account_name", e.target.value)
                      }
                      placeholder={t("Official English account name")}
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    />
                  </label>

                  <label className="block">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Kurdish Sorani Name")}
                    </span>
                    <input
                      dir="rtl"
                      maxLength={200}
                      value={form.account_name_ku}
                      onChange={(e) =>
                        updateForm("account_name_ku", e.target.value)
                      }
                      placeholder="ناوی کوردی"
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    />
                  </label>

                  <label className="block">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Arabic Account Name")}
                    </span>
                    <input
                      dir="rtl"
                      maxLength={200}
                      value={form.account_name_ar}
                      onChange={(e) =>
                        updateForm("account_name_ar", e.target.value)
                      }
                      placeholder="اسم الحساب بالعربية"
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    />
                  </label>

                  <label className="block">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Normal Balance *")}
                    </span>
                    <select
                      value={form.normal_balance}
                      onChange={(e) =>
                        updateForm("normal_balance", e.target.value)
                      }
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    >
                      <option value="debit">{t("Debit")}</option>
                      <option value="credit">{t("Credit")}</option>
                    </select>
                  </label>

                  <div className="block">
                    <label className="block">
                      <span className="mb-2 block text-sm font-semibold">
                        {t("Search eligible parent accounts")}
                      </span>
                      <input
                        type="search"
                        name="parent_search"
                        value={parentQuery}
                        maxLength={100}
                        onChange={(event) => {
                          setParentQuery(event.target.value);
                          setParentPage(1);
                          setParentRevision((current) => current + 1);
                        }}
                        disabled={saving}
                        placeholder={t("Search code or account name...")}
                        className="mb-2 w-full rounded-lg border border-slate-300 bg-white p-3"
                      />
                    </label>
                    <label className="block">
                      <span className="mb-2 block text-sm font-semibold">
                        {t("Parent Account")}
                      </span>
                      <select
                        name="parent_id"
                        value={form.parent_id}
                        disabled={saving || !parentReady}
                        onChange={(e) => {
                          const id = e.target.value;
                          setSelectedParent(availableParents.find((account) => account.id === id) ??
                            (selectedParent?.id === id ? selectedParent : null));
                          updateForm("parent_id", id);
                        }}
                        className="w-full rounded-lg border border-slate-300 bg-white p-3 disabled:opacity-50"
                      >
                        <option value="">{t("No parent (top-level)")}</option>
                        {retainedParent && (
                          <option value={form.parent_id}>
                            {selectedParent?.id === form.parent_id
                              ? `${selectedParent.account_code} — ${accountingAccountName(selectedParent, language)}`
                              : t("Current parent (outside these results)")}
                          </option>
                        )}
                        {availableParents.map((account) => (
                          <option key={account.id} value={account.id}>
                            {account.account_code} — {accountingAccountName(account, language)}
                          </option>
                        ))}
                      </select>
                    </label>
                    <div className="mt-2 flex flex-wrap items-center gap-2 text-xs">
                      <p role="status" className="flex-1 text-slate-600">
                        {!currentParentResult ? t("Loading parent accounts...") :
                          currentParentResult.status === "error" ? t("Unable to load parent accounts.") :
                          currentParentResult.count === 0 ? t("No matching accounts") :
                          `${t("Page")} ${parentPage} · ${currentParentResult.count} ${t("Matching accounts")}`}
                      </p>
                      {currentParentResult?.status === "error" && (
                        <button
                          type="button"
                          onClick={() => setParentRevision((current) => current + 1)}
                          disabled={saving}
                          className="rounded border border-slate-300 px-2 py-1"
                        >{t("Refresh")}</button>
                      )}
                      <button
                        type="button"
                        disabled={saving || !parentReady || parentPage <= 1}
                        onClick={() => { setParentPage((current) => Math.max(1, current - 1)); setParentRevision((current) => current + 1); }}
                        className="rounded border border-slate-300 px-2 py-1 disabled:opacity-50"
                      >{t("Previous")}</button>
                      <button
                        type="button"
                        disabled={saving || !parentReady?.hasMore}
                        onClick={() => { setParentPage((current) => current + 1); setParentRevision((current) => current + 1); }}
                        className="rounded border border-slate-300 px-2 py-1 disabled:opacity-50"
                      >{t("Next")}</button>
                    </div>
                    <p className="mt-1 text-xs text-slate-500">
                      {t("Only active, non-postable parent accounts of the same type are listed. The current account cannot be its own parent.")}
                    </p>
                  </div>

                  <label className="block md:col-span-2">
                    <span className="mb-2 block text-sm font-semibold">
                      {t("Description")}
                    </span>
                    <textarea
                      rows={3}
                      maxLength={2000}
                      value={form.description}
                      onChange={(e) =>
                        updateForm("description", e.target.value)
                      }
                      placeholder={t("Optional account description")}
                      className="w-full rounded-lg border border-slate-300 bg-white p-3"
                    />
                  </label>
                </div>

                <div className="grid gap-4 sm:grid-cols-2">
                  <label className="flex items-center gap-3 rounded-lg border border-slate-200 bg-white p-4">
                    <input
                      type="checkbox"
                      checked={form.is_postable}
                      onChange={(e) =>
                        updateForm("is_postable", e.target.checked)
                      }
                      className="h-4 w-4"
                    />
                    <span>
                      <span className="block text-sm font-semibold">
                        {t("Postable Account")}
                      </span>
                      <span className="text-xs text-slate-500">
                        {t("Can receive journal entry postings.")}
                      </span>
                    </span>
                  </label>

                  <label className="flex items-center gap-3 rounded-lg border border-slate-200 bg-white p-4">
                    <input
                      type="checkbox"
                      checked={form.is_active}
                      onChange={(e) =>
                        updateForm("is_active", e.target.checked)
                      }
                      className="h-4 w-4"
                    />
                    <span>
                      <span className="block text-sm font-semibold">
                        {t("Active Account")}
                      </span>
                      <span className="text-xs text-slate-500">
                        {t("Available for normal system operations.")}
                      </span>
                    </span>
                  </label>
                </div>

                <div className="flex flex-wrap justify-end gap-3">
                  <button
                    type="button"
                    onClick={closeForm}
                    disabled={saving||loading}
                    className="rounded-lg border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700 disabled:opacity-50"
                  >
                    {t("Cancel")}
                  </button>

                  <button
                    type="submit"
                    disabled={saving || deletingAccountId !== null}
                    className="rounded-lg bg-[#10294b] px-6 py-3 text-sm font-bold text-white hover:bg-[#193b66] disabled:opacity-50"
                  >
                    {saving
                      ? editingAccountId
                        ? t("Saving Changes...")
                        : t("Creating...")
                      : editingAccountId
                        ? t("Save Changes")
                        : t("Create Account")}
                  </button>
                </div>
              </form>
            )}

          {error && (
            <div
              role="alert"
              className="mt-5 rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-700"
            >
              {t(error)}
            </div>
          )}

          {success && (
            <div
              role="status"
              className="mt-5 rounded-lg border border-green-200 bg-green-50 p-4 text-sm text-green-800"
            >
              {t(success)}
            </div>
          )}

          <div className="mt-6 grid gap-4 md:grid-cols-3">
            <input
              value={search}
              onChange={(e) => changeFilters({page:1,search:e.target.value})}
              placeholder={t("Search code or account name...")}
              className="w-full rounded-lg border border-slate-300 p-3"
            />

            <select
              value={type}
              onChange={(e) => changeFilters({page:1,type:e.target.value})}
              className="w-full rounded-lg border border-slate-300 bg-white p-3"
            >
              <option value="">{t("All account types")}</option>
              {accountTypes.map((item) => (
                <option key={item} value={item}>
                  {t(accountingType(item))}
                </option>
              ))}
            </select>

            <select
              value={status}
              onChange={(e) => changeFilters({page:1,status:e.target.value})}
              className="w-full rounded-lg border border-slate-300 bg-white p-3"
            >
              <option value="">{t("All account statuses")}</option>
              <option value="active">{t("Active")}</option>
              <option value="inactive">{t("Inactive")}</option>
            </select>
          </div>

          <div className="mt-4 flex flex-wrap items-center justify-between gap-3" aria-label={t("Chart of Accounts pagination")}>
            <p className="text-sm text-slate-600">
              {loading ? t("Loading accounts...") : registerFailed ? "—" : accountCount === 0
                ? t("No matching accounts")
                : `${t("Showing")} ${(accountPage - 1) * accountPageSize + 1}–${(accountPage - 1) * accountPageSize + accounts.length} ${t("of")} ${accountCount} ${t("Matching accounts").toLocaleLowerCase()}`}
            </p>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => changeFilters({page:Math.max(1,accountPage-1)})}
                disabled={loading || accountPage <= 1}
                className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold disabled:opacity-50"
              >
                {t("Previous")}
              </button>
              <button
                type="button"
                onClick={() => changeFilters({page:accountPage+1})}
                disabled={loading || !hasMoreAccounts}
                className="rounded-lg border border-slate-300 px-3 py-2 text-sm font-semibold disabled:opacity-50"
              >
                {t("Next")}
              </button>
            </div>
          </div>

          <div className="mt-6 overflow-x-auto">
            <table className="w-full min-w-[1150px] text-start text-sm">
              <thead>
                <tr className="border-b border-slate-200 bg-slate-50 text-slate-600">
                  <th className="px-4 py-3">{t("Account Code")}</th>
                  <th className="px-4 py-3">{t("Account Name")}</th>
                  <th className="px-4 py-3">{t("Type")}</th>
                  <th className="px-4 py-3">{t("Normal Balance")}</th>
                  <th className="px-4 py-3">{t("Parent Account")}</th>
                  <th className="px-4 py-3">{t("Posting")}</th>
                  <th className="px-4 py-3">{t("Status")}</th>
                  <th className="px-4 py-3">{t("Actions")}</th>
                </tr>
              </thead>

              <tbody>
                {loading ? (
                  <tr>
                    <td
                      colSpan={8}
                      className="px-4 py-12 text-center text-slate-500"
                    >
                      {t("Loading accounts...")}
                    </td>
                  </tr>
                ) : registerFailed ? null : accounts.length === 0 ? (
                  <tr>
                    <td colSpan={8} className="px-4 py-12 text-center">
                      <p className="font-semibold text-slate-700">
                        {t("No accounts found")}
                      </p>
                      <p className="mt-2 text-sm text-slate-500">
                        {t("No accounts match these filters. Register accounts using the institution's approved account list.")}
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
                          {accountingAccountName(account, language)}
                        </div>
                        {language === "EN" && account.account_name_ku && (
                          <div
                            className="mt-1 text-xs text-slate-500"
                            dir="rtl"
                          >
                            {account.account_name_ku}
                          </div>
                        )}
                      </td>

                      <td className="px-4 py-4 capitalize">
                        {t(accountingType(account.account_type))}
                      </td>

                      <td className="px-4 py-4 capitalize">
                        {t(accountingBalance(account.normal_balance))}
                      </td>

                      <td className="px-4 py-4 text-xs text-slate-600">
                        {parentName(account)}
                      </td>

                      <td className="px-4 py-4">
                        {t(account.is_postable ? "Postable" : "Non-postable")}
                      </td>

                      <td className="px-4 py-4">
                        <span
                          className={`rounded-full px-3 py-1 text-xs font-semibold ${
                            account.is_active
                              ? "bg-emerald-50 text-emerald-700"
                              : "bg-slate-100 text-slate-600"
                          }`}
                        >
                          {t(account.is_active ? "Active" : "Inactive")}
                        </span>
                      </td>

                      <td className="px-4 py-4">
                        <div className="flex items-center gap-2">
                          <Link
                            href={`/chart-of-accounts/${account.id}`}
                            className="rounded-lg border border-emerald-200 bg-emerald-50 px-3 py-2 text-xs font-semibold text-emerald-800 hover:bg-emerald-100"
                          >
                            {t("Details")}
                          </Link>

                          {canEdit && (
                            <button
                              type="button"
                              onClick={() => openEditForm(account)}
                              disabled={
                                saving || deletingAccountId !== null
                              }
                              className="rounded-lg border border-blue-200 bg-blue-50 px-3 py-2 text-xs font-semibold text-blue-800 hover:bg-blue-100 disabled:opacity-50"
                            >
                              {t("Edit")}
                            </button>
                          )}

                          {canDelete && (
                            <button
                              type="button"
                              onClick={() => deleteAccount(account)}
                              disabled={
                                saving || deletingAccountId !== null
                              }
                              className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-xs font-semibold text-red-800 hover:bg-red-100 disabled:opacity-50"
                            >
                              {deletingAccountId === account.id
                                ? t("Deleting...")
                                : t("Delete")}
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>

          <p className="mt-4 text-xs text-slate-400">
            {t("SU-IFMS · Soran University · Development Preview")}
          </p>
        </section>
      </div>
    </main>
  );
}
