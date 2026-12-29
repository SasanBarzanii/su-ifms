"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { clearPendingAiProposal } from "@/src/lib/ai-sib/pending-proposal";
import { createClient } from "@/src/lib/supabase-client";
import { fetchWorkspaceAuthorization, type PermissionLoad } from "@/src/lib/workspace-authorization";
import { shellLabels } from "@/src/lib/workspace-navigation";
import { tReport } from "@/src/lib/reporting-workspace";

export function useWorkspaceAuthorization() {
  const [authorization, setAuthorization] = useState<PermissionLoad>({ status: "loading" });
  const [attempt, setAttempt] = useState(0);
  const lastAuthorization=useRef("");
  useEffect(() => {
    let controller:AbortController|null=null;
    let refreshTimer:ReturnType<typeof setTimeout>|undefined;
    const refresh=()=>{
      controller?.abort();
      const next=new AbortController();controller=next;
      void fetchWorkspaceAuthorization(next.signal).then(result=>{
        if(!next.signal.aborted){
          const key=result.status==="ready"?JSON.stringify([result.identity.userId,[...result.identity.permissions].sort()]):"";
          if(lastAuthorization.current&&lastAuthorization.current!==key)clearPendingAiProposal();
          lastAuthorization.current=key;
          setAuthorization(result);
        }
      });
    };
    refresh();
    const onVisible=()=>{if(document.visibilityState==="visible")refresh();};
    const {data:{subscription}}=createClient().auth.onAuthStateChange(event=>{
      if(event==="SIGNED_OUT"){
        controller?.abort();clearTimeout(refreshTimer);
        lastAuthorization.current="";clearPendingAiProposal();setAuthorization({status:"unauthenticated"});
      }else if(event==="SIGNED_IN"||event==="TOKEN_REFRESHED"||event==="USER_UPDATED"){
        clearTimeout(refreshTimer);refreshTimer=setTimeout(refresh,0);
      }
    });
    window.addEventListener("focus",onVisible);
    document.addEventListener("visibilitychange",onVisible);
    const interval=setInterval(onVisible,30_000);
    return ()=>{controller?.abort();clearTimeout(refreshTimer);clearInterval(interval);subscription.unsubscribe();window.removeEventListener("focus",onVisible);document.removeEventListener("visibilitychange",onVisible);};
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
