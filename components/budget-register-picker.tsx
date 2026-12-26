"use client";

import { useState } from "react";

type Option = { id: string; label: string };
const PAGE_SIZE = 50;
export const budgetPickerCopy = {
  EN: { search: "Search", matching: "Matching choices", previous: "Previous", next: "Next", choose: "Choose" },
  KU: { search: "گەڕان", matching: "هەڵبژاردە هاوتاکان", previous: "پێشوو", next: "دواتر", choose: "هەڵبژێرە" },
  AR: { search: "بحث", matching: "الخيارات المطابقة", previous: "السابق", next: "التالي", choose: "اختر" },
} as const;

export function budgetPickerPage(options: Option[], search: string, page: number, selectedId: string) {
  // These options have already been retrieved completely through the authorized API.
  // Only render a small page; never lose a confirmed selection during search/paging.
  const term = search.trim().toLocaleLowerCase();
  const matches = term ? options.filter(option => option.label.toLocaleLowerCase().includes(term)) : options;
  const selected = options.find(option => option.id === selectedId);
  const visible = matches.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);
  const pinned = selected && !visible.some(option => option.id === selected.id) ? selected : undefined;
  return { visible, pinned, total: matches.length, hasMore: page * PAGE_SIZE < matches.length };
}

export default function BudgetRegisterPicker({options,label,language,name,value,onChange,required,disabled,className}:{
  options: Option[];
  label: string;
  language: string;
  name?: string;
  value?: string;
  onChange?: (id: string) => void;
  required?: boolean;
  disabled?: boolean;
  className?: string;
}) {
  const t = budgetPickerCopy[language as keyof typeof budgetPickerCopy] ?? budgetPickerCopy.EN;
  const [search, setSearch] = useState("");
  const [page, setPage] = useState(1);
  const [internalValue, setInternalValue] = useState("");
  const selected = value ?? internalValue;
  const {visible,pinned,total,hasMore} = budgetPickerPage(options,search,page,selected);
  const style = className ?? "block w-full rounded border p-2";
  return <div className="grid min-w-0 gap-1">
    <label className="text-sm">{t.search} · {label}
      <input aria-label={`${t.search} · ${label}`} className={style} maxLength={100} disabled={disabled} value={search} onChange={event => { setSearch(event.target.value); setPage(1); }} />
    </label>
    <label className="text-sm">{label}
      <select aria-label={label} className={style} name={name} required={required} disabled={disabled} value={selected} onChange={event => { setInternalValue(event.target.value); onChange?.(event.target.value); }}>
        <option value="">— {t.choose} —</option>
        {pinned && <option value={pinned.id}>{pinned.label}</option>}
        {visible.map(option => <option key={option.id} value={option.id}>{option.label}</option>)}
      </select>
    </label>
    <div className="flex flex-wrap items-center gap-2 text-xs text-slate-600">
      <span role="status">{t.matching}: {total}</span>
      {(page>1||hasMore) && <>
        <button type="button" disabled={disabled||page===1} className="rounded border px-2 py-1 disabled:opacity-50" onClick={()=>setPage(p=>p-1)}>{t.previous}</button>
        <button type="button" disabled={disabled||!hasMore} className="rounded border px-2 py-1 disabled:opacity-50" onClick={()=>setPage(p=>p+1)}>{t.next}</button>
      </>}
    </div>
  </div>;
}
