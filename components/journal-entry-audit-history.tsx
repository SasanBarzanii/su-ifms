"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";
import { useState } from "react";

export type JournalAuditHistoryRecord = {
  action: string;
  table_name: string;
  record_id: string;
  description: string | null;
  created_at: string;
};

type JournalAuditHistoryPanelProps = {
  expanded: boolean;
  loading: boolean;
  error: string;
  available: boolean | null;
  records: JournalAuditHistoryRecord[];
  onToggle: () => void;
  hasMore?: boolean;
  onMore?: () => void;
};

export function JournalAuditHistoryPanel({
  expanded,
  loading,
  error,
  available,
  records,
  onToggle,
  hasMore, onMore,
}: JournalAuditHistoryPanelProps) {
  const { t } = useAccountingUi();
  return (
    <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <div className="flex items-center justify-between gap-4">
        <h2 className="text-lg font-bold text-[#10294b]">{t("Audit History")}</h2>
        <button
          type="button"
          aria-expanded={expanded}
          onClick={onToggle}
          disabled={loading}
          className="font-semibold text-blue-800 underline disabled:opacity-50"
        >
          {expanded ? t("Hide history") : t("View history")}
        </button>
      </div>

      {expanded && (
        <div className="mt-4">
          {loading ? (
            <p role="status">{t("Loading journal audit history...")}</p>
          ) : error ? (
            <p role="alert" className="text-sm text-red-700">
              {t(error)}
            </p>
          ) : available === false ? (
            <p className="text-sm text-amber-800">
              {t("You do not have permission to view audit history.")}
            </p>
          ) : records.length === 0 ? (
            <p className="text-sm text-slate-500">
              {t("No audit history is available for this journal.")}
            </p>
          ) : (
            <ul className="space-y-3">
              {records.map((record, index) => (
                <li
                  key={`${record.record_id}-${record.created_at}-${index}`}
                  className="rounded-lg border border-slate-200 bg-slate-50 p-3"
                >
                  <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500">
                    <span className="font-semibold text-slate-700">
                      {record.action}
                    </span>
                    <span>{record.table_name}</span>
                    <span>{record.record_id}</span>
                    <time dateTime={record.created_at}>
                      {record.created_at}
                    </time>
                  </div>
                  <p className="mt-2 text-sm text-slate-800">
                    {record.description || t("No description available.")}
                  </p>
                </li>
              ))}
            </ul>
          )}
          {hasMore && !loading && available === true && (
            <button type="button" className="mt-3 rounded border px-3 py-2 text-sm" onClick={onMore}>{t("Load more history")}</button>
          )}
        </div>
      )}
    </section>
  );
}

export function JournalEntryAuditHistory({
  journalEntryId,
}: {
  journalEntryId: string;
}) {
  const { t } = useAccountingUi();
  const [expanded, setExpanded] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [available, setAvailable] = useState<boolean | null>(null);
  const [records, setRecords] = useState<JournalAuditHistoryRecord[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [cursor,setCursor]=useState<{at:string;id:string}|null>(null);

  async function toggleHistory() {
    if (expanded) {
      setExpanded(false);
      return;
    }

    setExpanded(true);

    if (loaded) return;

    await loadHistory();
  }

  async function loadHistory(next?:{at:string;id:string}) {
    setLoading(true);
    setError("");

    try {
      const response = await fetch(
        `/api/accounting/journal-entries/${encodeURIComponent(journalEntryId)}/audit-history${next?"?"+new URLSearchParams({before_at:next.at,before_id:next.id}):""}`,
        { cache: "no-store" }
      );

      if (!response.ok) {
        throw new Error("Unable to retrieve journal audit history.");
      }

      const data = await response.json();

      if (data.audit_history_available !== true) {
        setAvailable(false);
        setRecords([]);
        setCursor(null);
      } else {
        setAvailable(true);
        setRecords(previous=>[...(next?previous:[]), ...(Array.isArray(data.audit_history) ? data.audit_history : [])]);
        setCursor(data.next_cursor??null);
      }

      setLoaded(true);
    } catch {
      setError("Unable to retrieve journal audit history.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <JournalAuditHistoryPanel
      expanded={expanded}
      loading={loading}
      error={t(error)}
      available={available}
      records={records}
      onToggle={toggleHistory}
      hasMore={!!cursor}
      onMore={()=>{if(cursor)void loadHistory(cursor);}}
    />
  );
}
