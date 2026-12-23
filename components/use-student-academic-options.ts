"use client";

import { useEffect, useState } from "react";
import { createClient } from "@/src/lib/supabase-client";
import { studentFinanceText } from "@/src/lib/student-finance-ui";

type AcademicOption = { value: string; label?: string; label_en?: string; label_ku?: string; label_ar?: string };
type AcademicOptions = { study_levels: AcademicOption[]; study_modes: AcademicOption[] };
type OptionsResult = { date: string; options: AcademicOptions | null; error: boolean };

const empty: AcademicOptions = { study_levels: [], study_modes: [] };

export function academicOptionLabel(option: AcademicOption, language: string) {
 return (language === "KU" ? option.label_ku : language === "AR" ? option.label_ar : option.label_en) ??
  option.label ?? option.label_en ?? option.value;
}

export function useStudentAcademicOptions(date: string, enabled: boolean, language: string) {
 const [result, setResult] = useState<OptionsResult | null>(null);

 useEffect(() => {
  if (!date || !enabled) return;
  let cancelled = false;
  void (async () => {
   try {
    const { data, error } = await createClient().rpc("student_academic_options", {p_on_date: date});
    if (!cancelled) setResult({date, options: !error && data ? data as AcademicOptions : null, error: Boolean(error)});
   } catch {
    if (!cancelled) setResult({date, options: null, error: true});
   }
  })();
  return () => { cancelled = true; };
 }, [date, enabled]);

 const current = enabled && date && result?.date === date ? result : null;
 const options = current?.options ?? empty;
 const placeholder = studentFinanceText(
  ["Select an approved option", "هەڵبژاردەیەکی پەسەندکراو دیاری بکە", "اختر خيارًا معتمدًا"], language,
 );
 let guidance = "";
 if (!date) guidance = studentFinanceText(
  ["Choose the effective date first.", "سەرەتا بەرواری جێبەجێبوون دیاری بکە.", "اختر تاريخ السريان أولًا."], language,
 );
 else if (!current) guidance = studentFinanceText(
  ["Loading approved academic options…", "هەڵبژاردە ئەکادیمییە پەسەندکراوەکان باردەکرێن…", "جارٍ تحميل الخيارات الأكاديمية المعتمدة…"], language,
 );
 else if (current.error) guidance = studentFinanceText(
  ["Could not load academic options.", "بارکردنی هەڵبژاردە ئەکادیمییەکان سەرکەوتوو نەبوو.", "تعذّر تحميل الخيارات الأكاديمية."], language,
 );
 else if (!options.study_levels.length || !options.study_modes.length) guidance = studentFinanceText(
  [
   "No approved academic options apply on this date. Ask an administrator to configure them in Institutional Configuration.",
   "هیچ هەڵبژاردەیەکی ئەکادیمی پەسەندکراو بۆ ئەم بەروارە نییە. داوا لە بەڕێوەبەر بکە لە ڕێکخستنە دامەزراوەییەکان دایانبنێت.",
   "لا توجد خيارات أكاديمية معتمدة لهذا التاريخ. اطلب من المسؤول إعدادها في الإعدادات المؤسسية.",
  ], language,
 );
 return { ...options, placeholder, guidance };
}
