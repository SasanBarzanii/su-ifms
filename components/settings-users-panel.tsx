"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import AuditCompliancePanel from "@/components/audit-compliance-panel";
import {auditModuleLabel} from "@/src/lib/audit-display";
import {permissionActionLabel} from "@/src/lib/permission-display";
import FinancialStatementSettings from "@/components/financial-statement-settings";
import InstitutionalPolicySettingsPanel from "@/components/institutional-policy-settings-panel";
import { createClient } from "@/src/lib/supabase-client";
import { settingsSectionAccess, type SettingsSection } from "@/src/lib/settings-navigation";

type Permission = { id: string; module: string; action: string; description: string | null };
type Role = { id: string; name: string; description: string | null; is_system_role: boolean; permissions: Permission[] };
type User = { user_id: string; email: string | null; full_name: string | null; preferred_language: string | null; created_at: string; last_sign_in_at: string | null; roles: Array<{ id: string; name: string }> };

const copy = {
  EN: {
    userSearch: "Search by name, email, or user ID", findUsers: "Search", clearUsers: "Clear", previousUsers: "Previous", nextUsers: "Next", matchingUsers: "matching users",
    policyRestricted: "Restricted", policyUnavailable: "This account does not have access to university policy settings.",
    back: "All settings", usersHint: "View users and their assigned roles.", rolesHint: "Review roles and the access they grant.", auditHint: "Review administrative and policy changes.", policyHint: "Set up or import university policies.", policyReadHint: "Review university policies and their status.",
    title: "Settings & Users", subtitle: "Manage registered users, roles and access permissions.",
    users: "Users", roles: "Roles & Permissions", audit: "Administration Audit", policySettings: "Institutional Configuration", refresh: "Refresh", loading: "Loading administration data…",
    noUsers: "No registered users were returned.", noRoles: "No roles are available.", noAudit: "No administration changes have been recorded yet.", action: "Action", record: "Record", date: "Date",
    email: "Email", fullName: "Full name", assignedRoles: "Assigned roles", created: "Registered",
    roleName: "Role name", description: "Description", createRole: "Create role", save: "Save permissions", saveDetails: "Save role details",
    systemRole: "System role", customRole: "Custom role", protected: "System roles are protected.",
    chooseUser: "Choose user", chooseRole: "Choose role", assign: "Assign role", revoke: "Revoke",
    noPermission: "Your account does not have permission to manage this area.",
    success: "Changes saved.", error: "The request could not be completed.", loadFailed: "Unable to load administration data. Check your connection and refresh before continuing.",
    permissionCount: "permissions", lastSignIn: "Last sign-in", never: "Never",
    sensitive: "Granting administrative permissions requires the separate system-administration permission.",
  },
  KU: {
    userSearch: "گەڕان بەپێی ناو، ئیمەیڵ یان ناسنامەی بەکارهێنەر", findUsers: "گەڕان", clearUsers: "پاککردنەوە", previousUsers: "پێشوو", nextUsers: "دواتر", matchingUsers: "بەکارهێنەری هاوتا",
    policyRestricted: "سنووردار", policyUnavailable: "ئەم هەژمارەیە مۆڵەتی دەستگەیشتنی بە ڕێکخستنەکانی سیاسەتی زانکۆ نییە.",
    back: "هەموو ڕێکخستنەکان", usersHint: "بەکارهێنەران و ڕۆڵە دیاریکراوەکانیان ببینە.", rolesHint: "ڕۆڵەکان و مۆڵەتەکانی دەستگەیشتنیان بپشکنە.", auditHint: "گۆڕانکارییەکانی بەڕێوەبردن و سیاسەتەکان بپشکنە.", policyHint: "سیاسەتەکانی زانکۆ دابنێ یان هاوردەیان بکە.", policyReadHint: "سیاسەتەکانی زانکۆ و دۆخیان بپشکنە.",
    title: "ڕێکخستنەکان و بەکارهێنەران", subtitle: "بەڕێوەبردنی بەکارهێنەران، ڕۆڵەکان و مۆڵەتەکانی دەستگەیشتن.",
    users: "بەکارهێنەران", roles: "ڕۆڵ و مۆڵەتەکان", audit: "مێژووی چاودێری بەڕێوەبردن", policySettings: "ڕێکخستنی دامەزراوەیی", refresh: "نوێکردنەوە", loading: "داتاکانی بەڕێوەبردن بار دەکرێن…",
    noUsers: "هیچ بەکارهێنەرێک نەدۆزرایەوە.", noRoles: "هیچ ڕۆڵێک بەردەست نییە.", noAudit: "هێشتا هیچ گۆڕانکارییەکی بەڕێوەبردن تۆمار نەکراوە.", action: "کردار", record: "تۆمار", date: "بەروار",
    email: "ئیمەیڵ", fullName: "ناوی تەواو", assignedRoles: "ڕۆڵە دیاریکراوەکان", created: "بەرواری تۆمارکردن",
    roleName: "ناوی ڕۆڵ", description: "وەسف", createRole: "دروستکردنی ڕۆڵ", save: "پاشەکەوتکردنی مۆڵەتەکان", saveDetails: "پاشەکەوتکردنی زانیارییەکانی ڕۆڵ",
    systemRole: "ڕۆڵی سیستەم", customRole: "ڕۆڵی تایبەت", protected: "ڕۆڵەکانی سیستەم پارێزراون.",
    chooseUser: "بەکارهێنەر هەڵبژێرە", chooseRole: "ڕۆڵ هەڵبژێرە", assign: "دیاریکردنی ڕۆڵ", revoke: "لابردن",
    noPermission: "هەژمارەکەت مۆڵەتی بەڕێوەبردنی ئەم بەشەی نییە.",
    success: "گۆڕانکارییەکان پاشەکەوت کران.", error: "داواکارییەکە جێبەجێ نەکرا.", loadFailed: "نەتوانرا داتاکانی بەڕێوەبردن بار بکرێن. پەیوەندییەکەت بپشکنە و پێش بەردەوامبوون نوێیان بکەوە.",
    permissionCount: "مۆڵەت", lastSignIn: "دوایین چوونەژوورەوە", never: "هەرگیز",
    sensitive: "دیاریکردنی مۆڵەتی بەڕێوەبەری پێویستی بە مۆڵەتی جیاوازی بەڕێوەبردنی سیستەم هەیە.",
  },
  AR: {
    userSearch: "البحث بالاسم أو البريد الإلكتروني أو معرّف المستخدم", findUsers: "بحث", clearUsers: "مسح", previousUsers: "السابق", nextUsers: "التالي", matchingUsers: "مستخدم مطابق",
    policyRestricted: "وصول مقيّد", policyUnavailable: "لا يملك هذا الحساب صلاحية الوصول إلى إعدادات سياسات الجامعة.",
    back: "جميع الإعدادات", usersHint: "اعرض المستخدمين والأدوار المسندة إليهم.", rolesHint: "راجع الأدوار والصلاحيات التي تمنحها.", auditHint: "راجع التغييرات الإدارية وتعديلات السياسات.", policyHint: "اضبط سياسات الجامعة أو استوردها.", policyReadHint: "راجع سياسات الجامعة وحالتها.",
    title: "الإعدادات والمستخدمون", subtitle: "إدارة المستخدمين والأدوار وصلاحيات الوصول.",
    users: "المستخدمون", roles: "الأدوار والصلاحيات", audit: "سجل تدقيق الإدارة", policySettings: "الإعدادات المؤسسية", refresh: "تحديث", loading: "جارٍ تحميل بيانات الإدارة…",
    noUsers: "لم يتم العثور على مستخدمين.", noRoles: "لا توجد أدوار متاحة.", noAudit: "لم يتم تسجيل تغييرات إدارية بعد.", action: "الإجراء", record: "السجل", date: "التاريخ",
    email: "البريد الإلكتروني", fullName: "الاسم الكامل", assignedRoles: "الأدوار المعيّنة", created: "تاريخ التسجيل",
    roleName: "اسم الدور", description: "الوصف", createRole: "إنشاء دور", save: "حفظ الصلاحيات", saveDetails: "حفظ تفاصيل الدور",
    systemRole: "دور نظام", customRole: "دور مخصص", protected: "أدوار النظام محمية.",
    chooseUser: "اختر مستخدماً", chooseRole: "اختر دوراً", assign: "تعيين الدور", revoke: "إلغاء",
    noPermission: "حسابك لا يملك صلاحية إدارة هذا القسم.",
    success: "تم حفظ التغييرات.", error: "تعذر إكمال الطلب.", loadFailed: "تعذر تحميل بيانات الإدارة. تحقق من اتصالك وحدّث البيانات قبل المتابعة.",
    permissionCount: "صلاحيات", lastSignIn: "آخر تسجيل دخول", never: "أبداً",
    sensitive: "يتطلب منح صلاحيات الإدارة صلاحية منفصلة لإدارة النظام.",
  },
} as const;

const USER_PAGE_SIZE = 50;

export default function SettingsUsersPanel({ permissions, language = "EN" }: { permissions: string[]; language?: string }) {
  const t = copy[language as keyof typeof copy] ?? copy.EN;
  const rtl = language === "KU" || language === "AR";
  const {
    sections, canManageUsers, canManageRoles, canManagePolicies,
  } = settingsSectionAccess(permissions);
  const canLoadAssignableRoles = canManageUsers === true;
  const locale = language === "KU" ? "ckb-IQ" : language === "AR" ? "ar-IQ" : "en";
  const [users, setUsers] = useState<User[]>([]);
  const [usersTotal, setUsersTotal] = useState(0);
  const [usersOffset, setUsersOffset] = useState(0);
  const [usersSearch, setUsersSearch] = useState("");
  const [usersSearchDraft, setUsersSearchDraft] = useState("");
  const [roles, setRoles] = useState<Role[]>([]);
  const [availablePermissions, setAvailablePermissions] = useState<Permission[]>([]);
  const [selectedRole, setSelectedRole] = useState("");
  const selectedRoleRef = useRef("");
  const [selectedPermissionIds, setSelectedPermissionIds] = useState<string[]>([]);
  const [selectedUser, setSelectedUser] = useState("");
  const [selectedAssignmentRole, setSelectedAssignmentRole] = useState("");
  const [newRoleName, setNewRoleName] = useState("");
  const [newRoleDescription, setNewRoleDescription] = useState("");
  const [roleNameDraft, setRoleNameDraft] = useState("");
  const [roleDescriptionDraft, setRoleDescriptionDraft] = useState("");
  const [requestedSection, setRequestedSection] = useState<SettingsSection | null>(null);
  const activeTab = requestedSection && sections.includes(requestedSection) ? requestedSection : null;
  const [loading, setLoading] = useState(false);
  const [loadFailed, setLoadFailed] = useState(false);
  const loadSequence = useRef(0);
  const sectionHeading = useRef<HTMLHeadingElement>(null);
  const focusHeading = useRef(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const supabase = useMemo(() => createClient(), []);

  const load = useCallback(async () => {
    if (!activeTab || activeTab === "policies" || activeTab === "audit") return;
    const sequence = ++loadSequence.current;
    const isCurrent = () => sequence === loadSequence.current;
    setLoading(true);
    setLoadFailed(false);
    setError("");
    try {
      if (activeTab === "users") {
        const [{ data, error: rpcError }, availableRoles] = await Promise.all([
          supabase.rpc("admin_page_users", { p_search: usersSearch, p_offset: usersOffset, p_limit: USER_PAGE_SIZE }),
          canLoadAssignableRoles ? supabase.rpc("admin_list_roles") : Promise.resolve(null),
        ]);
        if (rpcError || availableRoles?.error ||
            (availableRoles && !Array.isArray(availableRoles.data))) throw new Error(t.error);
        if (!isCurrent()) return;
        const page = data as { rows?: User[]; total?: number } | null;
        if (!page || !Array.isArray(page.rows) || typeof page.total !== "number" || !Number.isSafeInteger(page.total)) throw new Error(t.error);
        if (usersOffset > 0 && usersOffset >= page.total) {
          setUsersOffset(Math.max(0, Math.floor((page.total - 1) / USER_PAGE_SIZE)) * USER_PAGE_SIZE);
          return;
        }
        const displayedUsers = page.rows;
        setUsers(displayedUsers);
        setUsersTotal(page.total);
        setSelectedUser((previous) => displayedUsers.some((user) => user.user_id === previous) ? previous : "");
        if (availableRoles) setRoles((availableRoles.data ?? []) as Role[]);
      } else {
        const [{ data: roleData, error: roleError }, { data: permissionData, error: permissionError }] = await Promise.all([
          supabase.rpc("admin_list_roles"),
          supabase.rpc("admin_list_permissions"),
        ]);
        if (roleError || permissionError ||
            !Array.isArray(roleData) || !Array.isArray(permissionData)) throw new Error(t.error);
        if (!isCurrent()) return;
        const nextRoles = (roleData ?? []) as Role[];
        setRoles(nextRoles);
        setAvailablePermissions((permissionData ?? []) as Permission[]);
        // A successful refresh replaces the editable snapshot as well as
        // the register list. Never keep a checked permission/name from an old role revision.
        const initialRole = nextRoles.find(role=>role.id===selectedRoleRef.current)
          ?? nextRoles.find(role=>!role.is_system_role) ?? nextRoles[0];
        selectedRoleRef.current = initialRole?.id ?? "";
        setSelectedRole(initialRole?.id ?? "");
        setSelectedPermissionIds(initialRole?.permissions.map(permission=>permission.id) ?? []);
        setRoleNameDraft(initialRole?.name ?? "");
        setRoleDescriptionDraft(initialRole?.description ?? "");
      }
    } catch {
      if (isCurrent()) {
        setLoadFailed(true);
        setUsers([]); setUsersTotal(0); setSelectedUser("");
        setRoles([]); setAvailablePermissions([]);
        setSelectedRole(""); selectedRoleRef.current = "";
        setSelectedPermissionIds([]); setSelectedAssignmentRole("");
        setRoleNameDraft(""); setRoleDescriptionDraft("");
      }
    } finally {
      if (isCurrent()) setLoading(false);
    }
  }, [activeTab, canLoadAssignableRoles, supabase, t.error, usersOffset, usersSearch]);

  useEffect(() => {
    if (!activeTab || activeTab === "policies" || activeTab === "audit") return;
    const handle = window.setTimeout(() => { void load(); }, 0);
    return () => {
      window.clearTimeout(handle);
      loadSequence.current += 1;
    };
  }, [activeTab, load]);

  useEffect(() => {
    if (focusHeading.current) {
      sectionHeading.current?.focus();
      focusHeading.current = false;
    }
  }, [activeTab]);

  function openSection(section: SettingsSection | null) {
    loadSequence.current += 1;
    focusHeading.current = true;
    setRequestedSection(section);
    setLoadFailed(false);
    setLoading(section !== null && section !== "policies");
    setError("");
    setMessage("");
  }

  function browseUsers(search: string, offset: number) {
    if (search === usersSearch && offset === usersOffset) return;
    loadSequence.current += 1;
    setLoading(true);
    setSelectedUser("");
    setLoadFailed(false);
    setUsersSearch(search);
    setUsersOffset(offset);
  }

  const currentRole = roles.find((role) => role.id === selectedRole);

  const run = async (operation: () => Promise<{ error: { message: string } | null }>, successMessage = t.success) => {
    if (loading || loadFailed) return;
    setBusy(true); setError(""); setMessage("");
    try {
      const result = await operation();
      if (result.error) throw new Error(t.error);
      setMessage(successMessage);
      await load();
    } catch {
      setError(t.error);
    } finally {
      setBusy(false);
    }
  };

  const createRole = () => run(async () => {
    const { error: rpcError } = await supabase.rpc("admin_create_role", {
      p_name: newRoleName, p_description: newRoleDescription || null,
    });
    if (!rpcError) { setNewRoleName(""); setNewRoleDescription(""); }
    return { error: rpcError };
  });

  const updateRole = () => {
    if (!selectedRole || currentRole?.is_system_role) return;
    return run(async () => await supabase.rpc("admin_update_role", {
      p_role_id: selectedRole, p_name: roleNameDraft, p_description: roleDescriptionDraft || null,
    }));
  };

  const savePermissions = () => {
    if (!selectedRole || currentRole?.is_system_role) return;
    return run(async () => await supabase.rpc("admin_set_role_permissions", {
      p_role_id: selectedRole, p_permission_ids: selectedPermissionIds,
    }));
  };

  const assignRole = () => run(async () => await supabase.rpc("admin_assign_user_role", {
    p_user_id: selectedUser, p_role_id: selectedAssignmentRole,
  }));

  const revokeRole = (userId: string, roleId: string) => run(async () => await supabase.rpc("admin_revoke_user_role", {
    p_user_id: userId, p_role_id: roleId,
  }));

  const groupedPermissions = availablePermissions.reduce<Record<string, Permission[]>>((groups, permission) => {
    (groups[permission.module] ??= []).push(permission);
    return groups;
  }, {});

  const sectionCopy = {
    users: { title: t.users, hint: t.usersHint },
    roles: { title: t.roles, hint: t.rolesHint },
    audit: { title: t.audit, hint: t.auditHint },
    policies: { title: t.policySettings, hint: canManagePolicies ? t.policyHint : t.policyReadHint },
  };

  if (sections.length === 0) {
    return <section dir={rtl ? "rtl" : "ltr"} className="rounded-xl border bg-white p-6 text-sm text-slate-600">{t.noPermission}</section>;
  }

  if (!activeTab) {
    return (
      <section dir={rtl ? "rtl" : "ltr"} className="space-y-5">
        <div>
          <h3 ref={sectionHeading} tabIndex={-1} className="text-xl font-bold text-[#10294b]">{t.title}</h3>
          <p className="mt-1 text-sm text-slate-500">{t.subtitle}</p>
        </div>
        <nav aria-label={t.title}>
          <ul className="grid gap-3">
            {sections.map((section) => (
              <li key={section}>
                <button type="button" onClick={() => openSection(section)} className="flex min-h-16 w-full items-center justify-between gap-4 rounded-xl border border-slate-200 bg-white px-4 py-3 text-start shadow-sm transition-colors hover:border-[#ba9b55] hover:bg-amber-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#10294b] sm:px-5">
                  <span className="min-w-0">
                    <span className="block font-semibold text-[#10294b]">{sectionCopy[section].title}</span>
                    <span className="mt-1 block text-sm text-slate-600">{sectionCopy[section].hint}</span>
                  </span>
                  <span aria-hidden="true" className="shrink-0 text-lg text-[#10294b]">{rtl ? "‹" : "›"}</span>
                </button>
              </li>
            ))}
            {!sections.includes("policies") && (
              <li className="flex min-h-16 items-center justify-between gap-4 rounded-xl border border-dashed border-slate-300 bg-slate-50 px-4 py-3 text-start sm:px-5">
                <div className="min-w-0">
                  <p className="font-semibold text-[#10294b]">{t.policySettings}</p>
                  <p className="mt-1 text-sm text-slate-600">{t.policyUnavailable}</p>
                </div>
                <span className="rounded-full bg-slate-200 px-2.5 py-1 text-xs font-semibold text-slate-700">{t.policyRestricted}</span>
              </li>
            )}
          </ul>
        </nav>
      </section>
    );
  }

  return (
    <section dir={rtl ? "rtl" : "ltr"} className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <button type="button" onClick={() => openSection(null)} disabled={busy} className="mb-3 inline-flex min-h-11 items-center gap-2 rounded-lg border bg-white px-3 text-sm font-semibold text-[#10294b] hover:bg-slate-50 disabled:opacity-50">
            <span aria-hidden="true">{rtl ? "→" : "←"}</span>{t.back}
          </button>
          <h3 ref={sectionHeading} tabIndex={-1} className="text-xl font-bold text-[#10294b]">{sectionCopy[activeTab].title}</h3>
          <p className="mt-1 text-sm text-slate-500">{sectionCopy[activeTab].hint}</p>
        </div>
        {(activeTab === "users" || activeTab === "roles") && <button type="button" onClick={() => void load()} disabled={loading || busy} className="min-h-11 rounded-lg border px-4 py-2 text-sm font-semibold disabled:opacity-50">{t.refresh}</button>}
      </div>
      {activeTab === "users" && (
        <form onSubmit={(event) => { event.preventDefault(); browseUsers(usersSearchDraft.trim(), 0); }} className="flex flex-wrap items-end gap-2 rounded-xl border bg-white p-4">
          <label className="min-w-0 flex-1 basis-56 text-sm font-medium">{t.userSearch}
            <input type="search" maxLength={200} value={usersSearchDraft} onChange={(event) => setUsersSearchDraft(event.target.value)} className="mt-1 block w-full rounded-lg border p-2" />
          </label>
          <button type="submit" disabled={loading || busy} className="min-h-11 rounded-lg border px-4 text-sm font-semibold disabled:opacity-50">{t.findUsers}</button>
          <button type="button" disabled={loading || busy || (!usersSearchDraft && !usersSearch)} onClick={() => { setUsersSearchDraft(""); browseUsers("", 0); }} className="min-h-11 rounded-lg border px-4 text-sm font-semibold disabled:opacity-50">{t.clearUsers}</button>
        </form>
      )}
      {loading ? <p className="rounded-xl bg-white p-6 text-sm text-slate-500">{t.loading}</p> : null}
      {message ? <p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{message}</p> : null}
      {loadFailed ? <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{t.loadFailed}</p> : null}
      {error ? <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</p> : null}
      {!loading && !loadFailed && activeTab === "users" && (
        <div className="space-y-5">
          {canManageUsers && (
            <div className="rounded-xl border bg-white p-5">
              <h4 className="font-semibold text-[#10294b]">{t.assign}</h4>
              <p className="my-2 text-xs text-slate-500">{t.sensitive}</p>
              <div className="grid gap-3 md:grid-cols-[1fr_1fr_auto]">
                <select aria-label={t.chooseUser} value={selectedUser} onChange={(event) => setSelectedUser(event.target.value)} className="rounded-lg border p-2 text-sm">
                  <option value="">{t.chooseUser}</option>{users.map((user) => <option key={user.user_id} value={user.user_id}>{user.full_name || user.email || user.user_id}</option>)}
                </select>
                <select aria-label={t.chooseRole} value={selectedAssignmentRole} onChange={(event) => setSelectedAssignmentRole(event.target.value)} className="rounded-lg border p-2 text-sm">
                  <option value="">{t.chooseRole}</option>{roles.map((role) => <option key={role.id} value={role.id}>{role.name}</option>)}
                </select>
                <button type="button" disabled={busy || !selectedUser || !selectedAssignmentRole} onClick={() => void assignRole()} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.assign}</button>
              </div>
            </div>
          )}
          <div className="overflow-x-auto rounded-xl border bg-white">
            <table className="w-full min-w-[720px] text-start text-sm">
              <thead className="bg-slate-50 text-xs uppercase text-slate-500"><tr><th className="p-3">{t.fullName}</th><th className="p-3">{t.email}</th><th className="p-3">{t.assignedRoles}</th><th className="p-3">{t.created}</th></tr></thead>
              <tbody className="divide-y">{users.map((user) => <tr key={user.user_id}>
                <td className="p-3 font-medium text-slate-800"><bdi>{user.full_name || "—"}</bdi></td>
                <td className="p-3"><bdi dir="ltr">{user.email || "—"}</bdi></td>
                <td className="p-3"><div className="flex flex-wrap gap-2">{user.roles.map((role) => <span key={role.id} className="inline-flex items-center gap-2 rounded-full bg-slate-100 px-3 py-1 text-xs">{role.name}{canManageUsers && <button type="button" disabled={busy} onClick={() => void revokeRole(user.user_id, role.id)} className="font-bold text-red-700" aria-label={`${t.revoke} ${role.name}`}>×</button>}</span>)}{user.roles.length === 0 && "—"}</div></td>
                <td className="p-3 text-slate-500">{new Date(user.created_at).toLocaleDateString(locale)}</td>
              </tr>)}</tbody>
            </table>
            {users.length === 0 && <p className="p-5 text-sm text-slate-500">{t.noUsers}</p>}
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="text-sm text-slate-600" role="status">{usersTotal > 0 ? <><bdi>{new Intl.NumberFormat(locale).format(usersOffset + 1)}–{new Intl.NumberFormat(locale).format(usersOffset + users.length)} / {new Intl.NumberFormat(locale).format(usersTotal)}</bdi> {t.matchingUsers}</> : <>0 {t.matchingUsers}</>}</p>
            <div className="flex flex-wrap gap-2">
              <button type="button" disabled={busy || usersOffset === 0} onClick={() => browseUsers(usersSearch, Math.max(0, usersOffset - USER_PAGE_SIZE))} className="min-h-11 rounded-lg border px-4 text-sm font-semibold disabled:opacity-50">{t.previousUsers}</button>
              <button type="button" disabled={busy || usersOffset + USER_PAGE_SIZE >= usersTotal} onClick={() => browseUsers(usersSearch, usersOffset + USER_PAGE_SIZE)} className="min-h-11 rounded-lg border px-4 text-sm font-semibold disabled:opacity-50">{t.nextUsers}</button>
            </div>
          </div>
        </div>
      )}
      {activeTab === "policies" && <><InstitutionalPolicySettingsPanel permissions={permissions} language={language} /><FinancialStatementSettings permissions={permissions} language={language} /></>}
      {activeTab === "audit" && <AuditCompliancePanel key="administration-audit" scope="administration" embedded language={language}/>}
      {!loading && !loadFailed && activeTab === "roles" && (
        <div className="grid gap-5 xl:grid-cols-[minmax(220px,0.8fr)_minmax(0,1.5fr)]">
          <div className="space-y-4">
            {canManageRoles && <form onSubmit={(event) => { event.preventDefault(); void createRole(); }} className="space-y-3 rounded-xl border bg-white p-5">
              <h4 className="font-semibold text-[#10294b]">{t.createRole}</h4>
              <input required minLength={2} maxLength={100} value={newRoleName} onChange={(event) => setNewRoleName(event.target.value)} placeholder={t.roleName} className="w-full rounded-lg border p-2 text-sm" />
              <textarea value={newRoleDescription} onChange={(event) => setNewRoleDescription(event.target.value)} placeholder={t.description} rows={2} className="w-full rounded-lg border p-2 text-sm" />
              <button type="submit" disabled={busy || newRoleName.trim().length < 2} className="w-full rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.createRole}</button>
            </form>}
            <div className="space-y-2">{roles.map((role) => <button key={role.id} type="button" onClick={() => { selectedRoleRef.current = role.id; setSelectedRole(role.id); setSelectedPermissionIds(role.permissions.map((permission) => permission.id)); setRoleNameDraft(role.name); setRoleDescriptionDraft(role.description ?? ""); }} className={`w-full rounded-xl border p-4 text-start ${selectedRole === role.id ? "border-[#d6b45a] bg-amber-50" : "bg-white"}`}>
              <span className="block font-semibold text-[#10294b]">{role.name}</span>
              <span className="mt-1 block text-xs text-slate-500">{role.is_system_role ? t.systemRole : t.customRole} · {role.permissions.length} {t.permissionCount}</span>
            </button>)}</div>
            {roles.length === 0 && <p className="rounded-xl border bg-white p-5 text-sm text-slate-500">{t.noRoles}</p>}
          </div>
          <div className="rounded-xl border bg-white p-5">
            {currentRole ? <>
              <div className="mb-4 space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-3"><div><h4 className="font-semibold text-[#10294b]">{currentRole.name}</h4><p className="text-xs text-slate-500">{currentRole.is_system_role ? t.protected : currentRole.description || t.customRole}</p></div>
                  {canManageRoles && !currentRole.is_system_role && <button type="button" disabled={busy || roleNameDraft.trim().length < 2} onClick={() => void updateRole()} className="rounded-lg border border-[#10294b] px-4 py-2 text-sm font-semibold text-[#10294b] disabled:opacity-50">{t.saveDetails}</button>}
                </div>
                {canManageRoles && !currentRole.is_system_role && <div className="grid gap-3 md:grid-cols-2">
                  <input aria-label={t.roleName} minLength={2} maxLength={100} value={roleNameDraft} onChange={(event) => setRoleNameDraft(event.target.value)} className="rounded-lg border p-2 text-sm" />
                  <textarea aria-label={t.description} rows={1} value={roleDescriptionDraft} onChange={(event) => setRoleDescriptionDraft(event.target.value)} className="rounded-lg border p-2 text-sm" />
                </div>}
                {canManageRoles && !currentRole.is_system_role && <div className="flex justify-end"><button type="button" disabled={busy} onClick={() => void savePermissions()} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.save}</button></div>}
              </div>
              {Object.entries(groupedPermissions).map(([module, entries]) => <fieldset key={module} disabled={!canManageRoles || currentRole.is_system_role} className="mb-4 rounded-lg border p-3 disabled:opacity-70">
                <legend className="px-2 text-sm font-semibold capitalize text-[#10294b]">{auditModuleLabel(module,language)}</legend>
                <div className="grid gap-2 sm:grid-cols-2">{entries.map((permission) => <label key={permission.id} className="flex items-start gap-2 rounded-md p-2 text-sm hover:bg-slate-50">
                  <input type="checkbox" checked={selectedPermissionIds.includes(permission.id)} onChange={(event) => setSelectedPermissionIds((current) => event.target.checked ? [...current, permission.id] : current.filter((id) => id !== permission.id))} />
                  <span><span className="font-medium" title={permission.action}>{permissionActionLabel(permission.action,language)}</span>{permission.description && (language==="EN"?<span className="mt-0.5 block text-xs text-slate-500">{permission.description}</span>:
                    <details className="mt-1 text-xs text-slate-500"><summary>{language==="KU"?"وەسفی ڕەسەنی سیستەم":"وصف النظام الأصلي"}</summary><bdi lang="en">{permission.description}</bdi></details>)}</span>
                </label>)}</div>
              </fieldset>)}
              {currentRole.is_system_role && <p className="text-xs text-amber-700">{t.protected}</p>}
            </> : <p className="text-sm text-slate-500">{t.noRoles}</p>}
          </div>
        </div>
      )}
    </section>
  );
}
