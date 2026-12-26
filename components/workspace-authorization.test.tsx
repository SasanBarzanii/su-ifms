import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { AuthorizationStatus } from "./workspace-authorization";
import UserProfile from "./user-profile";

describe("localized authorization recovery", () => {
  it.each([
    ["EN", "Unable to verify your permissions.", "Retry permission check"],
    ["KU", "نەتوانرا مۆڵەتەکانت پشتڕاست بکرێنەوە.", "دووبارە پشکنینی مۆڵەتەکان"],
    ["AR", "تعذر التحقق من صلاحياتك.", "إعادة التحقق من الصلاحيات"],
  ] as const)("provides a localized retry for a failed lookup in %s", (language, message, retry) => {
    const html = renderToStaticMarkup(createElement(AuthorizationStatus, { status: "unavailable", language, retry: () => {} }));
    expect(html).toContain(message);
    expect(html).toContain(retry);
    expect(html).toContain('role="alert"');
    expect(html).not.toContain("No module access");
    expect(html).not.toContain('href="/login"');
  });

  it("distinguishes an unverified session and provides a sign-in route", () => {
    const html = renderToStaticMarkup(createElement(AuthorizationStatus, { status: "unauthenticated", language: "EN", retry: () => {} }));
    expect(html).toContain("Your sign-in session could not be verified.");
    expect(html).toContain('href="/login"');
    expect(html).not.toContain("No module access");
  });

  it("does not show No role assigned on a failed lookup or malformed profile", () => {
    const unavailable = renderToStaticMarkup(createElement(UserProfile, { authorization: { status: "unavailable" } }));
    const incomplete = renderToStaticMarkup(createElement(UserProfile, { authorization: { status: "ready", identity: { permissions: [], fullName: "Synthetic User", roles: null } } }));
    const confirmedNoRole = renderToStaticMarkup(createElement(UserProfile, { authorization: { status: "ready", identity: { permissions: [], fullName: "Synthetic User", roles: [] } } }));
    expect(unavailable).toContain("Profile unavailable");
    expect(incomplete).toContain("Profile unavailable");
    expect(unavailable).not.toContain("No role assigned");
    expect(incomplete).not.toContain("No role assigned");
    expect(confirmedNoRole).toContain("No role assigned");
  });
});
