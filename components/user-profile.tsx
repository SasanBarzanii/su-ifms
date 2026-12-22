
"use client";

import { useEffect, useState } from "react";
import { shellLabels } from "@/src/lib/workspace-navigation";
import { tReport } from "@/src/lib/reporting-workspace";

type UserProfileData = {
  fullName: string;
  email?: string;
  roles: string[];
  permissions: string[];
};

export default function UserProfile({language="EN"}:{language?:string}) {
  const [profile, setProfile] = useState<UserProfileData | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    async function loadProfile() {
      try {
        const response = await fetch("/api/me", {
          cache: "no-store",
        });

        if (!response.ok) {
          throw new Error("Unable to load profile");
        }

        const data: UserProfileData = await response.json();
        setProfile(data);
      } catch (error) {
        console.error("Profile loading failed:", error);
      } finally {
        setLoading(false);
      }
    }

    loadProfile();
  }, []);

  if (loading) {
    return <span className="text-sm text-slate-500">{tReport(shellLabels.profileLoading,language)}</span>;
  }

  if (!profile) {
    return <span className="text-sm text-red-600">{tReport(shellLabels.unavailable,language)}</span>;
  }

  return (
    <div className="flex flex-col items-end">
      <span className="text-sm font-semibold text-slate-800">
        {profile.fullName}
      </span>
      <span className="text-xs font-medium text-blue-700">
        {profile.roles.join(", ") || tReport(shellLabels.noRole,language)}
      </span>
    </div>
  );
}
