
"use client";

import { useEffect, useState } from "react";
import LogoutButton from "@/components/logout-button";
import UserProfile from "@/components/user-profile";
import { canAccessModule } from "@/src/lib/module-permissions";

const modules = [
  { name: "Executive Dashboard", icon: "◫", group: "OVERVIEW" },
  { name: "General Ledger", icon: "▤", group: "FINANCE" },
  { name: "Journal Entries", icon: "≡", group: "FINANCE" },
  { name: "Chart of Accounts", icon: "▦", group: "FINANCE" },
  { name: "Student Finance", icon: "♙", group: "UNIVERSITY" },
  { name: "Tuition & Installments", icon: "▣", group: "UNIVERSITY" },
  { name: "Scholarships", icon: "◇", group: "UNIVERSITY" },
  { name: "Human Resources", icon: "♧", group: "WORKFORCE" },
  { name: "Attendance & Scheduling", icon: "◷", group: "WORKFORCE" },
  { name: "Payroll", icon: "＄", group: "WORKFORCE" },
  { name: "Procurement", icon: "▱", group: "OPERATIONS" },
  { name: "Expenses & Suppliers", icon: "▧", group: "OPERATIONS" },
  { name: "Budgets & Assets", icon: "◈", group: "OPERATIONS" },
  { name: "Financial Reports", icon: "▥", group: "REPORTING" },
  { name: "Audit & Compliance", icon: "✓", group: "REPORTING" },
  { name: "Settings & Users", icon: "⚙", group: "SYSTEM" },
];

const translations: Record<string, { title: string; subtitle: string }> = {
  EN: {
    title: "Executive Dashboard",
    subtitle: "Soran University Integrated Financial Management System",
  },
  KU: {
    title: "داشبۆردی بەڕێوەبەرایەتی",
    subtitle: "سیستەمی یەکگرتووی بەڕێوەبردنی دارایی زانکۆی سۆران",
  },
  AR: {
    title: "لوحة المعلومات التنفيذية",
    subtitle: "نظام الإدارة المالية المتكامل لجامعة سوران",
  },
};

export default function Home() {
  const [active, setActive] = useState("Executive Dashboard");
  const [language, setLanguage] = useState("EN");
  const [menuOpen, setMenuOpen] = useState(false);
  const [permissions, setPermissions] = useState<string[] | null>(null);

  useEffect(() => {
    async function loadPermissions() {
      try {
        const response = await fetch("/api/me", {
          cache: "no-store",
        });

        if (!response.ok) {
          throw new Error("Unable to load permissions");
        }

        const data = await response.json();
        setPermissions(data.permissions ?? []);
      } catch (error) {
        console.error("Permission loading failed:", error);
        setPermissions([]);
      }
    }

    loadPermissions();
  }, []);

  const current = translations[language];

  const visibleModules =
    permissions === null
      ? []
      : modules.filter((item) =>
          canAccessModule(item.name, permissions)
        );

  const activeModuleIsVisible = visibleModules.some(
    (item) => item.name === active
  );

  const displayedActive = activeModuleIsVisible
    ? active
    : visibleModules[0]?.name ?? "Executive Dashboard";

  return (
    <main className="min-h-screen bg-slate-100 text-slate-800">
      <div className="flex min-h-screen">
        {menuOpen && (
          <button
            aria-label="Close navigation"
            onClick={() => setMenuOpen(false)}
            className="fixed inset-0 z-20 bg-black/40 lg:hidden"
          />
        )}

        <aside
          className={`fixed inset-y-0 left-0 z-30 flex w-72 flex-col bg-[#10294b] text-white transition-transform lg:static lg:translate-x-0 ${
            menuOpen ? "translate-x-0" : "-translate-x-full"
          }`}
        >
          <div className="border-b border-white/10 px-6 py-6">
            <div className="flex items-center gap-3">
              <div className="flex h-12 w-12 items-center justify-center rounded-xl border border-[#d6b45a] text-xl font-bold text-[#e4c66e]">
                SU
              </div>
              <div>
                <h1 className="text-lg font-bold">SORAN UNIVERSITY</h1>
                <p className="text-xs tracking-widest text-blue-200">
                  FINANCIAL MANAGEMENT
                </p>
              </div>
            </div>
            <p className="mt-5 text-xs italic text-blue-200">
              From Human Building towards Nation Building
            </p>
          </div>

          <nav className="flex-1 space-y-5 overflow-y-auto px-4 py-6">
            {permissions === null ? (
              <p className="px-3 text-sm text-blue-200">
                Loading permissions...
              </p>
            ) : visibleModules.length === 0 ? (
              <p className="px-3 text-sm text-blue-200">
                No modules are assigned to this account.
              </p>
            ) : (
              Array.from(
                new Set(visibleModules.map((item) => item.group))
              ).map((group) => (
                <div key={group}>
                  <p className="mb-2 px-3 text-[10px] font-bold tracking-[0.2em] text-blue-300">
                    {group}
                  </p>

                  <div className="space-y-1">
                    {visibleModules
                      .filter((item) => item.group === group)
                      .map((item) => (
                        <button
                          key={item.name}
                          onClick={() => {
                            setActive(item.name);
                            setMenuOpen(false);
                          }}
                          className={`flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-left text-sm transition ${
                            displayedActive === item.name
                              ? "bg-[#d6b45a] font-semibold text-[#10294b]"
                              : "text-blue-100 hover:bg-white/10"
                          }`}
                        >
                          <span className="w-5 text-center text-lg">
                            {item.icon}
                          </span>
                          {item.name}
                        </button>
                      ))}
                  </div>
                </div>
              ))
            )}
          </nav>

          <div className="border-t border-white/10 p-5">
            <p className="text-xs text-blue-200">SU-IFMS</p>
            <p className="mt-1 text-[10px] text-blue-300">
              Development Preview · Not for live transactions
            </p>
          </div>
        </aside>

        <section className="min-w-0 flex-1">
          <header className="flex flex-wrap items-center justify-between gap-4 border-b border-slate-200 bg-white px-5 py-4 md:px-8">
            <div className="flex items-center gap-3">
              <button
                onClick={() => setMenuOpen(true)}
                className="rounded-lg border px-3 py-2 text-xl lg:hidden"
                aria-label="Open navigation"
              >
                ☰
              </button>

              <div>
                <p className="text-xs text-slate-500">
                  SORAN UNIVERSITY / SU-IFMS
                </p>
                <p className="text-sm font-semibold text-[#10294b]">
                  Financial Management Portal
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              {["EN", "KU", "AR"].map((lang) => (
                <button
                  key={lang}
                  onClick={() => setLanguage(lang)}
                  className={`rounded-md px-3 py-2 text-xs font-bold ${
                    language === lang
                      ? "bg-[#10294b] text-white"
                      : "bg-slate-100 text-slate-600"
                  }`}
                >
                  {lang}
                </button>
              ))}

              <div className="ml-2 flex items-center gap-3">
                <UserProfile />

                <div className="hidden h-9 w-9 items-center justify-center rounded-full bg-[#10294b] text-sm font-bold text-white sm:flex">
                  SU
                </div>

                <LogoutButton />
              </div>
            </div>
          </header>

          <div className="p-5 md:p-8">
            <div className="mb-7 flex flex-wrap items-center justify-between gap-3">
              <div>
                <p className="mb-2 text-xs font-semibold uppercase tracking-widest text-[#a17d27]">
                  UNIVERSITY FINANCE
                </p>

                <h2 className="text-2xl font-bold text-[#10294b] md:text-3xl">
                  {displayedActive === "Executive Dashboard"
                    ? current.title
                    : displayedActive}
                </h2>

                <p className="mt-2 text-sm text-slate-500">
                  {current.subtitle}
                </p>
              </div>

              <span className="rounded-full border border-amber-300 bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-800">
                DEVELOPMENT PREVIEW
              </span>
            </div>

            {permissions !== null && visibleModules.length === 0 ? (
              <div className="rounded-xl border border-slate-200 bg-white p-8 text-center shadow-sm">
                <h3 className="font-bold text-[#10294b]">
                  No module access
                </h3>
                <p className="mt-2 text-sm text-slate-500">
                  Your account has no module permissions. Contact your system
                  administrator.
                </p>
              </div>
            ) : (
              <>
                <div className="mb-7 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
                  {[
                    ["Total University Revenue", "—", "Awaiting financial data"],
                    ["Total University Expenses", "—", "Awaiting financial data"],
                    ["Available Budget", "—", "Awaiting budget records"],
                    ["Pending Approvals", "—", "Awaiting workflow setup"],
                  ].map(([label, value, note]) => (
                    <div
                      key={label}
                      className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm"
                    >
                      <p className="text-sm text-slate-500">{label}</p>
                      <p className="my-3 text-3xl font-bold text-[#10294b]">
                        {value}
                      </p>
                      <p className="text-xs text-slate-400">{note}</p>
                    </div>
                  ))}
                </div>

                <div className="grid gap-5 xl:grid-cols-3">
                  <div className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm xl:col-span-2">
                    <div className="mb-5 flex items-center justify-between">
                      <h3 className="font-bold text-[#10294b]">
                        Financial Overview
                      </h3>
                      <span className="text-xs text-slate-400">
                        No data connected
                      </span>
                    </div>

                    <div className="flex min-h-64 flex-col items-center justify-center rounded-lg border border-dashed border-slate-300 bg-slate-50 p-6 text-center">
                      <span className="mb-3 text-4xl text-slate-300">
                        ▥
                      </span>
                      <p className="font-semibold text-slate-600">
                        Financial reports will appear here
                      </p>
                      <p className="mt-2 max-w-sm text-sm text-slate-400">
                        Connect the accounting database and record verified
                        transactions to display financial information.
                      </p>
                    </div>
                  </div>

                  <div className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
                    <h3 className="mb-5 font-bold text-[#10294b]">
                      System Information
                    </h3>

                    <div className="space-y-4 text-sm">
                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">System</span>
                        <span className="font-semibold">SU-IFMS</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Institution</span>
                        <span className="font-semibold">Soran University</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Languages</span>
                        <span className="font-semibold">EN / KU / AR</span>
                      </div>

                      <div className="flex justify-between gap-2 border-b pb-3">
                        <span className="text-slate-500">Database</span>
                        <span className="text-amber-700">Connected</span>
                      </div>

                      <div className="flex justify-between gap-2">
                        <span className="text-slate-500">Environment</span>
                        <span className="font-semibold">Development</span>
                      </div>
                    </div>
                  </div>
                </div>
              </>
            )}

            <footer className="mt-8 border-t border-slate-200 pt-5 text-center text-xs text-slate-400">
              Soran University · SU-IFMS · Development Preview
              <br />
              From Human Building towards Nation Building
            </footer>
          </div>
        </section>
      </div>
    </main>
  );
}
