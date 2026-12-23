"use client";

import { useRef, useState } from "react";
import { signOutAndReplace } from "@/src/lib/sign-out-navigation";
import { createClient } from "@/src/lib/supabase-client";

const copy = {
  EN: { action: "Sign out", pending: "Signing out…", error: "Unable to sign out. Please try again." },
  KU: { action: "چوونەدەرەوە", pending: "چوونەدەرەوە بەردەوامە…", error: "چوونەدەرەوە سەرکەوتوو نەبوو. تکایە دووبارە هەوڵ بدەوە." },
  AR: { action: "تسجيل الخروج", pending: "جارٍ تسجيل الخروج…", error: "تعذر تسجيل الخروج. حاول مرة أخرى." },
} as const;

export default function LogoutButton({ language = "EN" }: { language?: string }) {
  const t = copy[language as keyof typeof copy] ?? copy.EN;
  const pending = useRef(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(false);

  async function handleLogout() {
    if (pending.current) return;
    pending.current = true;
    setLoading(true);
    setError(false);

    try {
      const success = await signOutAndReplace(
        () => createClient().auth.signOut(),
        (path) => window.location.replace(path),
      );
      setError(!success);
    } catch {
      setError(true);
    } finally {
      pending.current = false;
      setLoading(false);
    }
  }

  return (
    <div>
      <button
        type="button"
        onClick={handleLogout}
        aria-busy={loading}
        disabled={loading}
        className="min-h-11 rounded-lg bg-red-600 px-4 py-2 text-sm font-semibold text-white transition hover:bg-red-700 disabled:opacity-50"
      >
        {loading ? t.pending : t.action}
      </button>
      {error && <p role="alert" className="mt-2 text-xs text-red-600">{t.error}</p>}
    </div>
  );
}
