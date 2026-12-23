"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";

export type JournalActionPermissions = {
  canSubmit: boolean;
  canApprove: boolean;
  canReverse: boolean;
};

const NO_JOURNAL_ACTION_PERMISSIONS: JournalActionPermissions = {
  canSubmit: false,
  canApprove: false,
  canReverse: false,
};

export async function loadJournalActionPermissions(): Promise<JournalActionPermissions> {
  try {
    const response = await fetch("/api/me", { cache: "no-store" });

    if (!response.ok) {
      throw new Error("Unable to load journal action permissions.");
    }

    const payload: unknown = await response.json();

    if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
      return NO_JOURNAL_ACTION_PERMISSIONS;
    }

    if (!("permissions" in payload)) {
      return NO_JOURNAL_ACTION_PERMISSIONS;
    }

    const permissions = payload.permissions;

    if (!Array.isArray(permissions)) {
      return NO_JOURNAL_ACTION_PERMISSIONS;
    }

    return {
      canSubmit: permissions.includes("accounting.create"),
      canApprove: permissions.includes("accounting.approve"),
      canReverse: permissions.includes("accounting.reverse"),
    };
  } catch (error) {
    console.error("Journal action permission loading failed.", error);
    return NO_JOURNAL_ACTION_PERMISSIONS;
  }
}

export async function handleJournalActionResponse(
  response: Response,
  fallbackMessage: string,
  onSuccess: () => void
): Promise<void> {
  if (!response.ok) {
    let message = fallbackMessage;

    try {
      const payload: unknown = await response.json();

      if (
        payload &&
        typeof payload === "object" &&
        "error" in payload &&
        typeof payload.error === "string" &&
        payload.error.trim()
      ) {
        message = payload.error;
      }
    } catch {
      message = fallbackMessage;
    }

    throw new Error(message);
  }

  onSuccess();
}

export function JournalEntryWorkflowActions({
  status,
  canSubmit,
  canApprove,
  submitting,
  posting,
  submissionError,
  postingError,
  onSubmit,
  onPost,
}: {
  status: string;
  canSubmit: boolean;
  canApprove: boolean;
  submitting: boolean;
  posting: boolean;
  submissionError: string;
  postingError: string;
  onSubmit: () => void;
  onPost: () => void;
}) {
  const { t } = useAccountingUi();
  return (
    <>
      {status === "draft" && canSubmit && (
        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <p className="text-sm text-slate-600">
              {t("Submit this Draft journal for approval.")}
            </p>
            <button
              type="button"
              onClick={onSubmit}
              disabled={submitting}
              className="rounded-lg bg-[#10294b] px-5 py-3 text-sm font-bold text-white hover:bg-[#193b66] disabled:cursor-not-allowed disabled:opacity-50"
            >
              {t(submitting ? "Submitting..." : "Submit Journal")}
            </button>
          </div>
          {submissionError && (
            <p className="mt-3 text-sm text-red-700" role="alert">
              {t(submissionError)}
            </p>
          )}
        </section>
      )}

      {status === "submitted" && canApprove && (
        <section className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <p className="text-sm text-slate-600">
              {t("Approve and post this submitted journal.")}
            </p>
            <button
              type="button"
              onClick={onPost}
              disabled={posting}
              className="rounded-lg bg-[#10294b] px-5 py-3 text-sm font-bold text-white hover:bg-[#193b66] disabled:cursor-not-allowed disabled:opacity-50"
            >
              {t(posting ? "Posting..." : "Approve and Post")}
            </button>
          </div>
          {postingError && (
            <p className="mt-3 text-sm text-red-700" role="alert">
              {t(postingError)}
            </p>
          )}
        </section>
      )}
    </>
  );
}
