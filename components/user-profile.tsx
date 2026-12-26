"use client";

import { shellLabels } from "@/src/lib/workspace-navigation";
import { tReport } from "@/src/lib/reporting-workspace";
import type { PermissionLoad } from "@/src/lib/workspace-authorization";

// Use the same verified /api/me response as the shell. A second request could
// disagree with the permission snapshot and display a false missing-role state.
export default function UserProfile({language="EN", authorization}: {language?: string; authorization: PermissionLoad}) {
  if (authorization.status === "loading") {
    return <span className="text-sm text-slate-500">{tReport(shellLabels.profileLoading,language)}</span>;
  }
  const profile = authorization.status === "ready" ? authorization.identity : null;
  if (!profile || profile.fullName === null || profile.roles === null) {
    return <span className="text-sm text-red-600">{tReport(shellLabels.unavailable,language)}</span>;
  }
  return (
    <div className="flex flex-col items-end">
      <span className="text-sm font-semibold text-slate-800">{profile.fullName}</span>
      <span className="text-xs font-medium text-blue-700">{profile.roles.join(", ") || tReport(shellLabels.noRole,language)}</span>
    </div>
  );
}
