export const BRAND = {
  shortName: "SU-IFMS",
  creator: "Sasan Ismat Barzani",
  version: "0.1.0",
} as const;

export const BRAND_ASSETS = {
  university: { src: "/brand/soran-university.png", width: 1080, height: 1080 },
  saen: { src: "/brand/saen.png", width: 1632, height: 1476 },
  flag: { src: "/brand/kurdistan-flag.png", width: 330, height: 220 },
} as const;

export const BRAND_LANGUAGE_COOKIE = "su-ifms-language";
export const BRAND_LANGUAGE_STORAGE_KEY = "su-ifms:language";
export const BRAND_WELCOME_STORAGE_KEY = "su-ifms:show-welcome";
export const BRAND_WELCOME_DURATION_MS = 5000;

export type BrandLanguage = "EN" | "KU" | "AR";

export function normalizeBrandLanguage(language: unknown): BrandLanguage {
  return language === "KU" || language === "AR" ? language : "EN";
}

const copy = {
  EN: {
    lang: "en", dir: "ltr", language: "Language", about: "About SU-IFMS",
    institution: "Soran University",
    systemName: "Integrated Financial Management System",
    motto: "From Human Building towards Nation Building",
    creatorTitle: "Founder & Lead Developer",
    createdBy: "Created by",
    universityMark: "Soran University official logo",
    saenMark: "Saen official emblem",
    flag: "Kurdistan flag",
    loading: "Loading SU-IFMS",
    welcome: "Welcome to SU-IFMS",
    identityStatement: "A connected platform for transparent and accountable university finances.",
  },
  KU: {
    lang: "ckb", dir: "rtl", language: "زمان", about: "دەربارەی SU-IFMS",
    institution: "زانکۆی سۆران",
    systemName: "سیستەمی یەکگرتووی بەڕێوەبردنی دارایی",
    motto: "لە مرۆڤسازییەوە بەرەو نیشتیمانسازی",
    creatorTitle: "دامەزرێنەر و پەرەپێدەری سەرەکی",
    createdBy: "دروستکراوە لەلایەن",
    universityMark: "نیشانی فەرمیی زانکۆی سۆران",
    saenMark: "نیشانی فەرمیی سەین",
    flag: "ئاڵای کوردستان",
    loading: "سیستەمی SU-IFMS بار دەکرێت",
    welcome: "بەخێربێیت بۆ SU-IFMS",
    identityStatement: "سیستەمێکی یەکگرتوو بۆ بەڕێوەبردنی شەفاف و بەرپرسیارانەی دارایی زانکۆ.",
  },
  AR: {
    lang: "ar", dir: "rtl", language: "اللغة", about: "حول SU-IFMS",
    institution: "جامعة سوران",
    systemName: "نظام الإدارة المالية المتكامل",
    motto: "من بناء الإنسان إلى بناء الوطن",
    creatorTitle: "المؤسس والمطوّر الرئيسي",
    createdBy: "طوّره",
    universityMark: "الشعار الرسمي لجامعة سوران",
    saenMark: "الشعار الرسمي لساين",
    flag: "علم كردستان",
    loading: "جارٍ تحميل SU-IFMS",
    welcome: "مرحباً بك في SU-IFMS",
    identityStatement: "منصة متكاملة لإدارة مالية جامعية شفافة وخاضعة للمساءلة.",
  },
} as const;

export function brandCopy(language: string) {
  return copy[normalizeBrandLanguage(language)];
}

export const PRINT_BRAND_CSS = ".su-print-marks{display:flex;flex-wrap:wrap;align-items:center;gap:10px}.su-print-marks img{display:block;height:auto;max-width:100%;object-fit:contain}.su-print-marks .su-print-university{width:64px}.su-print-marks .su-print-saen{width:46px}";

export function printBrandMarks(language: string): string {
  const { university, saen } = BRAND_ASSETS;
  const { universityMark, saenMark } = brandCopy(language);
  // Both paths and alt strings are fixed brand copy, never values read from a report or a request.
  return `<div class="su-print-marks"><img class="su-print-university" src="${university.src}" width="${university.width}" height="${university.height}" alt="${universityMark}"><img class="su-print-saen" src="${saen.src}" width="${saen.width}" height="${saen.height}" alt="${saenMark}"></div>`;
}

// An optional contact is supplied only by the selected deployment, never embedded in source.
const creatorContact = process.env.NEXT_PUBLIC_SU_IFMS_CREATOR_CONTACT?.trim();
export const CREATOR_CONTACT = creatorContact && /^[A-Z0-9._+%\-]+@[A-Z0-9.-]+\.[A-Z]{2,}$/i.test(creatorContact) ? creatorContact : null;
