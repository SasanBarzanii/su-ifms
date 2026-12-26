"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { fetchWorkspaceAuthorization, type PermissionLoad } from "@/src/lib/workspace-authorization";
import { shellLabels } from "@/src/lib/workspace-navigation";
import { tReport } from "@/src/lib/reporting-workspace";

export function useWorkspaceAuthorization() {
  const [authorization, setAuthorization] = useState<PermissionLoad>({ status: "loading" });
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    const controller = new AbortController();
    void fetchWorkspaceAuthorization(controller.signal).then(result => {
      if (!controller.signal.aborted) setAuthorization(result);
    });
    return () => controller.abort();
  }, [attempt]);

  function retry() {
    // Remove all access until a fresh authoritative response has been received.
    setAuthorization({ status: "loading" });
    setAttempt(previous => previous + 1);
  }
  return { authorization, retry };
}

export function AuthorizationStatus({ status, language, retry }: {
  status: Exclude<PermissionLoad["status"], "ready">;
  language: string;
  retry: () => void;
}) {
  const label = (key: keyof typeof shellLabels) => tReport(shellLabels[key], language);
  if (status === "loading") return <p role="status" className="text-sm text-slate-600">{label("loading")}</p>;
  return (
    <section className="rounded-xl border border-amber-300 bg-white p-5 text-start">
      <p role="alert" className="font-semibold text-slate-800">
        {label(status === "unauthenticated" ? "sessionRequired" : "permissionUnavailable")}
      </p>
      <p className="mt-1 text-sm text-slate-600">
        {label(status === "unauthenticated" ? "sessionHint" : "permissionRetryHint")}
      </p>
      <div className="mt-4 flex flex-wrap gap-3">
        <button type="button" onClick={retry} className="min-h-11 rounded-lg bg-[#10294b] px-4 text-sm font-semibold text-white">{label("retryPermissions")}</button>
        {status === "unauthenticated" && <Link href="/login" className="inline-flex min-h-11 items-center rounded-lg border border-[#10294b] px-4 text-sm font-semibold text-[#10294b]">{label("signInAgain")}</Link>}
      </div>
    </section>
  );
}
