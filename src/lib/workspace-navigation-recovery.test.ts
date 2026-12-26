import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import type { PermissionLoad } from "./workspace-authorization";

const { snapshot } = vi.hoisted(() => ({
  snapshot: { authorization: { status: "loading" } as PermissionLoad },
}));
vi.mock("@/components/workspace-authorization", async importOriginal => ({
  ...await importOriginal<typeof import("@/components/workspace-authorization")>(),
  useWorkspaceAuthorization: () => ({ authorization: snapshot.authorization, retry: () => {} }),
}));
vi.mock("@/components/brand-experience", () => ({
  BrandWelcome: ({ children }: { children: React.ReactNode }) => children,
  BrandMarks: () => null, BrandLanguagePicker: () => null, useBrandLanguage: () => "EN",
}));
vi.mock("@/components/logout-button", () => ({ default: () => null }));
vi.mock("@/src/lib/supabase-client", () => ({ createClient: () => ({}) }));

import Home from "@/app/page";
import Chart from "@/app/chart-of-accounts/page";

describe("workspace navigation refuses to report missing access on lookup failure", () => {
  it("keeps navigation and settings closed while offering retry on a failed fetch", () => {
    snapshot.authorization = { status: "unavailable" };
    const html = renderToStaticMarkup(createElement(Home));
    expect(html).toContain("Unable to verify your permissions.");
    expect(html).toContain("Retry permission check");
    expect(html).not.toContain("No module access");
    expect(html).not.toContain("No modules are assigned");
    expect(html).not.toContain("Institutional Configuration");
  });
  it("explains missing modules only for a successful empty authorization response", () => {
    snapshot.authorization = { status: "ready", identity: { permissions: [], roles: [], fullName: "Synthetic reader" } };
    const html = renderToStaticMarkup(createElement(Home));
    expect(html).toContain("No module access");
    expect(html).toContain("No modules are assigned");
    expect(html).not.toContain("Retry permission check");
  });
  it("renders settings after explicitly verified access", () => {
    snapshot.authorization = { status: "ready", identity: { permissions: ["users.view"], roles: ["Reader"], fullName: "Synthetic reader" } };
    const html = renderToStaticMarkup(createElement(Home));
    expect(html).toContain("Settings &amp; Users");
    expect(html).toContain("Institutional Configuration");
    expect(html).not.toContain("No module access");
  });
  it("chart of accounts distinguishes lookup failure and confirmed lack of accounting.view", () => {
    snapshot.authorization = { status: "unavailable" };
    const failed = renderToStaticMarkup(createElement(Chart));
    expect(failed).toContain("Unable to verify your permissions.");
    expect(failed).not.toContain("Access Denied");
    snapshot.authorization = { status: "ready", identity: { permissions: [], roles: [], fullName: "Synthetic reader" } };
    const denied = renderToStaticMarkup(createElement(Chart));
    expect(denied).toContain("Access Denied");
    expect(denied).not.toContain("Unable to verify your permissions.");
  });
});
