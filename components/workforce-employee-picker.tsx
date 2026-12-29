"use client";

import { useEffect, useState } from "react";
import { useRegisterRevision } from "@/src/lib/use-register-revision";

type Employee = { id: string; employee_number: string; full_name: string; full_name_ku?: string | null; full_name_ar?: string | null };
type Language = "EN" | "KU" | "AR";

const copy = {
  EN: ["Search by name or employee number", "Previous", "Next", "No matching employees", "Unable to load employees", "Choose an employee", "Loading employees…"],
  KU: ["بە ناو یان ژمارەی کارمەند بگەڕێ", "پێشوو", "دواتر", "هیچ کارمەندێک نەدۆزرایەوە", "نەتوانرا کارمەندەکان بار بکرێن", "کارمەندێک هەڵبژێرە", "کارمەندەکان بار دەکرێن…"],
  AR: ["ابحث بالاسم أو الرقم الوظيفي", "السابق", "التالي", "لا يوجد موظفون مطابقون", "تعذر تحميل الموظفين", "اختر موظفًا", "جارٍ تحميل الموظفين…"],
} as const;

export default function WorkforceEmployeePicker({
  language, value, onChange, className, date, unseparated, includeArchived, fallback,
}: {
  language: Language; value: string; onChange: (id: string) => void; className?: string;
  date?: string; unseparated?: boolean; includeArchived?: boolean; fallback?: Employee;
}) {
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(1);
  const [options, setOptions] = useState<Employee[]>([]);
  const [current, setCurrent] = useState<Employee | null>(null);
  const [hasMore, setHasMore] = useState(false);
  const [readState, setReadState] = useState<{key:string;status:"ready"|"failed"} | null>(null);
  const [searchLabel, previous, next, empty, failed, choose, loadingLabel] = copy[language];
  const {revision,invalidate,isCurrent}=useRegisterRevision();
  const key=JSON.stringify([query,page,date,value,unseparated,includeArchived,revision]);
  const ready=readState?.key===key&&readState.status==="ready";
  const error=readState?.key===key&&readState.status==="failed";
  const visibleOptions=ready?options:[];
  const display = (row: Employee) => row.employee_number + " · " +
    ((language === "KU" ? row.full_name_ku : language === "AR" ? row.full_name_ar : row.full_name) || row.full_name);
  useEffect(() => {
    const controller = new AbortController();
    const delay = query ? 230 : 0;
    const timer = window.setTimeout(async () => {
      const params = new URLSearchParams({ q: query, page: String(page) });
      if (date) params.set("date", date);
      if (value) params.set("selected", value);
      if (unseparated) params.set("unseparated", "1");
      if (includeArchived) params.set("archived", "1");
      try {
        const res = await fetch("/api/hr/employee-picker?" + params, { cache: "no-store", signal: controller.signal });
        if (!res.ok) throw new Error();
        const data = await res.json();
        if(controller.signal.aborted||!isCurrent(revision))return;
        setOptions(data.employees ?? []);
        setCurrent(data.selected ?? null);
        setHasMore(data.has_more === true);
        setReadState({key,status:"ready"});
      } catch {
        if (!controller.signal.aborted&&isCurrent(revision)) { setReadState({key,status:"failed"}); setHasMore(false); }
      }
    }, delay);
    return () => { window.clearTimeout(timer); controller.abort(); };
  }, [query, page, date, value, unseparated, includeArchived, key,revision,isCurrent]);

  const selected = [current, fallback].find(e => e?.id === value);
  return <div className="grid gap-2">
    <input aria-label={searchLabel} placeholder={searchLabel} className={className ?? "rounded border bg-white p-2"}
      maxLength={200} value={query} onChange={e => { invalidate();setQuery(e.target.value); setPage(1); }} />
    <select aria-label={choose} required className={className ?? "rounded border bg-white p-2"} value={value} disabled={!ready}
      onChange={e => {if(ready&&isCurrent(revision)){invalidate();onChange(e.target.value);}}}>
      <option value="">—</option>
      {value && !visibleOptions.some(e => e.id === value) && <option value={value}>{selected ? display(selected) : value}</option>}
      {visibleOptions.map(e => <option key={e.id} value={e.id}>{display(e)}</option>)}
    </select>
    {error ? <p role="alert" className="text-xs text-red-700">{failed}</p> : !ready ? <p role="status" className="text-xs text-slate-500">{loadingLabel}</p> : visibleOptions.length === 0 && <p className="text-xs text-slate-500">{empty}</p>}
    {(page > 1 || hasMore) && <div className="flex gap-2 text-xs">
      <button type="button" className="rounded border px-2 py-1 disabled:opacity-50" disabled={!ready||page === 1}
        onClick={() => {invalidate();setPage(p => p - 1);}}>{previous}</button>
      <button type="button" className="rounded border px-2 py-1 disabled:opacity-50" disabled={!ready||!hasMore}
        onClick={() => {invalidate();setPage(p => p + 1);}}>{next}</button>
    </div>}
  </div>;
}
