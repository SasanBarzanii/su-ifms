"use client";

import { useState, type FormEvent } from "react";
import { createClient } from "@/src/lib/supabase-client";
import { classifyLoginFailure, verifyLoginSession, loginFailureCopy, type LoginFailure } from "./login-feedback";
import { BRAND, CREATOR_CONTACT, BRAND_WELCOME_STORAGE_KEY, brandCopy } from "@/src/lib/brand";
import { BrandLanguagePicker, BrandMarks, KurdistanFlag, useBrandLanguage } from "@/components/brand-experience";

const campusCredit = {
  EN: { photo: "Soran University campus", license: "CC BY-SA 4.0" },
  KU: { photo: "کەمپی زانکۆی سۆران", license: "CC BY-SA 4.0" },
  AR: { photo: "حرم جامعة سوران", license: "CC BY-SA 4.0" },
} as const;

const copy = {
  EN: { welcome: "Welcome back", email: "Email address", password: "Password", signIn: "Sign in securely", signing: "Signing in…", authorized: "For authorized university personnel only", show: "Show", hide: "Hide" },
  KU: { welcome: "بەخێربێیتەوە", email: "ناونیشانی ئیمەیڵ", password: "وشەی نهێنی", signIn: "بە شێوەیەکی پارێزراو بچۆ ژوورەوە", signing: "دەچیتە ژوورەوە…", authorized: "تەنها بۆ کارمەندانی ڕێگەپێدراوی زانکۆ", show: "پیشاندان", hide: "شاردنەوە" },
  AR: { welcome: "أهلاً بعودتك", email: "البريد الإلكتروني", password: "كلمة المرور", signIn: "تسجيل الدخول بأمان", signing: "جارٍ تسجيل الدخول…", authorized: "لموظفي الجامعة المخوّلين فقط", show: "إظهار", hide: "إخفاء" },
} as const;

export default function LoginPage() {
  const language = useBrandLanguage();
  const t = copy[language];
  const identity = brandCopy(language);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<"" | LoginFailure>("");
  const [loading, setLoading] = useState(false);
  const [showPassword, setShowPassword] = useState(false);

  async function handleLogin(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (loading) return;
    setError("");
    setLoading(true);
    try {
      const { data, error: loginError } = await createClient().auth.signInWithPassword({ email, password });
      if (loginError) {
        setError(classifyLoginFailure(loginError));
        setLoading(false);
        return;
      }
      const sessionFailure = data.user?.id && data.session ? await verifyLoginSession(data.user.id) : "rejected";
      if (sessionFailure) {
        setError(sessionFailure);
        setLoading(false);
        return;
      }
      try { window.sessionStorage.setItem(BRAND_WELCOME_STORAGE_KEY, "1"); } catch { /* Continue signing in if storage is unavailable. */ }
      window.location.replace("/");
    } catch (loginError) {
      setError(classifyLoginFailure(loginError));
      setLoading(false);
    }
  }

  return <main lang={identity.lang} dir={identity.dir} className="su-login-shell relative flex min-h-screen flex-col items-center justify-center gap-4 overflow-hidden px-3 text-[#10294b] sm:px-8">
    <div aria-hidden="true" className="su-login-campus" />
    <div className="su-login-card relative mx-auto grid w-full max-w-5xl overflow-hidden rounded-2xl border bg-[#f8f9fc] lg:grid-cols-[1.05fr_0.95fr]">
      <section className="flex min-w-0 flex-col justify-between gap-4 bg-[#10294b] p-5 text-white sm:gap-6 sm:p-10 lg:p-12">
        <div>
          <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2">
            <div className="flex min-w-0 items-center gap-2.5">
              <BrandMarks light compact language={language} />
              <p className="text-xs font-bold text-[#e4c66e]"><bdi>{BRAND.shortName}</bdi></p>
            </div>
            <BrandLanguagePicker language={language} />
          </div>
          <p className="mt-4 text-sm font-semibold text-[#e4c66e] lg:mt-7">{identity.institution}</p>
          <h1 className="mt-1 text-xl font-semibold leading-tight sm:text-3xl">{identity.systemName}</h1>
          <p className="mt-3 text-sm leading-6 text-blue-100/80">{identity.identityStatement}</p>
          <div className="mt-4 flex items-center gap-2.5 text-sm leading-6 text-[#e4c66e]">
            <KurdistanFlag language={language} className="w-8" />
            <p>{identity.motto}</p>
          </div>
        </div>
        <footer className="border-t border-white/15 pt-3 text-xs leading-6">
          <p className="font-medium text-[#e4c66e]">{identity.creatorTitle}</p>
          <p><bdi>{BRAND.creator}</bdi></p>
          {CREATOR_CONTACT && <a href={`mailto:${CREATOR_CONTACT}`} className="text-blue-100/80 underline underline-offset-2"><bdi>{CREATOR_CONTACT}</bdi></a>}
        </footer>
      </section>
      <section className="flex min-w-0 flex-col justify-center p-5 sm:p-10 lg:p-12">
        <div className="mx-auto w-full max-w-md">
          <h2 className="text-2xl font-semibold sm:text-3xl">{t.welcome}</h2>

          <form onSubmit={handleLogin} className="mt-5 space-y-4 sm:mt-7" aria-busy={loading}>
            <div>
              <label htmlFor="email" className="mb-1.5 block text-sm font-semibold">{t.email}</label>
              <input id="email" name="email" type="email" required disabled={loading} autoComplete="username" autoCapitalize="none" dir="ltr" value={email} onChange={(event) => setEmail(event.target.value)}
                className="w-full rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-left text-base text-slate-900 outline-none focus:border-[#8a6b24] focus:ring-2 focus:ring-[#d6b45a]/40" />
            </div>

            <div>
              <label htmlFor="password" className="mb-1.5 block text-sm font-semibold">{t.password}</label>
              <div className="flex gap-2">
                <input id="password" name="password" type={showPassword ? "text" : "password"} required disabled={loading} autoComplete="current-password" dir="ltr" value={password} onChange={(event) => setPassword(event.target.value)}
                  className="min-w-0 flex-1 rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-left text-base text-slate-900 outline-none focus:border-[#8a6b24] focus:ring-2 focus:ring-[#d6b45a]/40" />
                <button type="button" onClick={() => setShowPassword((value) => !value)} aria-controls="password"
                  className="rounded-xl border border-slate-300 bg-white px-3 text-xs font-semibold text-[#67501b] hover:bg-amber-50 focus-visible:outline-[#8a6b24]">
                  {showPassword ? t.hide : t.show}
                </button>
              </div>
            </div>

            {error && <div role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{loginFailureCopy[language][error]}</div>}
            <button type="submit" disabled={loading} className="w-full rounded-xl bg-[#10294b] px-4 py-3 text-sm font-semibold text-white shadow-md hover:bg-[#183b67] disabled:cursor-wait disabled:opacity-60">{loading ? t.signing : t.signIn}</button>
          </form>

          <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-slate-200 pt-3">
            <p className="text-xs text-slate-600">{t.authorized}</p>
          </div>
        </div>
      </section>

    </div>
    <p className="su-login-credit relative">
      <a href="https://commons.wikimedia.org/wiki/File:Soran_University_-_Delizyan_Cumpus.jpg" target="_blank" rel="noreferrer">{campusCredit[language].photo}</a>
      {" · "}<bdi>Serchia</bdi>{" · "}
      <a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noreferrer"><bdi>{campusCredit[language].license}</bdi></a>
    </p>
  </main>;
}
