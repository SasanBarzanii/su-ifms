import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { cookies } from "next/headers";
import AiSibLauncher from "@/components/ai-sib-launcher";
import { pilotProvider } from "@/src/lib/ai-sib/provider";
import { BrandLanguageDocument } from "@/components/brand-experience";
import { BRAND_ASSETS, BRAND_LANGUAGE_COOKIE, brandCopy, normalizeBrandLanguage } from "@/src/lib/brand";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

// The request's language preference determines <html>, outside any body-level Suspense boundary.
export const instant = false;

export const metadata: Metadata = {
  title: "SU-IFMS | Soran University",
  icons: [{ rel: "icon", url: BRAND_ASSETS.university.src, type: "image/png" }],
  description: "Soran University Integrated Financial Management System — transparent, efficient and accountable university financial management.",
};

export default async function RootLayout({ children }: LayoutProps<"/">) {
  const initialLanguage=normalizeBrandLanguage((await cookies()).get(BRAND_LANGUAGE_COOKIE)?.value);
  const {lang,dir}=brandCopy(initialLanguage);
  return (
    <html
      lang={lang}
      dir={dir}
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col"><BrandLanguageDocument initialLanguage={initialLanguage}>{children}{pilotProvider()&&<AiSibLauncher configured={true}/>}</BrandLanguageDocument></body>
    </html>
  );
}
