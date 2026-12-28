"use client";

import { useEffect, useMemo, useState, type FormEvent } from "react";
import { auditActionLabel, auditDescriptionLabel, auditModuleCodes, auditModuleLabel, auditTableLabel } from "@/src/lib/audit-display";
import { workspaceCount, workspaceTimestamp } from "@/src/lib/workspace-format";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";

type AuditRecord = {
  id: string;
  user_id: string | null;
  action: string;
  module: string;
  table_name: string | null;
  record_id: string | null;
  description: string | null;
  created_at: string;
};

type Filters = {
  q: string;
  module: string;
  action: string;
  table: string;
  record_id: string;
  actor_id: string;
  from: string;
  to: string;
};

const EMPTY_FILTERS: Filters = {
  q: "", module: "", action: "", table: "", record_id: "", actor_id: "", from: "", to: "",
};

const COPY = {
  EN: {
    administration: "Administration Audit", search: "Search audit events", copyId: "Copy ID", copied: "ID copied", copyUnavailable: "Select the ID to copy it.", eventId: "Event ID",
    title: "Audit & Compliance", subtitle: "Read-only register of recorded system events. Displayed times and date filters use Coordinated Universal Time (UTC).",
    refresh: "Refresh", filter: "Apply filters", clear: "Clear", allModules: "All modules", module: "Module",
    action: "Action", table: "Table", record: "Record ID", actor: "Actor user ID",
    from: "From date (UTC)", to: "To date (UTC)", time: "Recorded at (UTC)", description: "Description",
    noRows: "No audit records match these filters.", loading: "Loading audit records…",
    error: "Unable to load audit records.", previous: "Previous", next: "Next",
    page: "Page", of: "of", total: "records", noActor: "System / unavailable",
    immutable: "Audit entries are read-only. Sensitive before/after data is not exposed in this register.",
  },
  KU: {
    administration: "مێژووی چاودێری بەڕێوەبردن", search: "گەڕان لە ڕووداوەکانی چاودێری", copyId: "کۆپیکردنی ناسنامە", copied: "ناسنامە کۆپی کرا", copyUnavailable: "ناسنامەکە دیاری بکە بۆ کۆپیکردن.", eventId: "ناسنامەی ڕووداو",
    title: "چاودێری و پابەندبوون", subtitle: "تۆماری تەنها-خوێندنەوەی ڕووداوە تۆمارکراوەکانی سیستەم. کاتی پیشاندراو و فلتەری بەروار بە کاتی جیهانی (UTC) ـن.",
    refresh: "نوێکردنەوە", filter: "جێبەجێکردنی فلتەر", clear: "پاککردنەوە", allModules: "هەموو مۆدیولەکان", module: "مۆدیول",
    action: "کردار", table: "خشتە", record: "ناسنامەی تۆمار", actor: "ناسنامەی بەکارهێنەر",
    from: "لە بەرواری (UTC)", to: "تا بەرواری (UTC)", time: "کاتی تۆمارکردن (UTC)", description: "وەسف",
    noRows: "هیچ تۆمارێکی چاودێری بەم فلتەرانە نەدۆزرایەوە.", loading: "تۆمارەکانی چاودێری بار دەکرێن…",
    error: "نەتوانرا تۆمارەکانی چاودێری بار بکرێن.", previous: "پێشوو", next: "دواتر",
    page: "لاپەڕە", of: "لە", total: "تۆمار", noActor: "سیستەم / بەردەست نییە",
    immutable: "تۆمارەکانی چاودێری تەنها بۆ خوێندنەوەن. زانیاری هەستیار پیشان نادرێت.",
  },
  AR: {
    administration: "سجل تدقيق الإدارة", search: "البحث في أحداث التدقيق", copyId: "نسخ المعرّف", copied: "نُسخ المعرّف", copyUnavailable: "حدد المعرّف لنسخه.", eventId: "معرّف الحدث",
    title: "التدقيق والامتثال", subtitle: "سجل للقراءة فقط بأحداث النظام المسجلة. تستخدم الأوقات المعروضة ومرشحات التاريخ التوقيت العالمي المنسق (UTC).",
    refresh: "تحديث", filter: "تطبيق المرشحات", clear: "مسح", allModules: "جميع الوحدات", module: "الوحدة",
    action: "الإجراء", table: "الجدول", record: "معرّف السجل", actor: "معرّف المستخدم",
    from: "من تاريخ (UTC)", to: "إلى تاريخ (UTC)", time: "وقت التسجيل (UTC)", description: "الوصف",
    noRows: "لا توجد سجلات تدقيق تطابق هذه المرشحات.", loading: "جارٍ تحميل سجلات التدقيق…",
    error: "تعذر تحميل سجلات التدقيق.", previous: "السابق", next: "التالي",
    page: "صفحة", of: "من", total: "سجلات", noActor: "النظام / غير متاح",
    immutable: "سجلات التدقيق للقراءة فقط. لا تُعرض بيانات ما قبل التغيير وبعده الحساسة هنا.",
  },
} as const;

const administrationModules = ["settings_users","policy_settings"];

export function AuditRecordIdentifier({id,label,copyLabel,onCopy}:{id:string;label:string;copyLabel:string;onCopy:(id:string)=>void}) {
 return <div className="flex flex-wrap items-center gap-1"><bdi dir="ltr" className="break-all font-mono text-xs select-all">{id}</bdi>
  <button type="button" className="rounded border px-2 py-1 text-xs" aria-label={`${copyLabel}: ${label}`} onClick={()=>onCopy(id)}>{copyLabel}</button>
 </div>;
}

export default function AuditCompliancePanel({ language = "EN", scope = "all", embedded = false }: { language?: string; scope?: "all"|"administration"; embedded?: boolean }) {
  const lang = language === "KU" || language === "AR" ? language : "EN";
  const t = COPY[lang];
  const [draft, setDraft] = useState<Filters>(EMPTY_FILTERS);
  const [filters, setFilters] = useState<Filters>(EMPTY_FILTERS);
  const [records, setRecords] = useState<AuditRecord[] | null>(null);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [refreshKey, setRefreshKey] = useState(0);
  const loading = records === null;
  const [error, setError] = useState(false);
  const [modules,setModules] = useState<string[]>([]);
  const [copyStatus,setCopyStatus] = useState("");
  const moduleChoices = useMemo(()=>Array.from(new Set([...(scope==="administration"?administrationModules:auditModuleCodes),...modules]))
    .sort((a,b)=>auditModuleLabel(a,lang).localeCompare(auditModuleLabel(b,lang))),[scope,modules,lang]);
  async function copyIdentifier(id:string){
    try{await navigator.clipboard.writeText(id);setCopyStatus(t.copied);}catch{setCopyStatus(t.copyUnavailable);}
  }
  const pageSize = 25;
  const totalPages = Math.max(1, Math.ceil(total / pageSize));

  const queryString = useMemo(() => {
    const params = new URLSearchParams({ page: String(page), page_size: String(pageSize), scope });
    for (const [key, value] of Object.entries(filters)) {
      if (value) params.set(key, value);
    }
    return params.toString();
  }, [filters, page, scope]);

  useEffect(() => {
    let active = true;
    const load = async () => {
      try {
        const response = await fetch(`/api/audit?${queryString}`, { cache: "no-store" });
        const payload = await response.json();
        if (!response.ok || payload.success !== true) throw new Error("audit_request_failed");
        if (!active) return;
        setError(false);
        setRecords(payload.records ?? []);
        setTotal(payload.total ?? 0);
        setModules(Array.isArray(payload.modules)?payload.modules.filter((item:unknown):item is string=>typeof item==="string"):[]);
      } catch {
        if (!active) return;
        setRecords([]);
        setTotal(0);
        setError(true);
      }
    };
    void load();
    return () => { active = false; };
  }, [queryString, refreshKey]);

  const updateDraft = (key: keyof Filters, value: string) => {
    setDraft((current) => ({ ...current, [key]: value }));
  };

  const applyFilters = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setRecords(null);
    setRefreshKey((value) => value + 1);
    setPage(1);
    setFilters({ ...draft });
  };

  const clearFilters = () => {
    setRecords(null);
    setRefreshKey((value) => value + 1);
    setDraft(EMPTY_FILTERS);
    setFilters(EMPTY_FILTERS);
    setPage(1);
  };

  return (
    <section className="space-y-5" {...workspaceLanguage(lang)}>
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          {!embedded&&<h2 className="text-2xl font-bold text-[#10294b]">{scope==="administration"?t.administration:t.title}</h2>}
          <p className="mt-1 text-sm text-slate-500">{t.subtitle}</p>
        </div>
        <button type="button" onClick={() => { setRecords(null); setRefreshKey((value) => value + 1); }} disabled={loading}
          className="rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-700 disabled:opacity-50">
          {t.refresh}
        </button>
      </header>

      <form onSubmit={applyFilters} className="grid gap-3 rounded-xl border border-slate-200 bg-white p-4 sm:grid-cols-2 xl:grid-cols-4">
        <label className="space-y-1 text-sm sm:col-span-2"><span className="font-medium text-slate-700">{t.search}</span>
          <input type="search" value={draft.q} onChange={e=>updateDraft("q",e.target.value)} maxLength={150} className="w-full rounded-lg border border-slate-300 p-2"/>
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.module}</span>
          <select value={draft.module} onChange={(e) => updateDraft("module", e.target.value)} className="w-full rounded-lg border border-slate-300 p-2">
            <option value="">{t.allModules}</option>{moduleChoices.map((value) => <option key={value} value={value}>{auditModuleLabel(value, lang)}</option>)}
          </select>
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.action}</span>
          <input value={draft.action} onChange={(e) => updateDraft("action", e.target.value)} maxLength={50} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.table}</span>
          <input value={draft.table} onChange={(e) => updateDraft("table", e.target.value)} maxLength={100} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.record}</span>
          <input value={draft.record_id} onChange={(e) => updateDraft("record_id", e.target.value)} maxLength={36} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.actor}</span>
          <input value={draft.actor_id} onChange={(e) => updateDraft("actor_id", e.target.value)} maxLength={36} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.from}</span>
          <input type="date" value={draft.from} onChange={(e) => updateDraft("from", e.target.value)} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <label className="space-y-1 text-sm"><span className="font-medium text-slate-700">{t.to}</span>
          <input type="date" value={draft.to} onChange={(e) => updateDraft("to", e.target.value)} className="w-full rounded-lg border border-slate-300 p-2" />
        </label>
        <div className="flex items-end gap-2">
          <button type="submit" className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t.filter}</button>
          <button type="button" onClick={clearFilters} className="rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-slate-700">{t.clear}</button>
        </div>
      </form>

      <p className="text-xs text-slate-500">{t.immutable}</p><p role="status" className="text-xs text-slate-600">{copyStatus}</p>
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{t.error}</p>}

      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white">
        <table className="w-full min-w-[900px] text-start text-sm">
          <thead className="bg-slate-50 text-xs uppercase text-slate-500">
            <tr><th scope="col" className="p-3">{t.time}</th><th scope="col" className="p-3">{t.module}</th><th scope="col" className="p-3">{t.action}</th><th scope="col" className="p-3">{t.table}</th><th scope="col" className="p-3">{t.record}</th><th scope="col" className="p-3">{t.actor}</th><th scope="col" className="p-3">{t.description}</th><th scope="col" className="p-3">{t.eventId}</th></tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {(records ?? []).map((record) => <tr key={record.id}>
              <td className="whitespace-nowrap p-3 text-slate-500"><time dateTime={record.created_at}>{workspaceTimestamp(record.created_at, lang, "UTC")}</time></td>
              <td className="p-3 font-medium">{auditModuleLabel(record.module, lang)}</td>
              <td className="p-3"><bdi title={record.action}>{auditActionLabel(record.action, lang)}</bdi></td>
              <td className="p-3">{record.table_name ? <bdi title={record.table_name}>{auditTableLabel(record.table_name, lang)}</bdi> : "—"}</td>
              <td className="p-3 font-mono text-xs">{record.record_id ? <AuditRecordIdentifier id={record.record_id} label={t.record} copyLabel={t.copyId} onCopy={copyIdentifier}/> : "—"}</td>
              <td className="p-3 font-mono text-xs">{record.user_id ? <AuditRecordIdentifier id={record.user_id} label={t.actor} copyLabel={t.copyId} onCopy={copyIdentifier}/> : t.noActor}</td>
              <td className="max-w-[260px] p-3 text-slate-600"><bdi>{record.description ? auditDescriptionLabel(record.description, lang, record.module) : "—"}</bdi></td>
              <td className="p-3"><AuditRecordIdentifier id={record.id} label={t.eventId} copyLabel={t.copyId} onCopy={copyIdentifier}/></td>
            </tr>)}
          </tbody>
        </table>
        {!loading && !error && records?.length === 0 && <p className="p-6 text-center text-sm text-slate-500">{t.noRows}</p>}
        {loading && <p className="p-6 text-center text-sm text-slate-500">{t.loading}</p>}
      </div>

      <footer className="flex flex-wrap items-center justify-between gap-3 text-sm text-slate-600">
        <span>{loading||error?"—":workspaceCount(total, lang)} {t.total}</span>
        <div className="flex items-center gap-3">
          <button type="button" disabled={loading || page <= 1} onClick={() => { setRecords(null); setRefreshKey((value) => value + 1); setPage((value) => Math.max(1, value - 1)); }} className="rounded-lg border border-slate-300 px-3 py-2 disabled:opacity-40">{t.previous}</button>
          <span>{t.page} {workspaceCount(page, lang)} {t.of} {loading||error?"—":workspaceCount(totalPages, lang)}</span>
          <button type="button" disabled={loading || page >= totalPages} onClick={() => { setRecords(null); setRefreshKey((value) => value + 1); setPage((value) => value + 1); }} className="rounded-lg border border-slate-300 px-3 py-2 disabled:opacity-40">{t.next}</button>
        </div>
      </footer>
    </section>
  );
}
