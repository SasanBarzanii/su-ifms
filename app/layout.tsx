import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { BRAND_ASSETS } from "@/src/lib/brand";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "SU-IFMS | Soran University",
  icons: [{ rel: "icon", url: BRAND_ASSETS.university.src, type: "image/png" }],
  description: "Soran University Integrated Financial Management System — transparent, efficient and accountable university financial management.",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html
      lang="en"
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col">{children}</body>
    </html>
  );
}
