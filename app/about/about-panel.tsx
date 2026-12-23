"use client";

import Link from "next/link";
import { BRAND, CREATOR_CONTACT, brandCopy } from "@/src/lib/brand";
import { BrandLanguagePicker, BrandMarks, KurdistanFlag, useBrandLanguage } from "@/components/brand-experience";

const copy = {
  EN: {
    back: "Back to dashboard", about: "About the platform", system: "The system", headline: "One connected financial environment",
    description: "SU-IFMS brings accounting, university finance, operational registers, reporting and administrative controls together. What users see and do depends on their permissions.",
    creator: "System creator", version: "Application version",
    capabilities: [
      ["Accounting foundation", "Chart of Accounts, journal entries, accounting periods and General Ledger."],
      ["University finance", "Student finance, tuition and installments, grants and financial assistance."],
      ["Institutional operations", "Procurement, expenses, suppliers, budgets and assets."],
      ["Governance and insight", "Financial reports, audit, compliance and institutional configuration."],
    ],
  },
  KU: {
    back: "گەڕانەوە بۆ داشبۆرد", about: "دەربارەی سیستەم", system: "سیستەم", headline: "ژینگەیەکی یەکگرتووی دارایی",
    description: "سیستەمی SU-IFMS ژمێریاری، دارایی زانکۆ، تۆمارە کارگێڕییەکان، ڕاپۆرت و کۆنترۆڵە کارگێڕییەکان کۆ دەکاتەوە. ئەوەی بەکارهێنەر دەیبینێت و ئەنجامی دەدات بە مۆڵەتەکانیەوە بەستراوەتەوە.",
    creator: "دروستکەری سیستەم", version: "وەشانی سیستەم",
    capabilities: [
      ["بنەمای ژمێریاری", "پلانی هەژمارەکان، تۆمارە ڕۆژنامەییەکان، ماوە ژمێریارییەکان و دەفتەری گشتی."],
      ["دارایی زانکۆ", "دارایی خوێندکاران، کرێی خوێندن و قستەکان، بەخشین و هاوکاریی دارایی."],
      ["کارگێڕیی دامەزراوە", "کڕین، خەرجی، دابینکەران، بودجە و سامانەکان."],
      ["حوکمڕانی و زانیاری", "ڕاپۆرتە دارایییەکان، وردبینی، پابەندبوون و ڕێکخستنی دامەزراوەیی."],
    ],
  },
  AR: {
    back: "العودة إلى لوحة المعلومات", about: "عن المنصة", system: "النظام", headline: "بيئة مالية مترابطة",
    description: "يجمع النظام المحاسبة والشؤون المالية الجامعية والسجلات التشغيلية والتقارير والضوابط الإدارية. وتحدّد صلاحيات المستخدم ما يمكنه عرضه وتنفيذه.",
    creator: "مبتكر النظام", version: "إصدار التطبيق",
    capabilities: [
      ["أساس المحاسبة", "دليل الحسابات وقيود اليومية والفترات المحاسبية ودفتر الأستاذ العام."],
      ["الشؤون المالية الجامعية", "الشؤون المالية للطلبة والرسوم والأقساط والمنح والمساعدات المالية."],
      ["العمليات المؤسسية", "المشتريات والمصروفات والمورّدون والموازنات والأصول."],
      ["الحوكمة والتحليل", "التقارير المالية والتدقيق والامتثال والإعدادات المؤسسية."],
    ],
  },
} as const;

export default function AboutPanel() {
  const language = useBrandLanguage();
  const t = copy[language];
  const brand = brandCopy(language);

  return <main lang={brand.lang} dir={brand.dir} className="su-about-shell min-h-screen px-4 py-6 text-[#10294b] sm:px-8 sm:py-10">
    <div className="mx-auto max-w-5xl">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <Link href="/" className="text-sm font-semibold underline-offset-2 hover:underline">{t.back}</Link>
        <BrandLanguagePicker language={language} />
      </div>
      <header className="mt-6 rounded-2xl bg-[#10294b] p-5 text-white shadow-sm sm:p-10">
        <BrandMarks light language={language} />
        <p className="mt-4 text-sm font-semibold text-[#e4c66e] sm:mt-6">{t.about} · {brand.institution}</p>
        <h1 className="mt-2 max-w-3xl text-2xl font-semibold sm:text-4xl">{brand.systemName}</h1>
        <p className="mt-3 max-w-2xl text-sm leading-7 text-blue-100/85">{brand.identityStatement}</p>
        <div className="mt-5 flex items-center gap-3 text-sm leading-6 text-[#e4c66e]"><KurdistanFlag language={language} className="w-8" />{brand.motto}</div>
      </header>
      <section className="mt-5 grid gap-4 lg:grid-cols-[1.35fr_0.65fr]">
        <div className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-8">
          <span className="text-xs font-semibold text-[#73591e]">{t.system}</span>
          <h2 className="mt-2 text-xl font-semibold sm:text-2xl">{t.headline}</h2>
          <p className="mt-3 text-sm leading-7 text-slate-700">{t.description}</p>
          <div className="mt-5 grid gap-3 sm:grid-cols-2">{t.capabilities.map(([title, description]) => <div key={title} className="rounded-xl border border-slate-200 bg-slate-50 p-3">
            <h3 className="text-sm font-bold">{title}</h3><p className="mt-1 text-xs leading-6 text-slate-700">{description}</p>
          </div>)}</div>
        </div>
        <aside className="rounded-2xl border border-[#e6d9b7] bg-[#fbf8f0] p-5 shadow-sm sm:p-8">
          <p className="text-xs font-semibold text-[#73591e]">{t.creator}</p>
          <p className="mt-5 inline-flex rounded-lg border border-[#d6b45a]/60 bg-white px-4 py-2 font-serif text-lg font-semibold tracking-wide text-[#10294b]"><bdi>S. I. BARZANI</bdi></p>
          <h2 className="mt-3 text-xl font-semibold"><bdi>{BRAND.creator}</bdi></h2>
          <p className="mt-2 text-sm font-medium text-[#73591e]">{brand.creatorTitle}</p>
          {CREATOR_CONTACT && <a href={`mailto:${CREATOR_CONTACT}`} className="mt-4 inline-block text-sm font-medium [overflow-wrap:anywhere] underline underline-offset-4"><bdi>{CREATOR_CONTACT}</bdi></a>}
        </aside>
      </section>
      <footer className="mt-5 flex flex-wrap justify-between gap-2 border-t border-slate-200 pt-4 text-xs text-slate-600">
        <span>{brand.institution} · SU-IFMS</span>
        <span>{t.version} <bdi dir="ltr">{BRAND.version}</bdi></span>
      </footer>
    </div>
  </main>;
}
