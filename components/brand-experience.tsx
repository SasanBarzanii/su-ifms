"use client";

import { createContext, useContext, useEffect, useState, useSyncExternalStore, type CSSProperties, type ReactNode } from "react";
import Image from "next/image";
import {
  BRAND_ASSETS, BRAND_LANGUAGE_COOKIE, BRAND_LANGUAGE_STORAGE_KEY, BRAND_WELCOME_DURATION_MS,
  BRAND_WELCOME_STORAGE_KEY, brandCopy, normalizeBrandLanguage, type BrandLanguage,
} from "@/src/lib/brand";

const LANGUAGE_EVENT = "su-ifms:language-changed";
let languageFallback: BrandLanguage | null = null;
const ServerBrandLanguage=createContext<BrandLanguage>("EN");

export function syncPortalDocumentLanguage(documentElement: Pick<HTMLElement,"lang"|"dir">,language:string) {
 const {lang,dir}=brandCopy(language);
 documentElement.lang=lang;
 documentElement.dir=dir;
}

function storedLanguage(initialLanguage: BrandLanguage): BrandLanguage {
  try {
    const value = window.localStorage.getItem(BRAND_LANGUAGE_STORAGE_KEY);
    return value === null ? (languageFallback??initialLanguage) : normalizeBrandLanguage(value);
  } catch {
    return languageFallback??initialLanguage;
  }
}

function subscribeLanguage(onChange: () => void) {
  window.addEventListener(LANGUAGE_EVENT, onChange);
  window.addEventListener("storage", onChange);
  return () => {
    window.removeEventListener(LANGUAGE_EVENT, onChange);
    window.removeEventListener("storage", onChange);
  };
}

export function useBrandLanguage(): BrandLanguage {
  const initialLanguage=useContext(ServerBrandLanguage);
  return useSyncExternalStore(subscribeLanguage,()=>storedLanguage(initialLanguage),()=>initialLanguage);
}

function rememberDocumentPreference(language: BrandLanguage) {
 try { document.cookie=`${BRAND_LANGUAGE_COOKIE}=${language}; Path=/; SameSite=Lax; Max-Age=31536000${location.protocol==="https:"?"; Secure":""}`; }
 catch { /* Localization still works in this tab if cookies are unavailable. */ }
}

function PortalDocumentLanguageSync() {
 const language=useBrandLanguage();
 useEffect(()=>{
  syncPortalDocumentLanguage(document.documentElement,language);
  // Existing preferences stored before HTML localization also survive fresh SSR.
  rememberDocumentPreference(language);
 },[language]);
 return null;
}

export function BrandLanguageDocument({initialLanguage,children}:{initialLanguage:BrandLanguage;children:ReactNode}) {
 return <ServerBrandLanguage.Provider value={initialLanguage}><PortalDocumentLanguageSync/>{children}</ServerBrandLanguage.Provider>;

}

export function setBrandLanguage(value: string) {
  languageFallback = normalizeBrandLanguage(value);
  try { window.localStorage.setItem(BRAND_LANGUAGE_STORAGE_KEY, languageFallback); } catch { /* Keep this tab usable. */ }
  try {
    rememberDocumentPreference(languageFallback);
    syncPortalDocumentLanguage(document.documentElement,languageFallback);
  } catch { /* Keep the in-memory language and client rendering. */ }
  window.dispatchEvent(new Event(LANGUAGE_EVENT));
}

const choices = [
  { id: "EN", label: "English", lang: "en" },
  { id: "KU", label: "کوردی", lang: "ckb" },
  { id: "AR", label: "العربية", lang: "ar" },
] as const;

export function BrandLanguagePicker({ language, onSelect }: { language: BrandLanguage; onSelect?: () => void }) {
  return <div role="group" aria-label={brandCopy(language).language} className="flex min-w-0 flex-wrap gap-1 rounded-lg border border-slate-200 bg-white p-1">
    {choices.map(({ id, label, lang }) => <button
      key={id}
      type="button"
      lang={lang}
      aria-pressed={language === id}
      onClick={() => { setBrandLanguage(id); onSelect?.(); }}
      className={`min-h-9 rounded-md px-2 text-xs font-semibold ${language === id ? "bg-[#10294b] text-white" : "text-slate-600 hover:bg-slate-100"}`}
    >{label}</button>)}
  </div>;
}

export function KurdistanFlag({ className = "w-9", language = "EN" }: { className?: string; language?: string }) {
  return <Image {...BRAND_ASSETS.flag} alt={brandCopy(language).flag} unoptimized className={`block shrink-0 object-contain ${className} !h-auto`} />;
}

export function BrandMarks({ light = false, compact = false, primaryOnly = false, language = "EN" }: {
  light?: boolean; compact?: boolean; primaryOnly?: boolean; language?: string;
}) {
  const copy = brandCopy(language);
  return <div className={`inline-flex max-w-full shrink-0 items-center gap-3 ${light ? "rounded-md bg-[#faf8f2] px-2 py-1" : ""}`}>
    <Image {...BRAND_ASSETS.university} alt={copy.universityMark} unoptimized
      className={`block h-auto object-contain ${compact ? "w-10" : "w-16 sm:w-20"}`} />
    {!primaryOnly && <Image {...BRAND_ASSETS.saen} alt={copy.saenMark} unoptimized
      className={`block h-auto object-contain ${compact ? "w-7" : "w-11 sm:w-14"}`} />}
  </div>;
}

export function BrandLoadingScreen({ overlay = false, language }: { overlay?: boolean; language?: string }) {
  const stored = useBrandLanguage();
  const copy = brandCopy(language ?? stored);
  return <div lang={copy.lang} dir={copy.dir} className={overlay ? "su-welcome-overlay" : "su-loading-page"}
    style={overlay ? { "--su-welcome-duration": `${BRAND_WELCOME_DURATION_MS}ms` } as CSSProperties : undefined}
    role="status" aria-live="polite" aria-label={overlay ? copy.welcome : copy.loading}>
    <div className="su-welcome-glow" aria-hidden="true" />
    <div className={`relative z-10 mx-auto flex w-full max-w-md flex-col items-center px-5 py-7 text-center sm:px-8 ${overlay ? "su-welcome-content" : ""}`}>
      <BrandMarks light language={language ?? stored} />
      <p className="mt-5 text-sm font-semibold text-[#e4c66e] sm:mt-7">{copy.institution}</p>
      <p className="mt-1 text-3xl font-semibold tracking-tight text-white sm:text-4xl">SU-IFMS</p>
      <p className="mt-2 text-sm leading-6 text-blue-100/85">{copy.systemName}</p>
      <div className="mt-6 flex items-center justify-center gap-3 text-[#e4c66e]">
        <KurdistanFlag language={language ?? stored} className="w-8" />
        <p className="text-sm font-medium leading-6">{copy.motto}</p>
      </div>
      <div aria-hidden="true" className="mt-7 h-1 w-36 overflow-hidden rounded-full bg-white/15">
        <div className={`${overlay ? "su-welcome-progress" : "su-loading-progress"} h-full rounded-full bg-[#e4c66e]`} />
      </div>
    </div>
  </div>;
}

export function BrandWelcome({ children }: { children: ReactNode }) {
  // Never render the app behind the initial frame or the timed welcome. Storage
  // is browser-only; show a branded surface until the initial check finishes.
  const [stage, setStage] = useState<"checking" | "welcome" | "ready">("checking");
  useEffect(() => {
    let dismiss: number | undefined;
    // Consume the login marker after the initial effect's cleanup/replay in React Strict Mode.
    const open = window.setTimeout(() => {
      try {
        if (window.sessionStorage.getItem(BRAND_WELCOME_STORAGE_KEY) !== "1") {
          setStage("ready");
          return;
        }
        window.sessionStorage.removeItem(BRAND_WELCOME_STORAGE_KEY);
      } catch {
        setStage("ready");
        return;
      }
      setStage("welcome");
      dismiss = window.setTimeout(() => setStage("ready"), BRAND_WELCOME_DURATION_MS);
    }, 0);
    return () => {
      window.clearTimeout(open);
      if (dismiss !== undefined) window.clearTimeout(dismiss);
    };
  }, []);
  return stage === "ready" ? children : <BrandLoadingScreen overlay={stage === "welcome"} />;
}
