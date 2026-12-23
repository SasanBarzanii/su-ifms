import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import SettingsUsersPanel from "@/components/settings-users-panel";
import LogoutButton from "@/components/logout-button";

vi.mock("@/src/lib/supabase-client", () => ({ createClient: () => ({}) }));

describe("localized settings landing", () => {
  it("shows all four options before opening any section", () => {
    const page = renderToStaticMarkup(createElement(SettingsUsersPanel, {
      permissions: ["users.view", "roles.view", "audit.view", "policy_settings.manage"],
    }));
    expect(page).toMatch(/>Users<[\s\S]*>Roles &amp; Permissions<[\s\S]*>Administration Audit<[\s\S]*>Institutional Configuration</);
    expect(page).toContain("Set up or import university policies.");
    expect(page).not.toContain("<table");
    expect(page).not.toContain("Import as drafts");
  });

  it.each([
    {
      language: "KU",
      policies: "ڕێکخستنی دامەزراوەیی",
      review: "سیاسەتەکانی زانکۆ و دۆخیان بپشکنە.",
      signOut: "چوونەدەرەوە",
    },
    {
      language: "AR",
      policies: "الإعدادات المؤسسية",
      review: "راجع سياسات الجامعة وحالتها.",
      signOut: "تسجيل الخروج",
    },
  ])("renders settings and sign-out in $language", ({ language, policies, review, signOut }) => {
    const page = renderToStaticMarkup(createElement(SettingsUsersPanel, {
      language,
      permissions: ["policy_settings.view"],
    }));
    expect(page).toContain('dir="rtl"');
    expect(page).toContain(policies);
    expect(page).toContain(review);
    expect(page).not.toContain("Institutional Configuration");
    expect(page.match(/<button/g)).toHaveLength(1);
    const button = renderToStaticMarkup(createElement(LogoutButton, { language }));
    expect(button).toContain(signOut);
    expect(button).toContain('aria-busy="false"');
  });
});
