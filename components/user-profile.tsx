
"use client";

import { useEffect, useState } from "react";

type UserProfileData = {
  fullName: string;
  email?: string;
  roles: string[];
  permissions: string[];
};

export default function UserProfile() {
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
    return <span className="text-sm text-slate-500">Loading profile...</span>;
  }

  if (!profile) {
    return <span className="text-sm text-red-600">Profile unavailable</span>;
  }

  return (
    <div className="flex flex-col items-end">
      <span className="text-sm font-semibold text-slate-800">
        {profile.fullName}
      </span>
      <span className="text-xs font-medium text-blue-700">
        {profile.roles.join(", ") || "No role assigned"}
      </span>
    </div>
  );
}
