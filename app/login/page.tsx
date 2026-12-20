"use client";
import { useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/src/lib/supabase-client";
import { BRAND } from "@/src/lib/brand";
import { BrandMarks, KurdistanFlag } from "@/components/brand-experience";

type Language="EN"|"KU"|"AR";
const copy:Record<Language,Record<string,string>>={
 EN:{welcome:"Welcome back",intro:"A unified environment for university financial management.",email:"Email address",password:"Password",emailHint:"Enter your university email",passwordHint:"Enter your password",signIn:"Sign in securely",signing:"Authenticating...",authorized:"Authorized university personnel only",invalid:"Invalid email or password. Please try again.",connection:"Unable to connect. Please try again.",show:"Show",hide:"Hide",about:"About SU-IFMS",creator:"Founder & Lead Developer",statement:"One university. One trusted financial platform."},
 KU:{welcome:"بەخێربێیتەوە",intro:"ژینگەیەکی یەکگرتوو بۆ بەڕێوەبردنی دارایی زانکۆ.",email:"ئیمەیڵ",password:"وشەی نهێنی",emailHint:"ئیمەیڵی زانکۆکەت بنووسە",passwordHint:"وشەی نهێنی بنووسە",signIn:"بە شێوەیەکی پارێزراو بچۆ ژوورەوە",signing:"پشتڕاستکردنەوە...",authorized:"تەنها بۆ کارمەندانی ڕێگەپێدراوی زانکۆ",invalid:"ئیمەیڵ یان وشەی نهێنی هەڵەیە. تکایە دووبارە هەوڵ بدەرەوە.",connection:"پەیوەندی سەرکەوتوو نەبوو. تکایە دووبارە هەوڵ بدەرەوە.",show:"پیشاندان",hide:"شاردنەوە",about:"دەربارەی SU-IFMS",creator:"دامەزرێنەر و پەرەپێدەری سەرەکی",statement:"یەک زانکۆ. یەک پلاتفۆرمی دارایی جێی متمانە."},
 AR:{welcome:"مرحباً بعودتك",intro:"بيئة موحدة للإدارة المالية الجامعية.",email:"البريد الإلكتروني",password:"كلمة المرور",emailHint:"أدخل بريدك الجامعي",passwordHint:"أدخل كلمة المرور",signIn:"تسجيل الدخول بأمان",signing:"جارٍ التحقق...",authorized:"للموظفين الجامعيين المخولين فقط",invalid:"البريد الإلكتروني أو كلمة المرور غير صحيحة. حاول مرة أخرى.",connection:"تعذر الاتصال. حاول مرة أخرى.",show:"إظهار",hide:"إخفاء",about:"حول SU-IFMS",creator:"المؤسس والمطور الرئيسي",statement:"جامعة واحدة. منصة مالية موثوقة واحدة."}
};
export default function LoginPage(){
 const router=useRouter(); const [language,setLanguage]=useState<Language>("EN"); const [email,setEmail]=useState(""); const [password,setPassword]=useState(""); const [error,setError]=useState(""); const [loading,setLoading]=useState(false); const [showPassword,setShowPassword]=useState(false); const t=copy[language]; const rtl=language!=="EN";
 async function handleLogin(event:FormEvent<HTMLFormElement>){
  event.preventDefault();setError("");setLoading(true);
  try{
   const supabase=createClient();const {error:loginError}=await supabase.auth.signInWithPassword({email,password});
   if(loginError){setError(t.invalid);return;}
   try{window.sessionStorage.setItem("su-ifms:show-welcome","1");}catch{/* Continue redirect if storage is unavailable. */}
   router.replace("/");router.refresh();
  }catch{setError(t.connection);}finally{setLoading(false);}
 }
 return <main dir={rtl?"rtl":"ltr"} className="su-login-shell relative flex min-h-screen items-center justify-center overflow-hidden px-4 py-8 text-white sm:px-6 lg:px-8">
  <div aria-hidden="true" className="su-login-orb su-login-orb-one"/><div aria-hidden="true" className="su-login-orb su-login-orb-two"/><div aria-hidden="true" className="su-login-grid"/>
  <div className="relative z-10 mx-auto grid w-full max-w-6xl overflow-hidden rounded-[2rem] border border-white/10 bg-[#10294b]/80 shadow-[0_35px_100px_rgba(0,0,0,0.38)] backdrop-blur-xl lg:grid-cols-[1.05fr_0.95fr]">
   <section className="relative flex flex-col justify-between overflow-hidden border-b border-white/10 p-7 sm:p-10 lg:border-b-0 lg:border-r lg:p-12">
    <div className="relative">
     <div className="flex items-center justify-between gap-4"><div className="flex items-center gap-2 text-[11px] font-semibold tracking-[0.24em] text-blue-100/70"><span className="h-2 w-2 rounded-full bg-[#d6b45a]"/>SORAN UNIVERSITY</div>
      <div className="flex items-center gap-1 rounded-full border border-white/15 bg-white/5 p-1">{(["EN","KU","AR"] as const).map(x=><button key={x} type="button" onClick={()=>{setLanguage(x);setError("");}} aria-pressed={language===x} className={`rounded-full px-3 py-1.5 text-[10px] font-bold transition ${language===x?"bg-[#d6b45a] text-[#10294b]":"text-blue-100/70 hover:bg-white/10"}`}>{x}</button>)}</div>
     </div>
     <div className="mt-12 flex items-center gap-4 sm:mt-16"><BrandMarks light/><div><p className="text-xs font-semibold tracking-[0.2em] text-[#e3c879]">SU-IFMS</p><p className="mt-1 text-sm text-blue-100/75">Integrated Financial Management System</p></div></div>
     <h1 className="mt-10 max-w-xl text-3xl font-semibold leading-tight tracking-tight sm:text-4xl lg:text-[2.8rem]">{t.statement}</h1>
     <p className="mt-5 max-w-lg text-sm leading-7 text-blue-100/70 sm:text-base">{t.intro}</p>
     <div className="mt-8 flex items-center gap-3 rounded-2xl border border-white/10 bg-white/[0.04] p-4"><KurdistanFlag className="h-9 w-16 shrink-0 overflow-hidden rounded-md shadow-lg"/><p className="text-xs leading-5 text-blue-100/65">Secure access · Accountable operations · Clear financial insight</p></div>
    </div>
    <div className="relative mt-12 border-t border-white/10 pt-6"><p className="text-[10px] font-semibold uppercase tracking-[0.22em] text-[#d6b45a]">{t.creator}</p><p className="mt-2 text-lg font-semibold tracking-tight">{BRAND.creator}</p><a className="mt-1 inline-block text-xs text-blue-100/65 hover:text-[#e3c879]" href={`mailto:${BRAND.creatorEmail}`}>{BRAND.creatorEmail}</a><p className="mt-5 text-xs italic text-[#e3c879]">{BRAND.motto}</p></div>
   </section>
   <section className="flex flex-col justify-center bg-[#f8f9fc] px-7 py-9 text-[#10294b] sm:px-10 sm:py-12 lg:px-12">
    <div className="mx-auto w-full max-w-md"><div className="mb-9 flex items-center justify-between gap-3"><div><p className="text-[10px] font-bold uppercase tracking-[0.24em] text-[#a17d27]">UNIVERSITY FINANCE</p><p className="mt-2 text-xs text-slate-500">SORAN UNIVERSITY · SU-IFMS</p></div><KurdistanFlag className="h-7 w-[2.625rem] overflow-hidden rounded shadow-sm"/></div>
     <h2 className="text-3xl font-semibold tracking-tight">{t.welcome}</h2><p className="mt-3 text-sm leading-6 text-slate-500">{t.intro}</p>
     <form onSubmit={handleLogin} className="mt-8 space-y-5"><div><label htmlFor="email" className="mb-2 block text-sm font-semibold text-slate-700">{t.email}</label><input id="email" type="email" required autoComplete="username" dir="ltr" value={email} onChange={e=>setEmail(e.target.value)} placeholder={t.emailHint} className="w-full rounded-xl border border-slate-200 bg-white px-4 py-3.5 text-left text-sm text-slate-900 shadow-sm outline-none transition placeholder:text-slate-400 focus:border-[#a17d27] focus:ring-4 focus:ring-[#d6b45a]/15"/></div>
      <div><label htmlFor="password" className="mb-2 block text-sm font-semibold text-slate-700">{t.password}</label><div className="relative"><input id="password" type={showPassword?"text":"password"} required autoComplete="current-password" dir="ltr" value={password} onChange={e=>setPassword(e.target.value)} placeholder={t.passwordHint} className="w-full rounded-xl border border-slate-200 bg-white px-4 py-3.5 pr-20 text-left text-sm text-slate-900 shadow-sm outline-none transition placeholder:text-slate-400 focus:border-[#a17d27] focus:ring-4 focus:ring-[#d6b45a]/15"/><button type="button" onClick={()=>setShowPassword(v=>!v)} className="absolute right-3 top-1/2 -translate-y-1/2 rounded-md px-2 py-1 text-xs font-semibold text-[#6e5a2b] hover:bg-amber-50">{showPassword?t.hide:t.show}</button></div></div>
      {error&&<div role="alert" className="rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</div>}
      <button type="submit" disabled={loading} className="group relative w-full overflow-hidden rounded-xl bg-[#10294b] px-5 py-4 text-sm font-bold text-white shadow-[0_12px_25px_rgba(16,41,75,0.18)] transition hover:-translate-y-0.5 hover:bg-[#183b67] disabled:cursor-not-allowed disabled:opacity-60">{loading?t.signing:t.signIn}</button>
     </form>
     <div className="mt-8 flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 pt-5"><p className="text-xs text-slate-400">{t.authorized}</p><Link href="/about" className="text-xs font-semibold text-[#8a6b24] hover:text-[#10294b]">{t.about} ↗</Link></div>
    </div>
    <div className="mx-auto mt-12 w-full max-w-md text-center text-[10px] leading-5 text-slate-400"><p>© {new Date().getFullYear()} Soran University · SU-IFMS</p><p>Created by {BRAND.creator} · v{BRAND.version}</p></div>
   </section>
  </div>
 </main>;
}
