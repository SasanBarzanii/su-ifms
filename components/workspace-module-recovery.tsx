"use client";

import { Component, type ReactNode } from "react";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";

const copy = {
  EN: { title: "This section couldn’t load", next: "Try opening it again. The rest of the workspace is still available.", retry: "Try again" },
  KU: { title: "ئەم بەشە بار نەکرا", next: "دووبارە هەوڵی کردنەوەی بدە. بەشەکانی تری سیستەم بەردەستن.", retry: "دووبارە هەوڵ بدەوە" },
  AR: { title: "تعذّر تحميل هذا القسم", next: "حاول فتحه مجددًا. ما زالت أقسام مساحة العمل الأخرى متاحة.", retry: "أعد المحاولة" },
} as const;

type RecoveryProps = { language: string; onRetry: () => void };

export function WorkspaceModuleRecovery({ language, onRetry }: RecoveryProps) {
  const t = language === "KU" ? copy.KU : language === "AR" ? copy.AR : copy.EN;
  const locale = workspaceLanguage(language);
  return <section dir={locale.dir} lang={locale.lang} role="alert" className="rounded-xl border border-red-200 bg-white p-5 text-start shadow-sm">
    <h3 className="font-semibold text-[#10294b]">{t.title}</h3>
    <p className="mt-2 text-sm text-slate-600">{t.next}</p>
    <button type="button" onClick={onRetry} className="mt-4 rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">{t.retry}</button>
  </section>;
}

export default class WorkspaceModuleBoundary extends Component<{ language: string; children: ReactNode }, { failed: boolean }> {
  state = { failed: false };

  static getDerivedStateFromError() { return { failed: true }; }

  render() {
    if (this.state.failed) return <WorkspaceModuleRecovery language={this.props.language} onRetry={() => this.setState({ failed: false })} />;
    return this.props.children;
  }
}
